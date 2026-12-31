import SwiftUI

struct DuplicateFinderView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showConfirm = false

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
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, Theme.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 40)
            }
            .background(AppBackground())
            .navigationTitle("Find Duplicates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .disabled(model.isDeletingDuplicates)
                }
            }
            .tint(Theme.accent)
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
                .foregroundStyle(Theme.keep)
            Text("No Duplicates Found")
                .font(.headline)
                .foregroundStyle(Theme.text)
            Text("Your files have different content and different bundle ID + version.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 28)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(plan.deleteCount) duplicate \(plan.deleteCount == 1 ? "copy" : "copies") in \(plan.groups.count) \(plan.groups.count == 1 ? "group" : "groups")")
                .font(.headline)
                .foregroundStyle(Theme.text)
            Text(summaryLine)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("The copy with the highest version and build is kept first. Tap any copy to keep it instead.")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 16)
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
                    .foregroundStyle(Theme.move)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.reason.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    Text(group.reason.detail)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
                .overlay(Theme.divider)
            ForEach(group.copies) { copy in
                copyRow(copy, group: group)
            }
        }
        .card(padding: 14)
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
                        .foregroundStyle(Theme.text.opacity(copy.keep ? 0.95 : 0.75))
                        .lineLimit(2)
                        .truncationMode(.middle)
                    if let versionBuild = copy.versionBuildText {
                        Text(versionBuild)
                            .font(.caption2.monospaced())
                            .foregroundStyle(Theme.text.opacity(copy.keep ? 0.85 : 0.65))
                    }
                    Text(DuplicateFinder.formatBytes(copy.size))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    if !copy.keep {
                        Text("Tap to keep this copy instead")
                            .font(.caption2)
                            .foregroundStyle(Theme.move.opacity(0.95))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(copy.keep ? Theme.keep.opacity(0.12) : Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(copy.keep ? Theme.keep.opacity(0.4) : Theme.stroke, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isDeletingDuplicates)
        .accessibilityLabel("\(rowTitle(for: copy)), \(copy.name)")
        .accessibilityHint(copy.keep ? "This copy is kept." : "Tap to keep this copy instead.")
    }

    private func rowColor(for copy: DuplicateCopy) -> Color {
        if copy.keep { return Theme.keep }
        return model.moveDuplicatesToOldCopies ? Theme.move : Theme.delete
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
                        .foregroundStyle(Theme.text)
                    Text("Safer option. Nothing is deleted.")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .tint(Theme.keep)
            .disabled(model.isDeletingDuplicates)
            Text(model.moveDuplicatesToOldCopies
                 ? "Removed copies go to Files → On My iPhone → IPARenamer → Old Copies. Nothing is deleted."
                 : "Removed copies are deleted for good. This cannot be undone.")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 14)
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
            .background(actionColor.opacity(model.isDeletingDuplicates ? 0.5 : 0.92))
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isDeletingDuplicates || plan.deleteCount == 0)
    }

    private var actionColor: Color {
        model.moveDuplicatesToOldCopies ? Theme.move : Theme.delete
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
