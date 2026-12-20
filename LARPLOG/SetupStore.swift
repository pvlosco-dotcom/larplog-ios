import Foundation

struct DiskImageFiles {
    let image: Data
    let trustcache: Data
    let manifest: Data
}

/// Files the app keeps: the pairing file and Apple's developer disk image.
enum SetupStore {
    static var supportDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LARPLOG", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: Pairing file

    static var pairingURL: URL { supportDir.appendingPathComponent("pairing.plist") }
    static var hasPairing: Bool { FileManager.default.fileExists(atPath: pairingURL.path) }
    static func loadPairing() -> Data? { try? Data(contentsOf: pairingURL) }

    static func savePairing(from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        try savePairing(data)
    }

    static func savePairing(_ data: Data) throws {
        guard (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] != nil else {
            throw LinkError(message: "That file isn't a pairing file. It should be a .plist or .mobiledevicepairing file.")
        }
        try data.write(to: pairingURL, options: .atomic)
    }

    /// A pairing file dropped into LARPLOG's Documents folder (Files app, or the Apple Devices app on Windows)
    /// is picked up automatically.
    static func importFromDocuments() -> Bool {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        guard let files = try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil) else { return false }
        for f in files where ["plist", "mobiledevicepairing"].contains(f.pathExtension.lowercased()) {
            if let data = try? Data(contentsOf: f), (try? savePairing(data)) != nil {
                try? FileManager.default.removeItem(at: f)
                return true
            }
        }
        return false
    }

    // MARK: Developer disk image
    // Downloaded on the iPhone the first time it's needed (about 20 MB), then kept.

    static let ddiBase = "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/main/PersonalizedImages/Xcode_iOS_DDI_Personalized/"
    static let ddiNames = ["Image.dmg", "Image.dmg.trustcache", "BuildManifest.plist"]
    static var ddiDir: URL {
        let d = supportDir.appendingPathComponent("DDI", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func diskImage() async throws -> DiskImageFiles {
        for name in ddiNames {
            let dest = ddiDir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: dest.path) { continue }
            guard let url = URL(string: ddiBase + name) else { continue }
            let (tmp, resp) = try await URLSession.shared.download(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                throw LinkError(message: "Couldn't download Apple's developer tools (\(name)). Check your internet and try again.")
            }
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tmp, to: dest)
        }
        return DiskImageFiles(
            image: try Data(contentsOf: ddiDir.appendingPathComponent("Image.dmg")),
            trustcache: try Data(contentsOf: ddiDir.appendingPathComponent("Image.dmg.trustcache")),
            manifest: try Data(contentsOf: ddiDir.appendingPathComponent("BuildManifest.plist"))
        )
    }
}
