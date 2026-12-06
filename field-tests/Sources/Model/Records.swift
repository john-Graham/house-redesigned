import Foundation

// Plain, saveable records of what a scan found. Everything after the scan
// (plan drawing, measurements, saved runs) works from these, not from RoomPlan types.

/// A point on the floor plan, in metres. x and z are ARKit's horizontal axes.
struct PlanPoint: Codable, Equatable {
    var x: Double
    var z: Double
}

/// A wall, door, window or opening, flattened to a line on the floor plan.
struct SurfaceRecord: Codable, Equatable, Identifiable {
    enum Kind: String, Codable {
        case wall, door, window, opening
    }

    var id: UUID
    var kind: Kind
    /// 1-based, longest first within its kind and room.
    var number: Int
    var start: PlanPoint
    var end: PlanPoint
    var lengthMeters: Double
    var heightMeters: Double
    var confidence: String
    /// Tape measurement typed in by the user, in inches.
    var measuredInches: Double?

    var label: String {
        switch kind {
        case .wall: return "Wall \(number)"
        case .door: return "Door \(number)"
        case .window: return "Window \(number)"
        case .opening: return "Opening \(number)"
        }
    }

    /// Short tag drawn on the plan.
    var shortLabel: String {
        switch kind {
        case .wall: return "\(number)"
        case .door: return "D\(number)"
        case .window: return "W\(number)"
        case .opening: return "O\(number)"
        }
    }

    /// Scanned minus measured, in centimetres. Nil until a measurement is entered.
    var differenceCM: Double? {
        guard let measuredInches, measuredInches > 0 else { return nil }
        return (lengthMeters - measuredInches * 0.0254) * 100
    }
}

/// First guess at whether an object would be removed in an "empty shell" plan.
enum FurnitureGuess: String, Codable {
    case furniture, fixed, unsure

    static func guess(for category: String) -> FurnitureGuess {
        switch category {
        case "bed", "sofa", "chair", "table", "television":
            return .furniture
        case "sink", "toilet", "bathtub", "stove", "oven", "dishwasher", "fireplace", "stairs":
            return .fixed
        default:
            // storage, refrigerator, washerDryer and anything new
            return .unsure
        }
    }

    var label: String {
        switch self {
        case .furniture: return "Likely furniture"
        case .fixed: return "Likely fixed"
        case .unsure: return "Not sure"
        }
    }
}

struct ObjectRecord: Codable, Equatable, Identifiable {
    var id: UUID
    var category: String
    var center: PlanPoint
    var widthMeters: Double
    var heightMeters: Double
    var depthMeters: Double
    var confidence: String
    var furnitureGuess: FurnitureGuess
}

struct RoomRecord: Codable, Equatable, Identifiable {
    var id: UUID
    var name: String
    /// Scan order, starting at 0.
    var order: Int
    var surfaces: [SurfaceRecord]
    var objects: [ObjectRecord]
    /// What was said aloud while scanning this room. Missing in runs saved before voice naming.
    var spokenNotes: String? = nil

    func count(of kind: SurfaceRecord.Kind) -> Int {
        surfaces.filter { $0.kind == kind }.count
    }
}

/// One doorway that two different rooms both saw. This is the direct check on how well rooms link up.
struct DoorwayLink: Codable, Equatable, Identifiable {
    var id: UUID
    var roomA: String
    var roomB: String
    /// How far apart the doorway lands along the wall, seen from each room. Should be small.
    var sidewaysOffsetCM: Double
    /// Distance between the two rooms' wall faces at the doorway. Roughly the wall thickness.
    var wallGapCM: Double
    var widthDifferenceCM: Double
    var angleDifferenceDegrees: Double
}

struct RunRecord: Codable, Equatable, Identifiable {
    var id: UUID
    var date: Date
    var folderName: String
    var rooms: [RoomRecord]
    var links: [DoorwayLink]
    /// Size of the whole plan, squared up to the longest wall.
    var widthMeters: Double
    var depthMeters: Double
    /// Problems hit while joining or exporting.
    var exportNotes: [String]
    var files: [String]
    /// Free-text notes from the user.
    var notes: String

    var title: String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    var subtitle: String {
        let names = rooms.map(\.name).joined(separator: ", ")
        return "\(rooms.count) room\(rooms.count == 1 ? "" : "s"): \(names)"
    }
}
