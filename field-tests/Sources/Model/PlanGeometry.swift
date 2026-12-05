import Foundation
import simd

extension PlanPoint {
    var vector: SIMD2<Double> { SIMD2<Double>(x, z) }
}

extension SurfaceRecord {
    var midpoint: SIMD2<Double> {
        (start.vector + end.vector) / 2
    }

    /// Unit vector along the surface.
    var direction: SIMD2<Double> {
        let delta = end.vector - start.vector
        let length = simd_length(delta)
        return length > 0.0001 ? delta / length : SIMD2<Double>(1, 0)
    }
}

enum PlanGeometry {
    /// Angle of the longest wall. ARKit's axes point wherever the phone happened to start,
    /// so the plan is rotated by this to sit square on screen.
    static func dominantAngle(of rooms: [RoomRecord]) -> Double {
        var longest: SurfaceRecord?
        for room in rooms {
            for surface in room.surfaces where surface.kind == .wall {
                if longest == nil || surface.lengthMeters > (longest?.lengthMeters ?? 0) {
                    longest = surface
                }
            }
        }
        guard let longest else { return 0 }
        let direction = longest.direction
        return atan2(direction.y, direction.x)
    }

    static func rotate(_ point: SIMD2<Double>, by angle: Double) -> SIMD2<Double> {
        let c = cos(angle)
        let s = sin(angle)
        return SIMD2<Double>(point.x * c - point.y * s, point.x * s + point.y * c)
    }

    /// Bounding box of every surface end point, after squaring up to the longest wall.
    static func bounds(of rooms: [RoomRecord], angle: Double) -> (min: SIMD2<Double>, max: SIMD2<Double>)? {
        var low = SIMD2<Double>(Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude)
        var high = SIMD2<Double>(-Double.greatestFiniteMagnitude, -Double.greatestFiniteMagnitude)
        var found = false
        for room in rooms {
            for surface in room.surfaces {
                for point in [surface.start.vector, surface.end.vector] {
                    let rotated = rotate(point, by: -angle)
                    low = simd_min(low, rotated)
                    high = simd_max(high, rotated)
                    found = true
                }
            }
        }
        return found ? (low, high) : nil
    }

    /// Overall width and depth of the plan in metres.
    static func extent(of rooms: [RoomRecord]) -> (width: Double, depth: Double) {
        let angle = dominantAngle(of: rooms)
        guard let box = bounds(of: rooms, angle: angle) else { return (0, 0) }
        return (box.max.x - box.min.x, box.max.y - box.min.y)
    }

    /// Finds doorways that two rooms both saw, and measures how well the two views agree.
    ///
    /// Each room places the doorway on its own side of the wall, so the two copies should sit
    /// a wall-thickness apart across the wall and line up along it.
    static func doorwayLinks(in rooms: [RoomRecord]) -> [DoorwayLink] {
        var links: [DoorwayLink] = []
        for i in rooms.indices {
            for j in rooms.indices where j > i {
                let passagesA = rooms[i].surfaces.filter { $0.kind == .door || $0.kind == .opening }
                let passagesB = rooms[j].surfaces.filter { $0.kind == .door || $0.kind == .opening }

                for a in passagesA {
                    var best: SurfaceRecord?
                    var bestDistance = 0.75 // metres; further apart than this is a different doorway
                    for b in passagesB {
                        let distance = simd_length(b.midpoint - a.midpoint)
                        if distance < bestDistance {
                            best = b
                            bestDistance = distance
                        }
                    }
                    guard let b = best else { continue }

                    let along = a.direction
                    let across = SIMD2<Double>(-along.y, along.x)
                    let delta = b.midpoint - a.midpoint
                    let alignment = min(abs(simd_dot(a.direction, b.direction)), 1)

                    links.append(DoorwayLink(
                        id: UUID(),
                        roomA: rooms[i].name,
                        roomB: rooms[j].name,
                        sidewaysOffsetCM: abs(simd_dot(delta, along)) * 100,
                        wallGapCM: abs(simd_dot(delta, across)) * 100,
                        widthDifferenceCM: abs(a.lengthMeters - b.lengthMeters) * 100,
                        angleDifferenceDegrees: acos(alignment) * 180 / Double.pi
                    ))
                }
            }
        }
        return links
    }
}

enum Units {
    /// 3.77 m -> 12′ 4.4″
    static func feetInches(_ meters: Double) -> String {
        let tenthsOfInch = Int((max(meters, 0) / 0.0254 * 10).rounded())
        let feet = tenthsOfInch / 120
        let inches = Double(tenthsOfInch % 120) / 10
        return "\(feet)′ " + String(format: "%.1f", inches) + "″"
    }

    static func inches(_ meters: Double) -> String {
        String(format: "%.1f in", meters / 0.0254)
    }

    static func meters(_ meters: Double) -> String {
        String(format: "%.2f m", meters)
    }

    static func centimeters(_ value: Double) -> String {
        String(format: "%.1f cm", value)
    }
}
