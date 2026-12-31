import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showClearConfirm = false

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    private var appBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("About") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("IPARenamer")
                            .font(.title2.weight(.bold))
                        Text("Version \(appVersion) (build \(appBuild))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("Rename IPA files on your iPhone from the real values inside each IPA. No jailbreak. No computer.")
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("I'm here helping the community and would appreciate your help. Venmo me at https://venmo.com/u/Frank-Contreras-80")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                        Link(destination: URL(string: "https://venmo.com/u/Frank-Contreras-80")!) {
                            Label("Open Venmo", systemImage: "heart.fill")
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    NavigationLink {
                        LogListView()
                    } label: {
                        Label("View Log (\(model.logs.count))", systemImage: "list.bullet.rectangle")
                    }
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("Clear Log", systemImage: "trash")
                    }
                } header: {
                    Text("Logs")
                } footer: {
                    Text("Renames and read errors are saved to Logs.txt in the app folder: On My iPhone › IPARenamer › Logs.txt")
                }

                Section {
                    Button {
                        model.resetBuiltInPresets()
                    } label: {
                        Label("Reset Built-in Presets", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text("Presets")
                } footer: {
                    Text("This restores the original built-in presets. Your own presets are kept.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Clear the log and Logs.txt?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Clear Log", role: .destructive) { model.clearLogs() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct LogListView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.logs.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("No log entries yet.")
                        .font(.headline)
                    Text("Rename some IPAs and the results will show here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
            } else {
                List {
                    ForEach(model.logs.reversed()) { entry in
                        LogRow(entry: entry)
                    }
                }
            }
        }
        .navigationTitle("Log")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LogRow: View {
    let entry: LogEntry

    private var iconName: String {
        switch entry.kind {
        case .renamed: return "checkmark.circle.fill"
        case .moved: return "folder.circle.fill"
        case .deleted: return "trash.circle.fill"
        case .failed: return "xmark.octagon.fill"
        case .skipped: return "minus.circle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var iconColor: Color {
        switch entry.kind {
        case .renamed: return .green
        case .moved: return .blue
        case .deleted: return .red
        case .failed: return .red
        case .skipped: return .orange
        case .info: return .blue
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: iconName)
                .foregroundStyle(iconColor)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.message)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
