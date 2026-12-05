import Foundation
import SwiftUI

/// Where runs live on disk: Documents/Runs/<date>/ with run.json plus the exported models.
/// The Documents folder shows up in the Files app under "On My iPhone > House Tests".
enum RunFiles {
    static var runsFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Runs", isDirectory: true)
    }

    static func folder(named name: String) -> URL {
        runsFolder.appendingPathComponent(name, isDirectory: true)
    }

    static func folderName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HHmmss"
        return formatter.string(from: date)
    }

    static func write(_ run: RunRecord) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(run)
        let runFolder = RunFiles.folder(named: run.folderName)
        try FileManager.default.createDirectory(at: runFolder, withIntermediateDirectories: true)
        try data.write(to: runFolder.appendingPathComponent("run.json"), options: .atomic)
    }

    static func loadAll() -> [RunRecord] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let folders = (try? FileManager.default.contentsOfDirectory(
            at: runsFolder,
            includingPropertiesForKeys: nil
        )) ?? []

        var runs: [RunRecord] = []
        for folder in folders {
            let file = folder.appendingPathComponent("run.json")
            guard let data = try? Data(contentsOf: file),
                  let run = try? decoder.decode(RunRecord.self, from: data) else { continue }
            runs.append(run)
        }
        return runs.sorted { $0.date > $1.date }
    }
}

@MainActor
final class RunStore: ObservableObject {
    @Published private(set) var runs: [RunRecord] = []

    init() {
        runs = RunFiles.loadAll()
    }

    func run(id: UUID) -> RunRecord? {
        runs.first { $0.id == id }
    }

    /// Adds a run the exporter has already written to disk.
    func add(_ run: RunRecord) {
        runs.removeAll { $0.id == run.id }
        runs.insert(run, at: 0)
    }

    /// Saves edits made on the results screen (tape measurements, notes).
    func update(_ run: RunRecord) {
        if let index = runs.firstIndex(where: { $0.id == run.id }) {
            runs[index] = run
        }
        try? RunFiles.write(run)
    }

    func delete(at offsets: IndexSet) {
        for index in offsets {
            try? FileManager.default.removeItem(at: RunFiles.folder(named: runs[index].folderName))
        }
        runs.remove(atOffsets: offsets)
    }

    /// The run's files that actually exist, for sharing.
    func fileURLs(for run: RunRecord) -> [URL] {
        let folder = RunFiles.folder(named: run.folderName)
        var urls: [URL] = []
        for name in run.files {
            let url = folder.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) {
                urls.append(url)
            }
        }
        return urls
    }
}
