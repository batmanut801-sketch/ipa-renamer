import SwiftUI

struct DuplicateFinderView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showConfirm = false

    private let background = Color(red: 0.06, green: 0.07, blue: 0.10)
    private let card = Color(red: 0.12, green: 0.13, blue: 0.18)
    private let keepColor = Color(red: 0.25, green: 0.80, blue: 0.45)
    private let deleteColor = Color(red: 1.00, green: 0.36, blue: 0.34)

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
                        deleteButton
                            .padding(.top, 4)
                        Text("The kept copy in each group stays in its folder. Deleted copies are removed from the Files app. This cannot be undone.")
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
            .alert("Delete Duplicate Copies?", isPresented: $showConfirm) {
                Button(deleteButtonTitle, role: .destructive) {
                    model.deleteDuplicates()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes \(plan.deleteCount) duplicate \(plan.deleteCount == 1 ? "copy" : "copies") and frees \(plan.freedText). The kept copies stay. This cannot be undone.")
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
            Text("Keep \(plan.groups.count) \(plan.groups.count == 1 ? "copy" : "copies"). Delete \(plan.deleteCount) \(plan.deleteCount == 1 ? "copy" : "copies"). Free \(plan.freedText).")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Text("In each group, the copy with the highest version and build is kept.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func groupCard(_ group: DuplicateGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: group.reason == .sameContent ? "doc.on.doc.fill" : "square.stack.3d.up.fill")
                    .foregroundStyle(Color(red: 0.30, green: 0.60, blue: 1.00))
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
                copyRow(copy)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func copyRow(_ copy: DuplicateCopy) -> some View {
        let color = copy.keep ? keepColor : deleteColor
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: copy.keep ? "checkmark.circle.fill" : "trash.circle.fill")
                .foregroundStyle(color)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(copy.keep ? "KEEP" : "DELETE")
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
            }
            Spacer(minLength: 0)
        }
    }

    private var deleteButton: some View {
        Button {
            showConfirm = true
        } label: {
            HStack(spacing: 8) {
                if model.isDeletingDuplicates {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "trash")
                }
                Text(model.isDeletingDuplicates ? "Deleting Duplicates…" : deleteButtonTitle)
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(deleteColor.opacity(model.isDeletingDuplicates ? 0.45 : 0.85))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(model.isDeletingDuplicates || plan.deleteCount == 0)
    }

    private var deleteButtonTitle: String {
        let count = plan.deleteCount
        return "Delete \(count) Duplicate \(count == 1 ? "Copy" : "Copies")"
    }
}
