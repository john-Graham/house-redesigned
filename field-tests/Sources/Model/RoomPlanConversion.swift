import Foundation
import RoomPlan
import simd

// Turns RoomPlan's captured rooms into the plain records in Records.swift.

extension SurfaceRecord {
    /// A RoomPlan surface's transform sits at its centre, with its local x axis running along its length.
    init(kind: Kind, number: Int, surface: CapturedRoom.Surface) {
        let transform = surface.transform
        let center = SIMD2<Double>(Double(transform.columns.3.x), Double(transform.columns.3.z))
        var axis = SIMD2<Double>(Double(transform.columns.0.x), Double(transform.columns.0.z))
        let axisLength = simd_length(axis)
        axis = axisLength > 0.0001 ? axis / axisLength : SIMD2<Double>(1, 0)

        let length = Double(surface.dimensions.x)
        let a = center - axis * (length / 2)
        let b = center + axis * (length / 2)

        self.init(
            id: UUID(),
            kind: kind,
            number: number,
            start: PlanPoint(x: a.x, z: a.y),
            end: PlanPoint(x: b.x, z: b.y),
            lengthMeters: length,
            heightMeters: Double(surface.dimensions.y),
            confidence: String(describing: surface.confidence),
            measuredInches: nil
        )
    }
}

extension ObjectRecord {
    init(object: CapturedRoom.Object) {
        let transform = object.transform
        let category = String(describing: object.category)
        self.init(
            id: UUID(),
            category: category,
            center: PlanPoint(x: Double(transform.columns.3.x), z: Double(transform.columns.3.z)),
            widthMeters: Double(object.dimensions.x),
            heightMeters: Double(object.dimensions.y),
            depthMeters: Double(object.dimensions.z),
            confidence: String(describing: object.confidence),
            furnitureGuess: FurnitureGuess.guess(for: category)
        )
    }
}

extension RoomRecord {
    init(name: String, order: Int, room: CapturedRoom) {
        let surfaces =
            RoomRecord.numbered(.wall, room.walls)
            + RoomRecord.numbered(.door, room.doors)
            + RoomRecord.numbered(.opening, room.openings)
            + RoomRecord.numbered(.window, room.windows)

        var objects: [ObjectRecord] = []
        for object in room.objects {
            objects.append(ObjectRecord(object: object))
        }

        self.init(id: UUID(), name: name, order: order, surfaces: surfaces, objects: objects)
    }

    /// Longest first, so "Wall 1" is always the longest wall in the room.
    private static func numbered(_ kind: SurfaceRecord.Kind, _ list: [CapturedRoom.Surface]) -> [SurfaceRecord] {
        let sorted = list.sorted { $0.dimensions.x > $1.dimensions.x }
        var records: [SurfaceRecord] = []
        for (index, surface) in sorted.enumerated() {
            records.append(SurfaceRecord(kind: kind, number: index + 1, surface: surface))
        }
        return records
    }
}

/// Suggests a room name from what was detected in it. The user can always change it.
enum RoomNamer {
    static func suggestName(for room: CapturedRoom, number: Int) -> String {
        var categories = Set<String>()
        for object in room.objects {
            categories.insert(String(describing: object.category))
        }

        if categories.contains("toilet") || categories.contains("bathtub") {
            return "Bathroom"
        }
        if !categories.isDisjoint(with: ["stove", "oven", "refrigerator", "dishwasher"]) {
            return "Kitchen"
        }
        if categories.contains("bed") {
            return "Bedroom"
        }
        if categories.contains("washerDryer") {
            return "Laundry"
        }
        if categories.contains("sofa") || categories.contains("television") {
            return "Living room"
        }
        return "Room \(number)"
    }
}
