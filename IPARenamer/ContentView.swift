import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showPicker = false
    @State private var showSettings = false
    @State private var showPresets = false

    private let background = Color(red: 0.06, green: 0.07, blue: 0.10)
    private let card = Color(red: 0.12, green: 0.13, blue: 0.18)
    private let accent = Color(red: 0.30, green: 0.60, blue: 1.00)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    pickButton
                    presetSection
                    optionsCard
                    filesSection
                    duplicateSection
                    actionSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(background.ignoresSafeArea())
            .navigationTitle("IPA Renamer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showPicker = true
                    } label: {
                        Label("Add IPA Files", systemImage: "plus")
                    }
                    .accessibilityLabel("Add IPA files")
                }
            }
            .tint(accent)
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
            .sheet(isPresented: $showPresets) {
                PresetListView()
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
            HStack(spacing: 12) {
                Image(systemName: "folder.badge.plus")
                    .font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.files.isEmpty ? "Choose IPA Files" : "Add More IPA Files")
                        .font(.headline)
                    Text("Pick one or many .ipa files from Files")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(accent.opacity(0.25))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(accent.opacity(0.7), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(model.isRenaming || model.isScanningDuplicates || model.isDeletingDuplicates)
    }

    // MARK: - Presets

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Naming Preset")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    showPresets = true
                } label: {
                    Label("Edit Presets", systemImage: "slider.horizontal.3")
                        .font(.subheadline)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.presets) { preset in
                        presetChip(preset)
                    }
                }
                .padding(.vertical, 2)
            }
            Text("Example: \(model.exampleName)")
                .font(.footnote.monospaced())
                .foregroundStyle(Color.green)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func presetChip(_ preset: Preset) -> some View {
        let isSelected = preset.id == model.selectedPresetID
        return Button {
            model.selectedPresetID = preset.id
        } label: {
            Text(preset.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.8))
                .background(isSelected ? accent : card)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? accent : Color.white.opacity(0.15), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Options

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Options for \"\(model.selectedPreset.name)\"")
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(2)
            VStack(alignment: .leading, spacing: 8) {
                Text("Separator")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                SeparatorChooser(separator: Binding(
                    get: { model.selectedPreset.separator },
                    set: { newValue in
                        model.updateSelectedPreset { $0.separator = String(newValue.prefix(4)) }
                    }
                ))
            }
            HStack(alignment: .top, spacing: 10) {
                LabeledField(title: "Prefix", placeholder: "None", text: Binding(
                    get: { model.selectedPreset.prefix },
                    set: { newValue in
                        model.updateSelectedPreset { $0.prefix = String(newValue.prefix(24)) }
                    }
                ))
                LabeledField(title: "Suffix", placeholder: "None", text: Binding(
                    get: { model.selectedPreset.suffix },
                    set: { newValue in
                        model.updateSelectedPreset { $0.suffix = String(newValue.prefix(24)) }
                    }
                ))
            }
            Text("Pattern: \(model.selectedPreset.summary). To change the fields or their order, tap Edit Presets.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Files

    private var filesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.files.isEmpty ? "Files" : "Files (\(model.files.count))")
                    .font(.headline)
                    .foregroundStyle(.white)
                if model.isReading {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                if !model.files.isEmpty {
                    Button("Clear") {
                        model.clearFiles()
                    }
                    .font(.subheadline)
                    .disabled(model.isRenaming || model.isReading || model.isScanningDuplicates || model.isDeletingDuplicates)
                }
            }
            if model.files.isEmpty {
                Text("No files yet. Tap \"Choose IPA Files\" to pick one or many .ipa files from the Files app.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(card)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                ForEach(model.files) { file in
                    FileRow(file: file, newName: model.newName(for: file))
                }
            }
        }
    }

    // MARK: - Duplicates

    private var duplicateSection: some View {
        Button {
            model.findDuplicates()
        } label: {
            HStack(spacing: 12) {
                if model.isScanningDuplicates {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "doc.on.doc")
                        .font(.title3)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isScanningDuplicates ? "Checking for Duplicates…" : "Find Duplicates")
                        .font(.headline)
                    Text("Same file content, or same bundle ID and version")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(card)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(model.files.count < 2 || model.isScanningDuplicates || model.isDeletingDuplicates || model.isRenaming || model.isReading)
    }

    // MARK: - Action

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let status = model.statusMessage {
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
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
                .foregroundStyle(.white)
                .padding(16)
                .frame(maxWidth: .infinity)
                .background(canRename ? accent : Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(!canRename)

            if model.readyCount > 0 && !model.isRenaming {
                Text("Files with the correct name are skipped. Name collisions get -1, -2, and so on.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var canRename: Bool {
        model.readyCount > 0 && !model.isRenaming && !model.isReading && !model.isScanningDuplicates && !model.isDeletingDuplicates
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

    private let card = Color(red: 0.12, green: 0.13, blue: 0.18)
    private let accent = Color(red: 0.30, green: 0.60, blue: 1.00)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(file.originalName)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(2)
                .truncationMode(.middle)
            if let meta = file.metadata {
                newNameView
                Divider()
                    .overlay(Color.white.opacity(0.12))
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
                    metaRow("Name", meta.displayName)
                    metaRow("Bundle name", meta.bundleName)
                    metaRow("Version", meta.version)
                    metaRow("Build", meta.build)
                    metaRow("Bundle ID", meta.bundleID)
                    metaRow("App folder", meta.appFolderName)
                }
            } else if let error = file.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Reading Info.plist…")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var newNameView: some View {
        let target = newName ?? file.originalName
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "arrow.turn.down.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(target)
                    .font(.headline)
                    .foregroundStyle(target == file.originalName ? Color.white.opacity(0.55) : Color.white)
                    .fixedSize(horizontal: false, vertical: true)
                if target == file.originalName {
                    Text("Name is already correct")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
    }

    private func metaRow(_ label: String, _ value: String?) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .gridColumnAlignment(.leading)
            Text(value ?? "—")
                .font(.caption.monospaced())
                .foregroundStyle(value == nil ? Color.white.opacity(0.35) : Color.white.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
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
                .foregroundStyle(.white.opacity(0.7))
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))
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
                            .background(separator == option.value ? Color.blue : Color.white.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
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
                .background(Color.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .onChange(of: separator) { _, newValue in
                    if newValue.count > 4 {
                        separator = String(newValue.prefix(4))
                    }
                }
        }
    }
}
