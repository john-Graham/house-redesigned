import Foundation
import RoomPlan

/// Joins the scanned rooms, writes the files for a run, and returns its record.
enum Exporter {
    static func buildRun(rooms: [RoomRecord], captures: [CapturedRoom]) async -> RunRecord {
        let date = Date()
        let folderName = RunFiles.folderName(for: date)
        let folder = RunFiles.folder(named: folderName)
        var problems: [String] = []
        var files: [String] = []

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            problems.append("Could not create the run folder: \(error.localizedDescription)")
        }

        // Each room on its own: a USDZ to open in Blender, and RoomPlan's full data as JSON.
        for (index, capture) in captures.enumerated() {
            let base = "room-\(index + 1)"
            do {
                let data = try JSONEncoder().encode(capture)
                try data.write(to: folder.appendingPathComponent("\(base)-roomplan.json"), options: .atomic)
                files.append("\(base)-roomplan.json")
            } catch {
                problems.append("Room \(index + 1): could not save RoomPlan data (\(error.localizedDescription)).")
            }
            do {
                try capture.export(to: folder.appendingPathComponent("\(base).usdz"), exportOptions: .parametric)
                files.append("\(base).usdz")
            } catch {
                problems.append("Room \(index + 1): could not export a model (\(error.localizedDescription)).")
            }
        }

        // All rooms joined into one structure. This is the file that shows seams between rooms.
        do {
            let builder = StructureBuilder(options: [.beautifyObjects])
            let structure = try await builder.capturedStructure(from: captures)
            try structure.export(
                to: folder.appendingPathComponent("house.usdz"),
                metadataURL: nil,
                modelProvider: nil,
                exportOptions: .parametric
            )
            files.insert("house.usdz", at: 0)
        } catch {
            problems.append("Could not join the rooms into one model: \(error.localizedDescription)")
        }

        files.append("run.json")
        let extent = PlanGeometry.extent(of: rooms)
        let run = RunRecord(
            id: UUID(),
            date: date,
            folderName: folderName,
            rooms: rooms,
            links: PlanGeometry.doorwayLinks(in: rooms),
            widthMeters: extent.width,
            depthMeters: extent.depth,
            exportNotes: problems,
            files: files,
            notes: ""
        )
        try? RunFiles.write(run)
        return run
    }
}
