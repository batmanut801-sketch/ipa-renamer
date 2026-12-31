import SwiftUI

struct DuplicateFinderView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showConfirm = false

    private let background = Color(red: 0.06, green: 0.07, blue: 0.10)
    private let card = Color(red: 0.12, green: 0.13, blue: 0.18)
    private let keepColor = Color(red: 0.25, green: 0.80, blue: 0.45)
    private let deleteColor = Color(red: 1.00, green: 0.36, blue: 0.34)
    private let moveColor = Color(red: 0.30, green: 0.60, blue: 1.00)

    private var plan: DuplicatePlan { model.duplicatePlan ?? .empty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if plan.groups.isEmpty {
                        emptyState
                    } else {
                        summaryCard
                        ForEach(plan.groups) { group in
                            groupCard(group)
                        }
                        optionCard
                        actionButton
                            .padding(.top, 4)
                        Text(actionFootnote)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(background.ignoresSafeArea())
            .navigationTitle("Find Duplicates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .disabled(model.isDeletingDuplicates)
                }
            }
            .alert(confirmTitle, isPresented: $showConfirm) {
                Button(confirmButtonTitle, role: model.moveDuplicatesToOldCopies ? nil : ButtonRole.destructive) {
                    model.removeDuplicates()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(confirmMessage)
            }
        }
    }

    // MARK: - Pieces

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .foregroundStyle(keepColor)
            Text("No Duplicates Found")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Your files have different content and different bundle ID + version.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(plan.deleteCount) duplicate \(plan.deleteCount == 1 ? "copy" : "copies") in \(plan.groups.count) \(plan.groups.count == 1 ? "group" : "groups")")
                .font(.headline)
                .foregroundStyle(.white)
            Text(summaryLine)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Text("The copy with the highest version and build is kept first. Tap any copy to keep it instead.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var summaryLine: String {
        let groups = plan.groups.count
        let kept = groups == 1 ? "Keep 1 copy." : "Keep \(groups) copies."
        let count = plan.deleteCount
        let copies = count == 1 ? "copy" : "copies"
        if model.moveDuplicatesToOldCopies {
            return "\(kept) Move \(count) \(copies) to Old Copies."
        }
        return "\(kept) Delete \(count) \(copies). Free \(plan.freedText)."
    }

    private func groupCard(_ group: DuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: group.reason == .sameContent ? "doc.on.doc.fill" : "square.stack.3d.up.fill")
                    .foregroundStyle(moveColor)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.reason.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(group.reason.detail)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
                .overlay(Color.white.opacity(0.12))
            ForEach(group.copies) { copy in
                copyRow(copy, group: group)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func copyRow(_ copy: DuplicateCopy, group: DuplicateGroup) -> some View {
        let color = rowColor(for: copy)
        return Button {
            model.chooseKeepCopy(copy.id, inGroup: group.id)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: rowIcon(for: copy))
                    .foregroundStyle(color)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rowTitle(for: copy))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(color)
                    Text(copy.name)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(copy.keep ? 0.95 : 0.75))
                        .lineLimit(2)
                        .truncationMode(.middle)
                    if let versionBuild = copy.versionBuildText {
                        Text(versionBuild)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(copy.keep ? 0.85 : 0.65))
                    }
                    Text(DuplicateFinder.formatBytes(copy.size))
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                    if !copy.keep {
                        Text("Tap to keep this copy instead")
                            .font(.caption2)
                            .foregroundStyle(moveColor.opacity(0.9))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(copy.keep ? keepColor.opacity(0.12) : Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isDeletingDuplicates)
        .accessibilityLabel("\(rowTitle(for: copy)), \(copy.name)")
        .accessibilityHint(copy.keep ? "This copy is kept." : "Tap to keep this copy instead.")
    }

    private func rowColor(for copy: DuplicateCopy) -> Color {
        if copy.keep { return keepColor }
        return model.moveDuplicatesToOldCopies ? moveColor : deleteColor
    }

    private func rowIcon(for copy: DuplicateCopy) -> String {
        if copy.keep { return "checkmark.circle.fill" }
        return model.moveDuplicatesToOldCopies ? "folder.circle.fill" : "trash.circle.fill"
    }

    private func rowTitle(for copy: DuplicateCopy) -> String {
        if copy.keep { return "KEEP" }
        return model.moveDuplicatesToOldCopies ? "MOVE TO OLD COPIES" : "DELETE"
    }

    private var optionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $model.moveDuplicatesToOldCopies) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Move to Old Copies folder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("Safer option. Nothing is deleted.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .tint(keepColor)
            .disabled(model.isDeletingDuplicates)
            Text(model.moveDuplicatesToOldCopies
                 ? "Removed copies go to Files → On My iPhone → IPARenamer → Old Copies. Nothing is deleted."
                 : "Removed copies are deleted for good. This cannot be undone.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var actionButton: some View {
        Button {
            showConfirm = true
        } label: {
            HStack(spacing: 8) {
                if model.isDeletingDuplicates {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: model.moveDuplicatesToOldCopies ? "folder" : "trash")
                }
                Text(model.isDeletingDuplicates ? progressTitle : actionButtonTitle)
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(actionColor.opacity(model.isDeletingDuplicates ? 0.45 : 0.85))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(model.isDeletingDuplicates || plan.deleteCount == 0)
    }

    private var actionColor: Color {
        model.moveDuplicatesToOldCopies ? moveColor : deleteColor
    }

    private var progressTitle: String {
        model.moveDuplicatesToOldCopies ? "Moving Copies…" : "Deleting Copies…"
    }

    private var actionButtonTitle: String {
        let count = plan.deleteCount
        let copies = count == 1 ? "Copy" : "Copies"
        if model.moveDuplicatesToOldCopies {
            return "Move \(count) \(copies) to Old Copies"
        }
        return "Delete \(count) Duplicate \(copies)"
    }

    private var actionFootnote: String {
        if model.moveDuplicatesToOldCopies {
            return "The kept copy in each group stays in its folder. Copies marked MOVE go to Files → On My iPhone → IPARenamer → Old Copies. Nothing is deleted."
        }
        return "The kept copy in each group stays in its folder. Copies marked DELETE are removed from the Files app. This cannot be undone."
    }

    private var confirmTitle: String {
        model.moveDuplicatesToOldCopies ? "Move Copies to Old Copies?" : "Delete Duplicate Copies?"
    }

    private var confirmButtonTitle: String {
        model.moveDuplicatesToOldCopies ? "Move to Old Copies" : "Delete"
    }

    private var confirmMessage: String {
        let count = plan.deleteCount
        let copies = count == 1 ? "copy" : "copies"
        if model.moveDuplicatesToOldCopies {
            return "This moves \(count) duplicate \(copies) to the Old Copies folder (Files → On My iPhone → IPARenamer → Old Copies). The kept copies stay. Nothing is deleted."
        }
        return "This deletes \(count) duplicate \(copies) and frees \(plan.freedText). The kept copies stay. This cannot be undone."
    }
}
