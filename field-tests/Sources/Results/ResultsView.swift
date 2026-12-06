import SwiftUI
import UIKit

/// What a run found: the joined plan, how well shared doorways line up,
/// and every wall's scanned length next to a box for your tape measurement.
struct ResultsView: View {
    @EnvironmentObject private var store: RunStore
    @State private var run: RunRecord

    /// Test 1's pass bar: scanned walls within this many centimetres of the tape.
    static let passLimitCM: Double = 5

    init(run: RunRecord) {
        _run = State(initialValue: run)
    }

    var body: some View {
        List {
            Section {
                PlanCanvas(rooms: run.rooms)
                    .frame(height: 300)
                    .listRowInsets(EdgeInsets())
            } footer: {
                Text("Purple marks doors and openings, white marks windows, small squares are objects.")
            }

            Section("Summary") {
                LabeledContent("Rooms", value: "\(run.rooms.count)")
                LabeledContent(
                    "Overall size",
                    value: "\(Units.feetInches(run.widthMeters)) × \(Units.feetInches(run.depthMeters))"
                )
                if let summary = checkSummary {
                    LabeledContent("Tape checks", value: summary)
                } else {
                    Text("Type tape measurements in below to see how close the scan is.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(run.exportNotes, id: \.self) { note in
                    Label(note, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                }
            }

            Section {
                if run.links.isEmpty {
                    Text("No doorway was seen from both sides. Scan connected rooms and include the doorway in each.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(run.links) { link in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(link.roomA) ↔ \(link.roomB)")
                            .font(.subheadline.weight(.semibold))
                        Text("Sideways offset \(Units.centimeters(link.sidewaysOffsetCM)) · gap between sides \(Units.centimeters(link.wallGapCM))")
                            .font(.footnote.monospacedDigit())
                        Text("Width differs \(Units.centimeters(link.widthDifferenceCM)) · angle differs \(String(format: "%.1f", link.angleDifferenceDegrees))°")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Doorways shared by two rooms")
            } footer: {
                Text("Sideways offset is how far apart the same doorway lands when seen from each room. A few centimetres or less means the rooms linked well. The gap between sides is roughly the wall's thickness.")
            }

            ForEach(run.rooms.indices, id: \.self) { index in
                roomSection(index: index)
            }

            Section("Files") {
                let urls = store.fileURLs(for: run)
                if urls.isEmpty {
                    Text("No files were saved for this run.")
                        .foregroundStyle(.secondary)
                } else {
                    ShareLink(items: urls) {
                        Label("Share \(urls.count) files", systemImage: "square.and.arrow.up")
                    }
                }
                Text("Also in the Files app: On My iPhone › House Tests › Runs › \(run.folderName). Open house.usdz in Blender to look for seams where rooms meet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Notes") {
                TextField("What went wrong, what looked off", text: $run.notes, axis: .vertical)
                    .lineLimit(3...8)
            }
        }
        .navigationTitle(run.title)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.resignFirstResponder),
                        to: nil,
                        from: nil,
                        for: nil
                    )
                }
            }
        }
        .onChange(of: run) { _, newValue in
            store.update(newValue)
        }
    }

    private func roomSection(index: Int) -> some View {
        let room = run.rooms[index]
        return Section {
            PlanCanvas(rooms: [room], showSurfaceLabels: true, colorOffset: index)
                .frame(height: 220)
                .listRowInsets(EdgeInsets())

            ForEach($run.rooms[index].surfaces) { $surface in
                if surface.kind != .window {
                    SurfaceRow(surface: $surface)
                }
            }

            if let spoken = room.spokenNotes, !spoken.isEmpty {
                Label("Said while scanning: “\(spoken)”", systemImage: "mic")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !room.objects.isEmpty {
                DisclosureGroup("\(room.objects.count) objects found") {
                    ForEach(room.objects) { object in
                        LabeledContent(object.category, value: object.furnitureGuess.label)
                            .font(.footnote)
                    }
                }
            }
        } header: {
            Text(room.name)
        } footer: {
            Text("Numbers on the plan match the walls below. D is a door, O an opening.")
        }
    }

    private var checkSummary: String? {
        var differences: [Double] = []
        for room in run.rooms {
            for surface in room.surfaces {
                if let difference = surface.differenceCM {
                    differences.append(abs(difference))
                }
            }
        }
        guard !differences.isEmpty else { return nil }
        let within = differences.filter { $0 <= ResultsView.passLimitCM }.count
        let worst = differences.max() ?? 0
        return "\(within) of \(differences.count) within 5 cm · worst \(Units.centimeters(worst))"
    }
}

/// One wall or doorway: its scanned length, a box for the tape measurement, and the difference.
struct SurfaceRow: View {
    @Binding var surface: SurfaceRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(surface.label)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Units.feetInches(surface.lengthMeters)) · \(Units.inches(surface.lengthMeters))")
                    .font(.subheadline.monospacedDigit())
            }
            HStack {
                TextField("Tape, in inches", value: $surface.measuredInches, format: .number)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 170)
                Spacer()
                if let difference = surface.differenceCM {
                    let passes = abs(difference) <= ResultsView.passLimitCM
                    Label(
                        "\(String(format: "%+.1f", difference)) cm",
                        systemImage: passes ? "checkmark.circle" : "exclamationmark.circle"
                    )
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(passes ? Color.green : Color.red)
                } else {
                    Text("\(Units.meters(surface.lengthMeters)) scanned")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
