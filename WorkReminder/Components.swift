import SwiftUI
import UIKit
import QuickLook

// MARK: - 任务行

struct TaskRowView: View {
    @EnvironmentObject private var store: AppStore
    let task: TaskItem
    var showChevron: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    store.completeTask(id: task.id)
                }
            } label: {
                Image(systemName: task.status == .completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(task.status == .completed ? Theme.success : Theme.accent.opacity(0.85))
                    .padding(.top, 2)
            }
            .buttonStyle(.plain)

            NavigationLink {
                TaskDetailView(taskID: task.id)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .strikethrough(task.status == .completed, color: Theme.secondaryText)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 5) {
                        if task.isOverdue {
                            StatusChip(text: "逾期", color: Theme.danger, icon: "exclamationmark.triangle.fill")
                        }
                        if task.status != .pending && task.status != .completed {
                            StatusChip(text: task.status.label, color: task.status.color)
                        }
                        if task.priority != .normal {
                            StatusChip(text: task.priority.label, color: task.priority.color, icon: task.priority.icon)
                        }
                        if let company = store.company(task.companyID) {
                            MetaChip(text: company.name, icon: "building.2")
                        }
                        if let contact = store.contact(task.contactID) {
                            MetaChip(text: contact.name, icon: "person")
                        }
                        if let due = task.dueDate {
                            MetaChip(text: due.shortDate, icon: "calendar")
                        }
                        if !task.remindEnabled {
                            MetaChip(text: "提醒关", icon: "bell.slash")
                        }
                        if !task.attachmentIDs.isEmpty {
                            MetaChip(text: "\(task.attachmentIDs.count)", icon: "paperclip")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.top, 4)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(task.isOverdue ? Theme.danger.opacity(0.35) : Theme.separator.opacity(0.3), lineWidth: 0.6)
        )
    }
}

struct MetaChip: View {
    var text: String
    var icon: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 9, weight: .medium))
            Text(text).font(.system(size: 10.5, weight: .regular))
        }
        .foregroundStyle(Theme.secondaryText)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Theme.separator.opacity(0.14), in: Capsule())
    }
}

// MARK: - 分享 / 预览

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - 附件行

struct AttachmentRow: View {
    @EnvironmentObject private var store: AppStore
    let attachment: Attachment
    var onPreview: (URL) -> Void
    var onDelete: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(icon: attachment.kind.symbol, color: Theme.accent, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(attachment.fileName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text("\(attachment.kind.label) · \(formattedSize)")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Button {
                onPreview(store.attachmentURL(attachment))
            } label: {
                Image(systemName: "eye")
                    .font(.footnote)
                    .foregroundStyle(Theme.accent)
                    .padding(8)
            }
            .buttonStyle(.plain)

            if let onDelete {
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Image(systemName: "trash")
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                        .padding(8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private var formattedSize: String {
        let kb = Double(attachment.byteSize) / 1024
        if kb < 1024 { return String(format: "%.0f KB", max(kb, 1)) }
        return String(format: "%.1f MB", kb / 1024)
    }
}
