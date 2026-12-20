import Foundation

struct GeoPoint: Hashable {
    var lat: Double
    var lon: Double
}

enum Travel: String, CaseIterable, Identifiable {
    case instant = "Instant", walk = "Walk", drive = "Drive", fly = "Fly"
    var id: String { rawValue }
    /// Metres per second.
    var speed: Double {
        switch self {
        case .instant: return 0
        case .walk: return 1.4
        case .drive: return 11
        case .fly: return 250
        }
    }
    var verb: String {
        switch self {
        case .instant: return "Going"
        case .walk: return "Walking"
        case .drive: return "Driving"
        case .fly: return "Flying"
        }
    }
}

enum Geo {
    static let earthR = 6_371_000.0

    static func distance(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let lat1 = a.lat * .pi / 180, lat2 = b.lat * .pi / 180
        let dLat = lat2 - lat1, dLon = (b.lon - a.lon) * .pi / 180
        let h = pow(sin(dLat / 2), 2) + cos(lat1) * cos(lat2) * pow(sin(dLon / 2), 2)
        return 2 * earthR * asin(sqrt(min(1, h)))
    }

    /// Point a fraction f of the way along the great circle from a to b.
    static func interpolate(_ a: GeoPoint, _ b: GeoPoint, _ f: Double) -> GeoPoint {
        let d = distance(a, b) / earthR
        if d < 1e-9 { return b }
        let lat1 = a.lat * .pi / 180, lon1 = a.lon * .pi / 180
        let lat2 = b.lat * .pi / 180, lon2 = b.lon * .pi / 180
        let wa = sin((1 - f) * d) / sin(d), wb = sin(f * d) / sin(d)
        let x = wa * cos(lat1) * cos(lon1) + wb * cos(lat2) * cos(lon2)
        let y = wa * cos(lat1) * sin(lon1) + wb * cos(lat2) * sin(lon2)
        let z = wa * sin(lat1) + wb * sin(lat2)
        return GeoPoint(lat: atan2(z, hypot(x, y)) * 180 / .pi, lon: atan2(y, x) * 180 / .pi)
    }

    static func offset(_ p: GeoPoint, east: Double, north: Double) -> GeoPoint {
        GeoPoint(lat: p.lat + north / earthR * 180 / .pi,
                 lon: p.lon + east / (earthR * cos(p.lat * .pi / 180)) * 180 / .pi)
    }

    /// Driving route along real roads (public OSRM demo server, OpenStreetMap). Straight line if offline.
    static func roadPath(_ a: GeoPoint, _ b: GeoPoint) async -> [GeoPoint] {
        if distance(a, b) < 150 { return [a, b] }
        let s = "https://router.project-osrm.org/route/v1/driving/\(a.lon),\(a.lat);\(b.lon),\(b.lat)?overview=full&geometries=geojson"
        guard let url = URL(string: s) else { return [a, b] }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("LARPLOG-iOS", forHTTPHeaderField: "User-Agent")
        struct Resp: Decodable {
            struct Route: Decodable { struct Geometry: Decodable { let coordinates: [[Double]] }; let geometry: Geometry }
            let routes: [Route]
        }
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let coords = try JSONDecoder().decode(Resp.self, from: data).routes.first?.geometry.coordinates ?? []
            let pts = coords.compactMap { $0.count >= 2 ? GeoPoint(lat: $0[1], lon: $0[0]) : nil }
            return pts.isEmpty ? [a, b] : [a] + pts + [b]
        } catch {
            return [a, b]
        }
    }
}

/// One point of a plan: where to be, t seconds after the start.
struct TimedPoint {
    let t: Double
    let p: GeoPoint
    let label: String
}

struct StopInfo {
    let name: String
    let start: Double
    let end: Double
}

/// A whole plan: positions over time plus the stops (for the status line).
struct Timeline {
    var points: [TimedPoint] = []
    var stops: [StopInfo] = []
    var t: Double = 0
    var here: GeoPoint? { points.last?.p }
    var duration: Double { points.last?.t ?? 0 }

    mutating func jump(_ p: GeoPoint, _ label: String) {
        points.append(TimedPoint(t: t, p: p, label: label))
    }

    /// Moves along a path at a natural, slightly varying pace.
    mutating func move(_ path: [GeoPoint], speed: Double, label: String, step: Double = 2) {
        guard var cur = here ?? path.first else { return }
        var factor = 1.0
        for next in path {
            while true {
                let d = Geo.distance(cur, next)
                if d < 0.5 { cur = next; break }
                factor = min(1.2, max(0.75, factor + Double.random(in: -0.08...0.08)))
                let stepM = speed * factor * step
                if stepM >= d {
                    t += d / (speed * factor)
                    cur = next
                    points.append(TimedPoint(t: t, p: cur, label: label))
                    break
                }
                cur = Geo.interpolate(cur, next, stepM / d)
                t += step
                points.append(TimedPoint(t: t, p: cur, label: label))
            }
        }
    }

    /// Stays at a place, drifting a few metres like a phone indoors does.
    mutating func stay(_ p: GeoPoint, seconds: Double, label: String, step: Double = 10) {
        var jx = 0.0, jy = 0.0
        let end = t + seconds
        stops.append(StopInfo(name: label, start: t, end: end))
        while t < end {
            jx = max(-6, min(6, jx + Double.random(in: -1.5...1.5)))
            jy = max(-6, min(6, jy + Double.random(in: -1.5...1.5)))
            points.append(TimedPoint(t: t, p: Geo.offset(p, east: jx, north: jy), label: label))
            t += step
        }
        points.append(TimedPoint(t: t, p: p, label: label))
    }

    /// Where the plan puts you at time t (interpolated between points).
    func position(at time: Double) -> (GeoPoint, String)? {
        guard let first = points.first else { return nil }
        if time <= first.t { return (first.p, first.label) }
        guard let last = points.last, time < last.t else { return points.last.map { ($0.p, $0.label) } }
        var lo = 0, hi = points.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if points[mid].t <= time { lo = mid } else { hi = mid }
        }
        let a = points[lo], b = points[hi]
        let f = b.t > a.t ? (time - a.t) / (b.t - a.t) : 1
        return (GeoPoint(lat: a.p.lat + (b.p.lat - a.p.lat) * f, lon: a.p.lon + (b.p.lon - a.p.lon) * f), a.label)
    }
}

enum Planner {
    static func trip(from start: GeoPoint?, to target: GeoPoint, name: String?, travel: Travel) async -> Timeline {
        var tl = Timeline()
        let to = name ?? "pin"
        guard let start, travel != .instant else {
            tl.jump(target, "At \(to)")
            return tl
        }
        let label = "\(travel.verb) to \(to)"
        tl.jump(start, label)
        let path = travel == .fly ? [start, target] : await Geo.roadPath(start, target)
        tl.move(path, speed: travel.speed, label: label, step: travel == .fly ? 5 : 2)
        tl.jump(target, "At \(to)")
        return tl
    }

    static func dayOut(from start: GeoPoint?, stops: [Spot], stayMinutes: Int) async -> Timeline {
        var tl = Timeline()
        var here = start
        for (i, s) in stops.enumerated() {
            let p = s.point
            if here == nil || Geo.distance(here!, p) > 150_000 {
                tl.jump(p, "At \(s.name)")
            } else if let h = here, Geo.distance(h, p) > 30 {
                let walk = Geo.distance(h, p) < 1200
                let label = "\(walk ? "Walking" : "Driving") to \(s.name)"
                if tl.points.isEmpty { tl.jump(h, label) }
                let path = walk ? [h, p] : await Geo.roadPath(h, p)
                tl.move(path, speed: walk ? Travel.walk.speed : Travel.drive.speed, label: label)
            }
            let last = i == stops.count - 1
            let secs = Double(stayMinutes) * 60 * Double.random(in: 0.75...1.25)
            tl.stay(p, seconds: last ? 0 : secs, label: "At \(s.name)")
            here = p
        }
        return tl
    }
}
