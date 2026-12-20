import MapKit
import SwiftUI

struct LocationLarpView: View {
    let openSetup: () -> Void
    @EnvironmentObject var spoofer: Spoofer

    @State private var camera: MapCameraPosition = .automatic
    @State private var city: City?
    @State private var pin: GeoPoint?
    @State private var pinName: String?
    @State private var dayOut = false
    @State private var dayStops: [Spot] = []
    @State private var travel: Travel = .instant
    @State private var stayMinutes = 240
    @State private var search = ""
    @State private var collapsed = false
    @State private var showWarning = !UserDefaults.standard.bool(forKey: "snapWarningSeen")

    private let stays = [(240, "4 hr"), (480, "8 hr"), (720, "12 hr"), (1440, "24 hr")]

    var body: some View {
        ZStack(alignment: .bottom) {
            map
            VStack(spacing: 10) {
                if let err = spoofer.error {
                    Text(err)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Neon.chalk)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.35, green: 0.05, blue: 0.12)))
                        .onTapGesture { spoofer.error = nil }
                }
                if spoofer.isActive && collapsed { livePanel } else { controls }
            }
            .padding(12)
        }
        .navigationTitle("LOCATION LARP")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Neon.black, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Setup", action: openSetup).foregroundStyle(Neon.chalk)
            }
        }
        .onAppear { spoofer.refreshSetup() }
        .onChange(of: spoofer.isActive) { _, active in if active { collapsed = true } }
        .alert("Heads up", isPresented: $showWarning) {
            Button("Got it") { UserDefaults.standard.set(true, forKey: "snapWarningSeen") }
        } message: {
            Text("Snapchat and some other apps can lock accounts that use a simulated location. Use it at your own risk.")
        }
    }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if spoofer.route.count > 1 {
                    MapPolyline(coordinates: spoofer.route.map(\.coordinate))
                        .stroke(Neon.purple.opacity(0.8), lineWidth: 3)
                }
                if let pin {
                    Marker(pinName ?? "Pin", coordinate: pin.coordinate).tint(Neon.purple)
                }
                if dayOut {
                    ForEach(Array(dayStops.enumerated()), id: \.offset) { i, s in
                        Marker("\(i + 1). \(s.name)", coordinate: s.point.coordinate).tint(Neon.deepPurple)
                    }
                }
                if let cur = spoofer.current {
                    Annotation("You", coordinate: cur.coordinate) {
                        Circle()
                            .fill(Neon.chalk)
                            .frame(width: 16, height: 16)
                            .overlay(Circle().stroke(Neon.purple, lineWidth: 3))
                            .shadow(color: Neon.purple, radius: 8)
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .onTapGesture { screen in
                guard !dayOut, let c = proxy.convert(screen, from: .local) else { return }
                pin = GeoPoint(lat: c.latitude, lon: c.longitude)
                pinName = nil
            }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    // MARK: Controls

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !spoofer.isReady {
                    Button(action: openSetup) {
                        Text("Finish the one-time setup first ›")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Neon.purple)
                    }
                }
                TextField("Search a place", text: $search)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Neon.steel))
                    .submitLabel(.search)
                    .onSubmit(runSearch)

                SectionLabel(text: "City")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(Destinations.all) { c in
                            Chip(label: c.name, on: city == c) { pick(c) }
                        }
                    }
                }

                HStack {
                    Chip(label: "ONE SPOT", on: !dayOut) { dayOut = false }
                    Chip(label: "DAY OUT", on: dayOut) {
                        dayOut = true
                        if let city, dayStops.isEmpty { dayStops = Destinations.pickStops(city) }
                    }
                }

                if dayOut { dayOutSection } else { oneSpotSection }

                HStack(spacing: 10) {
                    NeonButton(title: goTitle, enabled: canGo && !spoofer.isBusy) { go() }
                    if spoofer.isActive {
                        NeonButton(title: "STOP", accent: Neon.chalk) { spoofer.stop() }
                            .frame(maxWidth: 110)
                    }
                }
                if spoofer.isActive {
                    Button("Minimize") { collapsed = true }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Neon.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(14)
        }
        .frame(maxHeight: 420)
        .background(RoundedRectangle(cornerRadius: 22).fill(Neon.black.opacity(0.92)))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Neon.steel, lineWidth: 1))
    }

    private var oneSpotSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let city {
                SectionLabel(text: "Spot")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(city.spots) { s in
                            Chip(label: "\(s.name) · \(s.kindLabel)", on: pin == s.point) {
                                pin = s.point
                                pinName = s.name
                                camera = .region(MKCoordinateRegion(center: s.point.coordinate, latitudinalMeters: 3000, longitudinalMeters: 3000))
                            }
                        }
                    }
                }
            }
            Text(pinName.map { "Go to \($0)" } ?? (pin != nil ? "Pin dropped. Pick how to get there." : "Pick a city and a spot, search, or tap the map."))
                .font(.system(size: 13))
                .foregroundStyle(Neon.muted)
            SectionLabel(text: "How")
            HStack {
                ForEach(Travel.allCases) { t in Chip(label: t.rawValue, on: travel == t) { travel = t } }
            }
            if travel != .instant && !spoofer.isActive {
                Text("Travel starts from where LARPLOG last put you. The first trip always teleports.")
                    .font(.system(size: 11))
                    .foregroundStyle(Neon.muted)
            }
        }
    }

    private var dayOutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let city, !city.isCollection {
                HStack {
                    Text("A day in \(city.name)").font(.system(size: 15, weight: .bold)).foregroundStyle(Neon.chalk)
                    Spacer()
                    Button("Shuffle") { dayStops = Destinations.pickStops(city) }
                        .font(.system(size: 13, weight: .semibold))
                }
                ForEach(Array(dayStops.enumerated()), id: \.offset) { i, s in
                    Text("\(i + 1). \(s.name) · \(s.kindLabel)")
                        .font(.system(size: 13))
                        .foregroundStyle(Neon.chalk)
                }
                SectionLabel(text: "Stay at each stop")
                HStack {
                    ForEach(stays, id: \.0) { m, l in Chip(label: l, on: stayMinutes == m) { stayMinutes = m } }
                }
            } else {
                Text(city == nil ? "Pick a city above." : "World wonders are too far apart for a day out. Pick a city, like Cairo.")
                    .font(.system(size: 13))
                    .foregroundStyle(Neon.muted)
            }
        }
    }

    private var livePanel: some View {
        HStack(spacing: 12) {
            Circle().fill(Neon.purple).frame(width: 10, height: 10).shadow(color: Neon.purple, radius: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(spoofer.status.headline).font(.system(size: 14, weight: .bold)).foregroundStyle(Neon.chalk).lineLimit(1)
                Text(spoofer.status.detail).font(.system(size: 12)).foregroundStyle(Neon.muted).lineLimit(1)
            }
            Spacer()
            Button { collapsed = false } label: { Image(systemName: "chevron.up") }
                .foregroundStyle(Neon.chalk)
            Button("STOP") { spoofer.stop() }
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Neon.black)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(Neon.chalk))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Neon.black.opacity(0.92)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Neon.purple.opacity(0.6), lineWidth: 1))
    }

    // MARK: Actions

    private var goTitle: String {
        if case .preparing(let msg) = spoofer.phase { return msg.count < 22 ? msg.uppercased() : "STARTING…" }
        if dayOut { return "START DAY OUT" }
        return travel == .instant ? "TELEPORT" : "GO"
    }

    private var canGo: Bool {
        if dayOut { return city.map { !$0.isCollection } == true && !dayStops.isEmpty }
        return pin != nil
    }

    private func pick(_ c: City) {
        city = c
        dayStops = Destinations.pickStops(c)
        if let first = c.spots.first {
            let span = c.isCollection ? 60.0 : 0.12
            camera = .region(MKCoordinateRegion(center: first.point.coordinate, span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)))
        }
    }

    private func go() {
        if dayOut {
            let stops = dayStops, stay = stayMinutes
            spoofer.start { from in await Planner.dayOut(from: from, stops: stops, stayMinutes: stay) }
        } else if let pin {
            let name = pinName, t = travel
            spoofer.start { from in await Planner.trip(from: from, to: pin, name: name, travel: t) }
        }
    }

    private func runSearch() {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        MKLocalSearch(request: req).start { resp, _ in
            guard let item = resp?.mapItems.first else {
                spoofer.error = "Couldn't find \"\(q)\"."
                return
            }
            let c = item.placemark.coordinate
            pin = GeoPoint(lat: c.latitude, lon: c.longitude)
            pinName = item.name ?? q
            dayOut = false
            camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: 3000, longitudinalMeters: 3000))
        }
    }
}

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}
