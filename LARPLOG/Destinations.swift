import Foundation

struct Spot: Codable, Hashable, Identifiable {
    let name: String
    let kind: String
    let lat: Double
    let lon: Double
    var id: String { "\(name)|\(lat)|\(lon)" }
    var point: GeoPoint { GeoPoint(lat: lat, lon: lon) }

    var kindLabel: String {
        switch kind {
        case "Cafe": return "Café"
        case "Food": return "Food"
        case "Night": return "Nightlife"
        default: return kind
        }
    }
}

struct City: Codable, Hashable, Identifiable {
    let name: String
    let collection: Bool?
    let spots: [Spot]
    var id: String { name }
    var isCollection: Bool { collection ?? false }
}

enum Destinations {
    /// Same list as the Android app (generated from Destinations.kt).
    static let all: [City] = {
        guard let url = Bundle.main.url(forResource: "destinations", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let cities = try? JSONDecoder().decode([City].self, from: data) else { return [] }
        return cities
    }()

    /// Four stops for a day out: a café first, then a mall or sight, then something else, then food or nightlife.
    static func pickStops(_ city: City, count: Int = 4) -> [Spot] {
        let order: [[String]] = [["Cafe"], ["Mall", "Landmark"], ["Beach", "Hotel", "Landmark", "Mall"], ["Food", "Night", "Hotel"]]
        var pool = city.spots.shuffled()
        var picked: [Spot] = []
        for kinds in order {
            if picked.count >= count || pool.isEmpty { break }
            let i = pool.firstIndex { kinds.contains($0.kind) } ?? 0
            picked.append(pool.remove(at: i))
        }
        while picked.count < count, !pool.isEmpty { picked.append(pool.removeFirst()) }
        return picked
    }
}
