import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showClearConfirm = false
    @State private var showPresets = false

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    private var appBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    aboutCard
                    presetsSection
                    duplicatesSection
                    logsSection
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .background(AppBackground())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .tint(Theme.accent)
            .sheet(isPresented: $showPresets) {
                PresetListView()
                    .environmentObject(model)
            }
            .confirmationDialog("Clear the log and Logs.txt?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Clear Log", role: .destructive) { model.clearLogs() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.primaryGradient)
                        .frame(width: 46, height: 46)
                    Image(systemName: "shippingbox.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("IPARenamer")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.text)
                    Text("Version \(appVersion) (build \(appBuild))")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer(minLength: 0)
            }
            Text("Rename IPA files on your iPhone from the real values inside each IPA. No jailbreak. No computer.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
                .overlay(Theme.divider)
            Text("I'm here helping the community and would appreciate your help. Venmo me at https://venmo.com/u/Frank-Contreras-80")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: URL(string: "https://venmo.com/u/Frank-Contreras-80")!) {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                    Text("Open Venmo")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.accent.opacity(0.9))
                .clipShape(Capsule())
            }
        }
        .card(padding: 16)
    }

    // MARK: - Presets

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Presets")
            groupCard {
                settingsButton(
                    icon: "slider.horizontal.3",
                    title: "Edit Presets",
                    subtitle: "Fields, order, separator, prefix and suffix",
                    color: Theme.accent,
                    showsChevron: true
                ) {
                    showPresets = true
                }
                rowDivider
                settingsButton(
                    icon: "arrow.counterclockwise",
                    title: "Reset Built-in Presets",
                    subtitle: "Your own presets are kept",
                    color: Theme.textSecondary
                ) {
                    model.resetBuiltInPresets()
                }
            }
            Text("Built-in presets can be changed too. Reset restores them and keeps your own presets.")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Duplicates

    private var duplicatesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Duplicates")
            groupCard {
                Toggle(isOn: $model.moveDuplicatesToOldCopies) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Move to Old Copies folder")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                        Text("Safer option. Nothing is deleted.")
                            .font(.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .tint(Theme.keep)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            Text(model.moveDuplicatesToOldCopies
                 ? "Removed copies go to Files → On My iPhone → IPARenamer → Old Copies. Nothing is deleted."
                 : "Removed copies are deleted for good. This cannot be undone.")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Logs

    private var logsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Logs")
            groupCard {
                NavigationLink {
                    LogListView()
                } label: {
                    settingsRow(
                        icon: "list.bullet.rectangle",
                        title: "View Log (\(model.logs.count))",
                        subtitle: "Every rename, move, skip and error",
                        color: Theme.move,
                        showsChevron: true
                    )
                }
                .buttonStyle(.plain)
                rowDivider
                settingsButton(
                    icon: "trash",
                    title: "Clear Log",
                    subtitle: "Also clears Logs.txt",
                    color: Theme.delete
                ) {
                    showClearConfirm = true
                }
            }
            Text("Renames and read errors are saved to Logs.txt in the app folder: On My iPhone › IPARenamer › Logs.txt")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Pieces

    private var rowDivider: some View {
        Divider()
            .overlay(Theme.divider)
            .padding(.leading, 14)
    }

    private func groupCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 1)
        )
    }

    private func settingsButton(
        icon: String,
        title: String,
        subtitle: String?,
        color: Color,
        showsChevron: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            settingsRow(icon: icon, title: title, subtitle: subtitle, color: color, showsChevron: showsChevron)
        }
        .buttonStyle(.plain)
    }

    private func settingsRow(
        icon: String,
        title: String,
        subtitle: String?,
        color: Color,
        showsChevron: Bool
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(color.opacity(0.16))
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textFaint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

// MARK: - Log

struct LogListView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            if model.logs.isEmpty {
                emptyState
                    .padding(.horizontal, Theme.pagePadding)
                    .padding(.top, 24)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(model.logs.reversed()) { entry in
                        LogRow(entry: entry)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Theme.stroke, lineWidth: 1)
                            )
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
        }
        .background(AppBackground())
        .navigationTitle("Log")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text")
                .font(.largeTitle)
                .foregroundStyle(Theme.textTertiary)
            Text("No log entries yet.")
                .font(.headline)
                .foregroundStyle(Theme.text)
            Text("Rename some IPAs and the results will show here.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 28)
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
        case .renamed: return Theme.keep
        case .moved: return Theme.move
        case .deleted: return Theme.delete
        case .failed: return Theme.delete
        case .skipped: return Theme.warning
        case .info: return Theme.accent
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
                    .foregroundStyle(Theme.text.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 2)
    }
}
