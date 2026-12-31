import SwiftUI

struct PresetListView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var newPresetID: UUID?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.presets) { preset in
                        NavigationLink {
                            PresetEditorView(presetID: preset.id)
                        } label: {
                            PresetRow(preset: preset, isSelected: preset.id == model.selectedPresetID)
                        }
                        .listRowBackground(Theme.surface)
                        .listRowSeparatorTint(Theme.divider)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if !preset.isBuiltIn {
                                Button(role: .destructive) {
                                    model.deletePreset(preset)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .onMove { source, destination in
                        model.movePresets(from: source, to: destination)
                    }
                } header: {
                    Text("Tap a preset to edit it. Use Edit to reorder. Swipe a custom preset to delete it.")
                        .foregroundStyle(Theme.textTertiary)
                }
                Section {
                    Button {
                        let preset = model.addCustomPreset()
                        newPresetID = preset.id
                    } label: {
                        Label("New Preset", systemImage: "plus.circle.fill")
                            .foregroundStyle(Theme.accent)
                    }
                    .listRowBackground(Theme.surface)
                    .listRowSeparatorTint(Theme.divider)
                } footer: {
                    Text("Built-in presets can be changed too. You can reset them in Settings.")
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .tint(Theme.accent)
            .navigationDestination(item: $newPresetID) { id in
                PresetEditorView(presetID: id)
            }
        }
    }
}

struct PresetRow: View {
    let preset: Preset
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSelected ? Theme.accent : Theme.textFaint)
            VStack(alignment: .leading, spacing: 3) {
                Text(preset.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.text)
                Text(preset.summary)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                if preset.isBuiltIn {
                    Text("Built-in")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }
}

struct PresetEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let presetID: UUID

    private var preset: Preset? {
        model.presets.first(where: { $0.id == presetID })
    }

    var body: some View {
        Group {
            if let preset = preset {
                editor(for: preset)
            } else {
                Text("Preset not found.")
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppBackground())
            }
        }
        .navigationTitle("Edit Preset")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func editor(for preset: Preset) -> some View {
        Form {
            Section("Preset Name") {
                TextField("Preset name", text: Binding(
                    get: { self.preset?.name ?? "" },
                    set: { newValue in model.updatePreset(presetID) { $0.name = newValue } }
                ))
                .autocorrectionDisabled()
                .foregroundStyle(Theme.text)
                .listRowBackground(Theme.surface)
            }

            Section {
                ForEach(preset.fields, id: \.self) { field in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(field.label)
                                .foregroundStyle(Theme.text)
                            Text(field.detail)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Text(sampleValue(for: field))
                            .font(.caption.monospaced())
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .listRowBackground(Theme.surface)
                }
                .onDelete { offsets in
                    model.updatePreset(presetID) { $0.fields.remove(atOffsets: offsets) }
                }
                .onMove { source, destination in
                    model.updatePreset(presetID) { $0.fields.move(fromOffsets: source, toOffset: destination) }
                }
                Menu {
                    ForEach(PresetField.allCases.filter { !preset.fields.contains($0) }) { field in
                        Button(field.label) {
                            model.updatePreset(presetID) { $0.fields.append(field) }
                        }
                    }
                } label: {
                    Label("Add Field", systemImage: "plus.circle")
                }
                .listRowBackground(Theme.surface)
            } header: {
                Text("Fields (in order)")
                    .foregroundStyle(Theme.textTertiary)
            } footer: {
                Text("Use Edit to reorder or delete fields. Fields with no value are skipped.")
                    .foregroundStyle(Theme.textTertiary)
            }

            Section("Separator") {
                SeparatorChooser(separator: Binding(
                    get: { self.preset?.separator ?? "" },
                    set: { newValue in model.updatePreset(presetID) { $0.separator = String(newValue.prefix(4)) } }
                ))
                .listRowBackground(Theme.surface)
            }

            Section("Prefix and Suffix") {
                VStack(alignment: .leading, spacing: 12) {
                    LabeledField(title: "Prefix", placeholder: "None", text: Binding(
                        get: { self.preset?.prefix ?? "" },
                        set: { newValue in model.updatePreset(presetID) { $0.prefix = String(newValue.prefix(24)) } }
                    ))
                    LabeledField(title: "Suffix", placeholder: "None", text: Binding(
                        get: { self.preset?.suffix ?? "" },
                        set: { newValue in model.updatePreset(presetID) { $0.suffix = String(newValue.prefix(24)) } }
                    ))
                }
                .padding(.vertical, 4)
                .listRowBackground(Theme.surface)
            }

            Section("Example") {
                Text(exampleString(for: preset))
                    .font(.callout.monospaced())
                    .foregroundStyle(Theme.keep)
                    .fixedSize(horizontal: false, vertical: true)
                    .listRowBackground(Theme.surface)
            }

            Section {
                Button {
                    model.selectedPresetID = presetID
                    dismiss()
                } label: {
                    Label(
                        model.selectedPresetID == presetID ? "This Preset Is Selected" : "Use This Preset",
                        systemImage: "checkmark.circle"
                    )
                }
                .listRowBackground(Theme.surface)
                if !preset.isBuiltIn {
                    Button(role: .destructive) {
                        model.deletePreset(preset)
                        dismiss()
                    } label: {
                        Label("Delete Preset", systemImage: "trash")
                    }
                    .listRowBackground(Theme.surface)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .tint(Theme.accent)
    }

    private var sampleMetadata: IPAMetadata {
        model.files.compactMap({ $0.metadata }).first ?? IPAMetadata.sample
    }

    private func sampleValue(for field: PresetField) -> String {
        field.value(for: sampleMetadata) ?? "—"
    }

    private func exampleString(for preset: Preset) -> String {
        Naming.fileName(for: sampleMetadata, preset: preset)
    }
}
