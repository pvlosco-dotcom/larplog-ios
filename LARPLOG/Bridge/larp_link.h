// LARPLOG link: a tiny C layer over the idevice library (MIT, github.com/jkcoxson/idevice).
// It talks to this same iPhone through the LocalDevVPN loopback tunnel and uses Apple's
// developer location-simulation service (the one Xcode uses).
//
// Every call blocks, so call them from one background queue, never the main thread.
// Each call returns 0 on success. On failure it returns a non-zero code and writes a
// message into err (err_len bytes, always NUL-terminated).

#ifndef LARP_LINK_H
#define LARP_LINK_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Stores the pairing file and device address used by every other call.
int larp_configure(const uint8_t *pairing, size_t pairing_len, const char *device_ip,
                   char *err, size_t err_len);

/// 1 if the developer disk image is mounted, 0 if not. Negative on error.
int larp_ddi_mounted(char *err, size_t err_len);

/// Mounts the personalized developer disk image (iOS 17+).
int larp_mount_ddi(const uint8_t *image, size_t image_len, const uint8_t *trustcache,
                   size_t trustcache_len, const uint8_t *manifest, size_t manifest_len,
                   char *err, size_t err_len);

/// Opens the location-simulation channel (kept open until larp_disconnect).
int larp_connect(char *err, size_t err_len);

/// Moves the simulated location. Connects first if needed.
int larp_set(double latitude, double longitude, char *err, size_t err_len);

/// Puts the real location back.
int larp_clear(char *err, size_t err_len);

/// Closes the channel. The iPhone goes back to its real location when it closes.
void larp_disconnect(void);

/// 1 while the channel is open.
int larp_is_connected(void);

#ifdef __cplusplus
}
#endif

#endif
