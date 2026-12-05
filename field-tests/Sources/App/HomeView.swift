import SwiftUI
import RoomPlan

/// Start screen: begin a Test 1 scan, or open a saved run.
struct HomeView: View {
    @EnvironmentObject private var store: RunStore
    @State private var path: [UUID] = []
    @State private var isScanning = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Test 1: Linking rooms")
                            .font(.headline)
                        Text("Scan rooms one at a time, carrying the phone through each doorway. The app joins them into one plan so you can check it against a tape measure.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button {
                            isScanning = true
                        } label: {
                            Label("Start a scan", systemImage: "viewfinder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(!RoomCaptureSession.isSupported)

                        if !RoomCaptureSession.isSupported {
                            Text("This device can't run room scanning. It needs an iPhone Pro or iPad Pro with LiDAR.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Saved runs") {
                    if store.runs.isEmpty {
                        Text("No runs yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.runs) { run in
                        NavigationLink(value: run.id) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(run.title)
                                Text(run.subtitle)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        store.delete(at: offsets)
                    }
                }
            }
            .navigationTitle("House tests")
            .navigationDestination(for: UUID.self) { id in
                if let run = store.run(id: id) {
                    ResultsView(run: run)
                } else {
                    Text("This run is no longer saved.")
                }
            }
        }
        .fullScreenCover(isPresented: $isScanning) {
            ScanScreen { run in
                isScanning = false
                if let run {
                    store.add(run)
                    path = [run.id]
                }
            }
        }
    }
}
