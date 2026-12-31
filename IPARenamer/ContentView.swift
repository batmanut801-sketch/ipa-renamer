import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showPicker = false
    @State private var showSettings = false

    private var isBusy: Bool {
        model.isRenaming || model.isReading || model.isScanningDuplicates || model.isDeletingDuplicates
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    pickButton
                    presetSection
                    filesSection
                    duplicateButton
                    actionSection
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle("IPARenamer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .tint(Theme.accent)
            .sheet(isPresented: $showPicker) {
                DocumentPicker(
                    onPick: { urls in
                        showPicker = false
                        model.addFiles(urls)
                    },
                    onCancel: { showPicker = false }
                )
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(model)
            }
            .sheet(isPresented: $model.showDuplicates) {
                DuplicateFinderView()
                    .environmentObject(model)
            }
        }
    }

    // MARK: - Pick files

    private var pickButton: some View {
        Button {
            showPicker = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 48, height: 48)
                    Image(systemName: "folder.badge.plus")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.files.isEmpty ? "Choose IPA Files" : "Add More IPA Files")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Pick one or many .ipa files from Files")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.primaryGradient)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
            .shadow(color: Theme.accent.opacity(0.28), radius: 14, x: 0, y: 8)
            .opacity(isBusy ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel(model.files.isEmpty ? "Choose IPA files" : "Add more IPA files")
    }

    // MARK: - Presets

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Naming Preset")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
                Text("Edit in Settings")
                    .font(.caption)
                    .foregroundStyle(Theme.textFaint)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.presets) { preset in
                        presetChip(preset)
                    }
                }
                .padding(.vertical, 2)
            }
            exampleCard
        }
    }

    private func presetChip(_ preset: Preset) -> some View {
        let isSelected = preset.id == model.selectedPresetID
        return Button {
            model.selectedPresetID = preset.id
        } label: {
            Text(preset.name)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(isSelected ? Color.white : Theme.textSecondary)
                .background(isSelected ? Theme.accent : Theme.surface)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? Color.clear : Theme.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var exampleCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Example")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
            Text(model.exampleName)
                .font(.footnote.monospaced())
                .foregroundStyle(Theme.keep)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text("Pattern: \(model.selectedPreset.summary)")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 1)
        )
    }

    // MARK: - Files

    private var filesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(model.files.isEmpty ? "Files" : "Files (\(model.files.count))")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                if model.isReading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.accent)
                }
                Spacer()
                if !model.files.isEmpty {
                    Button("Clear") {
                        model.clearFiles()
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .disabled(isBusy)
                }
            }
            if model.files.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "tray")
                        .font(.title3)
                        .foregroundStyle(Theme.textTertiary)
                    Text("No files yet. Tap \"Choose IPA Files\" to pick one or many .ipa files from the Files app.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .card(padding: 16)
            } else {
                ForEach(model.files) { file in
                    FileRow(file: file, newName: model.newName(for: file))
                }
            }
        }
    }

    // MARK: - Duplicates

    private var duplicateDisabled: Bool {
        model.files.count < 2 || model.isScanningDuplicates || model.isDeletingDuplicates || model.isRenaming || model.isReading
    }

    private var duplicateButton: some View {
        Button {
            model.findDuplicates()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                        .frame(width: 40, height: 40)
                    if model.isScanningDuplicates {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Theme.accent)
                    } else {
                        Image(systemName: "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isScanningDuplicates ? "Checking for Duplicates…" : "Find Duplicates")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    Text("Same file content, or same bundle ID and version")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textFaint)
            }
            .card(padding: 14)
            .opacity(duplicateDisabled ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(duplicateDisabled)
    }

    // MARK: - Action

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let status = model.statusMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 1)
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 1)
                )
            }
            Button {
                model.renameAll()
            } label: {
                HStack(spacing: 8) {
                    if model.isRenaming {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "pencil.and.outline")
                    }
                    Text(renameButtonTitle)
                        .font(.headline)
                }
                .foregroundStyle(canRename || model.isRenaming ? Color.white : Theme.textFaint)
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(
                    canRename || model.isRenaming
                        ? Theme.primaryGradient
                        : LinearGradient(colors: [Theme.surface, Theme.surface], startPoint: .top, endPoint: .bottom)
                )
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 1)
                )
                .shadow(color: canRename ? Theme.accent.opacity(0.3) : Color.clear, radius: 12, x: 0, y: 6)
            }
            .buttonStyle(.plain)
            .disabled(!canRename)

            if model.readyCount > 0 && !model.isRenaming {
                Text("Files with the correct name are skipped. Name collisions get -1, -2, and so on.")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var canRename: Bool {
        model.readyCount > 0 && !isBusy
    }

    private var renameButtonTitle: String {
        if model.isRenaming { return "Renaming…" }
        return model.readyCount == 1 ? "Rename 1 File" : "Rename \(model.readyCount) Files"
    }
}

// MARK: - File row

struct FileRow: View {
    let file: SelectedIPA
    let newName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                iconBadge
                VStack(alignment: .leading, spacing: 3) {
                    Text(file.originalName)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    if let meta = file.metadata {
                        newNameView
                    } else if let error = file.error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.delete)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Theme.accent)
                            Text("Reading Info.plist…")
                                .font(.footnote)
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            if let meta = file.metadata {
                Divider()
                    .overlay(Theme.divider)
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10, alignment: .topLeading),
                        GridItem(.flexible(), spacing: 10, alignment: .topLeading)
                    ],
                    alignment: .leading,
                    spacing: 10
                ) {
                    metaTile("Name", meta.displayName)
                    metaTile("Version", meta.version)
                    metaTile("Build", meta.build)
                    metaTile("Bundle ID", meta.bundleID)
                    metaTile("Bundle name", meta.bundleName)
                    metaTile("App folder", meta.appFolderName)
                }
            }
        }
        .card(padding: 14)
    }

    private var iconBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(iconColor.opacity(0.14))
                .frame(width: 40, height: 40)
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(iconColor)
        }
    }

    private var iconName: String {
        if file.metadata != nil { return "shippingbox.fill" }
        if file.error != nil { return "exclamationmark.triangle.fill" }
        return "shippingbox"
    }

    private var iconColor: Color {
        if file.metadata != nil { return Theme.accent }
        if file.error != nil { return Theme.delete }
        return Theme.textTertiary
    }

    @ViewBuilder
    private var newNameView: some View {
        let target = newName ?? file.originalName
        let isSame = target == file.originalName
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "arrow.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isSame ? Theme.textFaint : Theme.accent)
                Text(target)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isSame ? Theme.textSecondary : Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isSame {
                Text("Name is already correct")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.leading, 16)
            }
        }
    }

    private func metaTile(_ label: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
            Text(value ?? "—")
                .font(.caption.monospaced())
                .foregroundStyle(value == nil ? Theme.textFaint : Theme.text.opacity(0.92))
                .lineLimit(2)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Reusable controls

struct LabeledField: View {
    let title: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.field)
                .foregroundStyle(Theme.text)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SeparatorChooser: View {
    @Binding var separator: String

    private let options: [(label: String, value: String)] = [
        ("-", "-"), ("_", "_"), (".", "."), ("Space", " "), ("None", "")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    Button {
                        separator = option.value
                    } label: {
                        Text(option.label)
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(.white)
                            .background(separator == option.value ? Theme.accent : Theme.field)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(separator == option.value ? Color.clear : Theme.stroke, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            TextField("Custom separator", text: $separator)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.field)
                .foregroundStyle(Theme.text)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 1)
                )
                .onChange(of: separator) { _, newValue in
                    if newValue.count > 4 {
                        separator = String(newValue.prefix(4))
                    }
                }
        }
    }
}
