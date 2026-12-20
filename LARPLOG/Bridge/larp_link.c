// LARPLOG link. See larp_link.h.
//
// Connection flow (same as idevice's ffi/examples/location_simulation.c):
// pairing file -> TCP provider (device IP, lockdown port) -> CoreDeviceProxy -> userspace
// TCP adapter -> RSD handshake -> DVT remote server -> LocationSimulation.

#include "larp_link.h"
#include "idevice.h"

#include <arpa/inet.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;

static uint8_t *g_pairing = NULL;
static size_t g_pairing_len = 0;
static char g_ip[64] = "10.7.0.1";

static struct AdapterHandle *g_adapter = NULL;
static struct RsdHandshakeHandle *g_handshake = NULL;
static struct RemoteServerHandle *g_server = NULL;
static struct LocationSimulationHandle *g_sim = NULL;

static atomic_int g_heartbeat_gen = 0;

// --- helpers -------------------------------------------------------------------------

static int fail(char *err, size_t err_len, const char *step, struct IdeviceFfiError *e) {
  int code = e ? (e->code == 0 ? -1 : e->code) : -1;
  if (err && err_len) {
    snprintf(err, err_len, "%s: %s", step, (e && e->message) ? e->message : "unknown error");
  }
  if (e) idevice_error_free(e);
  return code;
}

static int fail_msg(char *err, size_t err_len, const char *msg) {
  if (err && err_len) snprintf(err, err_len, "%s", msg);
  return -1;
}

// Makes a new provider. The pairing file is consumed by the provider, so parse a fresh copy.
static int make_provider(struct IdeviceProviderHandle **out, const char *label, char *err,
                         size_t err_len) {
  if (!g_pairing) return fail_msg(err, err_len, "No pairing file yet.");

  struct IdevicePairingFile *pairing = NULL;
  struct IdeviceFfiError *e = idevice_pairing_file_from_bytes(g_pairing, g_pairing_len, &pairing);
  if (e) return fail(err, err_len, "Pairing file", e);

  struct sockaddr_in addr;
  memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_port = htons(LOCKDOWN_PORT);
  if (inet_pton(AF_INET, g_ip, &addr.sin_addr) != 1) {
    idevice_pairing_file_free(pairing);
    return fail_msg(err, err_len, "Bad device address.");
  }

  e = idevice_tcp_provider_new((const idevice_sockaddr *)&addr, pairing, label, out);
  if (e) return fail(err, err_len, "Provider", e);
  return 0;
}

static void close_locked(void) {
  atomic_fetch_add(&g_heartbeat_gen, 1); // tells the heartbeat thread to stop
  if (g_sim) location_simulation_free(g_sim);
  if (g_server) remote_server_free(g_server);
  if (g_handshake) rsd_handshake_free(g_handshake);
  if (g_adapter) adapter_free(g_adapter);
  g_sim = NULL;
  g_server = NULL;
  g_handshake = NULL;
  g_adapter = NULL;
}

// --- heartbeat -----------------------------------------------------------------------
// Lockdown drops network connections that stop answering its "marco" pings, so we answer
// them on a separate connection for as long as the channel is open.

static void *heartbeat_main(void *arg) {
  int gen = (int)(intptr_t)arg;
  char err[256];
  struct IdeviceProviderHandle *provider = NULL;

  pthread_mutex_lock(&g_lock);
  int rc = make_provider(&provider, "LARPLOG-heartbeat", err, sizeof(err));
  pthread_mutex_unlock(&g_lock);
  if (rc != 0) return NULL;

  struct HeartbeatClientHandle *hb = NULL;
  struct IdeviceFfiError *e = heartbeat_connect(provider, &hb);
  idevice_provider_free(provider);
  if (e) {
    idevice_error_free(e);
    return NULL;
  }

  uint64_t interval = 15;
  while (atomic_load(&g_heartbeat_gen) == gen) {
    uint64_t next = interval;
    e = heartbeat_get_marco(hb, interval, &next);
    if (e) {
      idevice_error_free(e);
      break;
    }
    interval = next + 5;
    e = heartbeat_send_polo(hb);
    if (e) {
      idevice_error_free(e);
      break;
    }
  }
  heartbeat_client_free(hb);
  return NULL;
}

static void start_heartbeat(void) {
  int gen = atomic_load(&g_heartbeat_gen);
  pthread_t t;
  if (pthread_create(&t, NULL, heartbeat_main, (void *)(intptr_t)gen) == 0) pthread_detach(t);
}

// --- public API ----------------------------------------------------------------------

int larp_configure(const uint8_t *pairing, size_t pairing_len, const char *device_ip, char *err,
                   size_t err_len) {
  if (!pairing || pairing_len == 0) return fail_msg(err, err_len, "Empty pairing file.");

  // Check it parses before we keep it.
  struct IdevicePairingFile *pf = NULL;
  struct IdeviceFfiError *e = idevice_pairing_file_from_bytes(pairing, pairing_len, &pf);
  if (e) return fail(err, err_len, "Pairing file", e);
  idevice_pairing_file_free(pf);

  pthread_mutex_lock(&g_lock);
  close_locked();
  free(g_pairing);
  g_pairing = malloc(pairing_len);
  if (!g_pairing) {
    pthread_mutex_unlock(&g_lock);
    return fail_msg(err, err_len, "Out of memory.");
  }
  memcpy(g_pairing, pairing, pairing_len);
  g_pairing_len = pairing_len;
  if (device_ip && *device_ip) snprintf(g_ip, sizeof(g_ip), "%s", device_ip);
  pthread_mutex_unlock(&g_lock);
  return 0;
}

int larp_ddi_mounted(char *err, size_t err_len) {
  pthread_mutex_lock(&g_lock);
  struct IdeviceProviderHandle *provider = NULL;
  int rc = make_provider(&provider, "LARPLOG", err, err_len);
  if (rc != 0) {
    pthread_mutex_unlock(&g_lock);
    return rc < 0 ? rc : -rc;
  }

  struct ImageMounterHandle *mounter = NULL;
  struct IdeviceFfiError *e = image_mounter_connect(provider, &mounter);
  idevice_provider_free(provider);
  if (e) {
    rc = fail(err, err_len, "Image mounter", e);
    pthread_mutex_unlock(&g_lock);
    return rc < 0 ? rc : -rc;
  }

  plist_t *devices = NULL;
  size_t count = 0;
  e = image_mounter_copy_devices(mounter, &devices, &count);
  image_mounter_free(mounter);
  pthread_mutex_unlock(&g_lock);
  if (e) {
    rc = fail(err, err_len, "Image list", e);
    return rc < 0 ? rc : -rc;
  }
  if (devices) idevice_plist_array_free(devices, count);
  return count > 0 ? 1 : 0;
}

int larp_mount_ddi(const uint8_t *image, size_t image_len, const uint8_t *trustcache,
                   size_t trustcache_len, const uint8_t *manifest, size_t manifest_len, char *err,
                   size_t err_len) {
  pthread_mutex_lock(&g_lock);
  struct IdeviceProviderHandle *provider = NULL;
  int rc = make_provider(&provider, "LARPLOG", err, err_len);
  if (rc != 0) goto out;

  // The device's chip id is needed so Apple can sign ("personalize") the image for it.
  struct IdevicePairingFile *pairing = NULL;
  struct IdeviceFfiError *e = idevice_pairing_file_from_bytes(g_pairing, g_pairing_len, &pairing);
  if (e) {
    rc = fail(err, err_len, "Pairing file", e);
    goto free_provider;
  }

  struct LockdowndClientHandle *lockdown = NULL;
  e = lockdownd_connect(provider, &lockdown);
  if (e) {
    idevice_pairing_file_free(pairing);
    rc = fail(err, err_len, "Lockdown", e);
    goto free_provider;
  }
  e = lockdownd_start_session(lockdown, pairing);
  idevice_pairing_file_free(pairing);
  if (e) {
    rc = fail(err, err_len, "Lockdown session", e);
    goto free_lockdown;
  }

  plist_t chip = NULL;
  e = lockdownd_get_value(lockdown, "UniqueChipID", NULL, &chip);
  if (e) {
    rc = fail(err, err_len, "Chip id", e);
    goto free_lockdown;
  }
  uint64_t chip_id = 0;
  plist_get_uint_val(chip, &chip_id);
  plist_free(chip);

  struct ImageMounterHandle *mounter = NULL;
  e = image_mounter_connect(provider, &mounter);
  if (e) {
    rc = fail(err, err_len, "Image mounter", e);
    goto free_lockdown;
  }
  e = image_mounter_mount_personalized(mounter, provider, image, image_len, trustcache,
                                       trustcache_len, manifest, manifest_len, NULL, chip_id);
  image_mounter_free(mounter);
  if (e) {
    rc = fail(err, err_len, "Mount", e);
    goto free_lockdown;
  }
  rc = 0;

free_lockdown:
  lockdownd_client_free(lockdown);
free_provider:
  idevice_provider_free(provider);
out:
  pthread_mutex_unlock(&g_lock);
  return rc;
}

static int connect_locked(char *err, size_t err_len) {
  if (g_sim) return 0;
  close_locked();

  struct IdeviceProviderHandle *provider = NULL;
  int rc = make_provider(&provider, "LARPLOG", err, err_len);
  if (rc != 0) return rc;

  struct CoreDeviceProxyHandle *proxy = NULL;
  struct IdeviceFfiError *e = core_device_proxy_connect(provider, &proxy);
  idevice_provider_free(provider);
  if (e) return fail(err, err_len, "CoreDeviceProxy", e);

  uint16_t rsd_port = 0;
  e = core_device_proxy_get_server_rsd_port(proxy, &rsd_port);
  if (e) {
    core_device_proxy_free(proxy);
    return fail(err, err_len, "RSD port", e);
  }

  e = core_device_proxy_create_tcp_adapter(proxy, &g_adapter); // consumes proxy
  if (e) return fail(err, err_len, "Tunnel", e);

  struct ReadWriteOpaque *stream = NULL;
  e = adapter_connect(g_adapter, rsd_port, &stream);
  if (e) {
    close_locked();
    return fail(err, err_len, "RSD connect", e);
  }
  e = rsd_handshake_new(stream, &g_handshake); // consumes stream
  if (e) {
    close_locked();
    return fail(err, err_len, "RSD handshake", e);
  }
  e = remote_server_connect_rsd(g_adapter, g_handshake, &g_server);
  if (e) {
    close_locked();
    return fail(err, err_len, "Developer services", e);
  }
  e = location_simulation_new(g_server, &g_sim);
  if (e) {
    close_locked();
    return fail(err, err_len, "Location simulation", e);
  }
  start_heartbeat();
  return 0;
}

int larp_connect(char *err, size_t err_len) {
  pthread_mutex_lock(&g_lock);
  int rc = connect_locked(err, err_len);
  pthread_mutex_unlock(&g_lock);
  return rc;
}

int larp_set(double latitude, double longitude, char *err, size_t err_len) {
  pthread_mutex_lock(&g_lock);
  int rc = connect_locked(err, err_len);
  if (rc == 0) {
    struct IdeviceFfiError *e = location_simulation_set(g_sim, latitude, longitude);
    if (e) {
      // The channel probably dropped (VPN off, Wi-Fi change). Reconnect once and retry.
      idevice_error_free(e);
      close_locked();
      rc = connect_locked(err, err_len);
      if (rc == 0) {
        e = location_simulation_set(g_sim, latitude, longitude);
        if (e) rc = fail(err, err_len, "Set location", e);
      }
    }
  }
  pthread_mutex_unlock(&g_lock);
  return rc;
}

int larp_clear(char *err, size_t err_len) {
  pthread_mutex_lock(&g_lock);
  int rc = 0;
  if (g_sim) {
    struct IdeviceFfiError *e = location_simulation_clear(g_sim);
    if (e) rc = fail(err, err_len, "Clear location", e);
  }
  pthread_mutex_unlock(&g_lock);
  return rc;
}

void larp_disconnect(void) {
  pthread_mutex_lock(&g_lock);
  close_locked();
  pthread_mutex_unlock(&g_lock);
}

int larp_is_connected(void) {
  pthread_mutex_lock(&g_lock);
  int c = g_sim != NULL;
  pthread_mutex_unlock(&g_lock);
  return c;
}
