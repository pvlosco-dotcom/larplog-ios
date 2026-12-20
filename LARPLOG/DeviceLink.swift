import Foundation

struct LinkError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Swift side of larp_link.c. Every call blocks, so this runs them on one background queue.
final class DeviceLink {
    static let shared = DeviceLink()
    /// LocalDevVPN gives the iPhone this address inside its loopback tunnel.
    static let deviceIP = "10.7.0.1"

    private let queue = DispatchQueue(label: "com.larplab.larplog.link", qos: .userInitiated)

    private func run<T>(_ body: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                do { cont.resume(returning: try body()) } catch { cont.resume(throwing: error) }
            }
        }
    }

    private static func check(_ body: (UnsafeMutablePointer<CChar>, Int) -> Int32) throws {
        var buf = [CChar](repeating: 0, count: 768)
        let rc = buf.withUnsafeMutableBufferPointer { body($0.baseAddress!, $0.count) }
        if rc != 0 { throw LinkError(message: Friendly.explain(String(cString: buf))) }
    }

    func configure(pairing: Data) async throws {
        try await run {
            try Self.check { err, n in
                pairing.withUnsafeBytes { raw in
                    larp_configure(raw.bindMemory(to: UInt8.self).baseAddress, pairing.count, Self.deviceIP, err, n)
                }
            }
        }
    }

    func isDiskImageMounted() async throws -> Bool {
        try await run {
            var buf = [CChar](repeating: 0, count: 768)
            let rc = buf.withUnsafeMutableBufferPointer { larp_ddi_mounted($0.baseAddress!, $0.count) }
            if rc < 0 { throw LinkError(message: Friendly.explain(String(cString: buf))) }
            return rc == 1
        }
    }

    func mountDiskImage(_ files: DiskImageFiles) async throws {
        try await run {
            try Self.check { err, n in
                files.image.withUnsafeBytes { img in
                    files.trustcache.withUnsafeBytes { tc in
                        files.manifest.withUnsafeBytes { bm in
                            larp_mount_ddi(img.bindMemory(to: UInt8.self).baseAddress, files.image.count,
                                           tc.bindMemory(to: UInt8.self).baseAddress, files.trustcache.count,
                                           bm.bindMemory(to: UInt8.self).baseAddress, files.manifest.count,
                                           err, n)
                        }
                    }
                }
            }
        }
    }

    func connect() async throws {
        try await run { try Self.check { larp_connect($0, $1) } }
    }

    func set(_ p: GeoPoint) async throws {
        try await run { try Self.check { larp_set(p.lat, p.lon, $0, $1) } }
    }

    func clearAndDisconnect() async {
        _ = try? await run {
            try? Self.check { larp_clear($0, $1) }
            larp_disconnect()
        }
    }
}

/// Turns library errors into something a normal person can act on.
enum Friendly {
    static func explain(_ raw: String) -> String {
        let s = raw.lowercased()
        let rules: [([String], String)] = [
            (["no pairing file"], "Import your pairing file first (Setup, step 1)."),
            (["pairing file"], "That pairing file can't be read. Make a new one on a computer (Setup, step 1)."),
            (["connection refused", "timed out", "timeout", "network is unreachable", "no route", "host is down", "provider"],
             "Can't reach the iPhone's developer service. Open LocalDevVPN, tap Connect, make sure Wi-Fi is on, then try again."),
            (["invalidhostid", "invalid host", "pairing", "sslerror", "tls", "certificate"],
             "This iPhone doesn't accept the pairing file anymore. Make a new one on a computer (Setup, step 1)."),
            (["developer mode", "developermode"], "Turn on Developer Mode: Settings › Privacy & Security › Developer Mode, then restart."),
            (["password", "locked"], "Unlock the iPhone and try again."),
            (["mount", "image", "tss", "personaliz"], "Couldn't load Apple's developer tools onto the iPhone. Check Wi-Fi and try again in a minute."),
        ]
        for (keys, msg) in rules where keys.contains(where: { s.contains($0) }) {
            return "\(msg)\n(\(raw))"
        }
        return raw.isEmpty ? "Something went wrong." : raw
    }
}
