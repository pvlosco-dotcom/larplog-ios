import CoreLocation
import Foundation
import SwiftUI

/// Plays a plan on the iPhone: sends the right position every second and keeps the channel open.
@MainActor
final class Spoofer: ObservableObject {
    enum Phase: Equatable {
        case idle
        case preparing(String)
        case active
    }

    struct Status {
        var headline = ""
        var detail = ""
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var status = Status()
    @Published private(set) var current: GeoPoint?
    @Published private(set) var route: [GeoPoint] = []
    @Published var error: String?
    @Published private(set) var isReady = SetupStore.hasPairing

    var isActive: Bool { phase == .active }
    var isBusy: Bool { if case .preparing = phase { return true } else { return false } }

    private var timeline = Timeline()
    private var startedAt = Date()
    private var ticker: Timer?
    private var sending = false
    private var lastSent: GeoPoint?
    private var lastSentAt = Date.distantPast
    private var failures = 0
    private let keeper = BackgroundKeeper()
    private var configured = false

    func refreshSetup() {
        if SetupStore.importFromDocuments() { configured = false }
        isReady = SetupStore.hasPairing
    }

    /// Checks everything the way a real start would, without moving the location.
    func testConnection() async -> String? {
        do {
            try await prepare()
            await DeviceLink.shared.clearAndDisconnect()
            phase = .idle
            return nil
        } catch {
            phase = .idle
            return error.localizedDescription
        }
    }

    private func prepare() async throws {
        refreshSetup()
        guard let pairing = SetupStore.loadPairing() else {
            throw LinkError(message: "Import your pairing file first (Setup, step 1).")
        }
        phase = .preparing("Connecting to your iPhone…")
        if !configured {
            try await DeviceLink.shared.configure(pairing: pairing)
            configured = true
        }
        let mounted = try await DeviceLink.shared.isDiskImageMounted()
        if !mounted {
            phase = .preparing("Downloading Apple's developer tools (one time, ~20 MB)…")
            let files = try await SetupStore.diskImage()
            phase = .preparing("Loading developer tools onto the iPhone…")
            try await DeviceLink.shared.mountDiskImage(files)
        }
        phase = .preparing("Opening location channel…")
        try await DeviceLink.shared.connect()
    }

    func start(_ plan: @escaping (GeoPoint?) async -> Timeline) {
        guard !isBusy else { return }
        error = nil
        Task {
            do {
                let from = isActive ? current : nil
                stopTicker()
                try await prepare()
                phase = .preparing("Planning the route…")
                let tl = await plan(from)
                guard !tl.points.isEmpty else { throw LinkError(message: "Nothing to play.") }
                timeline = tl
                route = tl.points.map(\.p)
                startedAt = Date()
                failures = 0
                lastSent = nil
                phase = .active
                keeper.start()
                tick()
                ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    Task { @MainActor in self?.tick() }
                }
            } catch {
                self.error = error.localizedDescription
                phase = .idle
                keeper.stop()
            }
        }
    }

    func stop() {
        stopTicker()
        phase = .idle
        route = []
        current = nil
        status = Status()
        keeper.stop()
        Task { await DeviceLink.shared.clearAndDisconnect() }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func tick() {
        let elapsed = Date().timeIntervalSince(startedAt)
        guard let pos = timeline.position(at: elapsed) else { return }
        let (p, label) = pos
        updateStatus(elapsed: elapsed, label: label)
        // Moving: send every second. Parked at the end: refresh every 30 s so the channel stays warm.
        let parked = elapsed > timeline.duration
        if let last = lastSent, last == p, parked, Date().timeIntervalSince(lastSentAt) < 30 { return }
        guard !sending else { return }
        sending = true
        Task {
            do {
                try await DeviceLink.shared.set(p)
                current = p
                lastSent = p
                lastSentAt = Date()
                failures = 0
                error = nil
            } catch {
                failures += 1
                if failures >= 3 { self.error = error.localizedDescription }
            }
            sending = false
        }
    }

    private func updateStatus(elapsed: Double, label: String) {
        var s = Status(headline: label, detail: "")
        let stops = timeline.stops
        if let i = stops.firstIndex(where: { elapsed >= $0.start && elapsed < $0.end }) {
            let mins = Int((stops[i].end - elapsed) / 60)
            let left = mins >= 60 ? "\(mins / 60) h \(mins % 60)" : "\(mins)"
            let next = i + 1 < stops.count ? " · next: \(stops[i + 1].name.replacingOccurrences(of: "At ", with: ""))" : ""
            s.detail = "Stop \(i + 1) of \(stops.count) · \(left) min left\(next)"
        } else if elapsed < timeline.duration {
            let left = Int((timeline.duration - elapsed) / 60)
            s.detail = "About \(max(1, left)) min to go"
        } else {
            s.detail = "Holding here. Keep LocalDevVPN on."
        }
        status = s
    }
}

/// iOS suspends apps in the background, which would close the channel and reset the location.
/// Asking for background location updates keeps LARPLOG running while a plan plays.
final class BackgroundKeeper: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = false
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
