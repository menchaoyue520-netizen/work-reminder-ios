import SwiftUI

// MARK: - 档案首页

struct ArchiveView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    overviewCard
                    section("任务与记录", rows: [
                        ArchiveRow(title: "已完成任务", subtitle: "\(completedCount) 条完成记录，可检索导出",
                                   icon: "checkmark.seal.fill", color: Theme.success, destination: AnyView(CompletedTasksView())),
                        ArchiveRow(title: "附件资料库", subtitle: "\(store.data.attachments.count) 个文件与现场照片",
                                   icon: "paperclip", color: Theme.accent, destination: AnyView(AttachmentLibraryView()))
                    ])
                    section("业务档案", rows: [
                        ArchiveRow(title: "项目档案", subtitle: "\(store.data.projects.count) 个项目 · \(store.data.projects.filter { $0.status == .active }.count) 个进行中",
                                   icon: "folder.fill", color: Theme.purple, destination: AnyView(ProjectListView())),
                        ArchiveRow(title: "UPS 设备档案", subtitle: "\(store.data.devices.count) 台设备 · \(store.data.maintenanceRecords.count) 条维修记录",
                                   icon: "bolt.fill", color: Theme.warning, destination: AnyView(DeviceListView()))
                    ])
                    section("统计与输出", rows: [
                        ArchiveRow(title: "工作统计", subtitle: "今日、本周、本月完成与逾期情况",
                                   icon: "chart.bar.fill", color: Theme.accent, destination: AnyView(StatsView())),
                        ArchiveRow(title: "数据导出", subtitle: "任务 / 客户 / 设备 / 维修记录导出 Excel、PDF",
                                   icon: "square.and.arrow.up", color: Theme.success, destination: AnyView(ExportView())),
                        ArchiveRow(title: "备份与恢复", subtitle: "本地加密备份，换机或重装后可恢复",
                                   icon: "externaldrive.fill", color: Theme.purple, destination: AnyView(BackupView()))
                    ])
                    section("设置", rows: [
                        ArchiveRow(title: "提醒与安全设置", subtitle: "提醒时段、Face ID、通知权限",
                                   icon: "gearshape.fill", color: Theme.secondaryText, destination: AnyView(SettingsView()))
                    ])
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle("档案")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var completedCount: Int {
        store.data.tasks.filter { $0.status == .completed }.count
    }

    private var overviewCard: some View {
        let stats = store.stats()
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("本地工作数据")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.85))
                Text("\(stats.total) 条任务 · \(stats.totalCompleted) 条完成")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("全部保存在本机，不依赖云端账号")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.8))
            }
            Spacer()
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 30))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(16)
        .background(
            LinearGradient(colors: [Theme.accent, Theme.purple.opacity(0.9)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    private func section(_ title: String, rows: [ArchiveRow]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .padding(.leading, 2)
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    NavigationLink {
                        row.destination
                    } label: {
                        HStack(spacing: 12) {
                            IconBadge(icon: row.icon, color: row.color, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.primaryText)
                                Text(row.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.secondaryText)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .padding(.vertical, 11)
                        .padding(.horizontal, 12)
                    }
                    .buttonStyle(.plain)
                    if row.id != rows.last?.id {
                        Divider().padding(.leading, 62)
                    }
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

struct ArchiveRow: Identifiable {
    let id = UUID()
    var title: String
    var subtitle: String
    var icon: String
    var color: Color
    var destination: AnyView
}

// MARK: - 已完成任务

struct CompletedTasksView: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    @State private var shareItems: [Any] = []
    @State private var showShare = false

    var body: some View {
        let done = filteredTasks
        ScrollView {
            VStack(spacing: 12) {
                headerCard
                if done.isEmpty {
                    EmptyStateView(icon: "checkmark.seal", title: "暂无完成记录",
                                   message: "任务确认完成后自动进入这里，保留创建时间、截止日期和附件")
                        .padding(.top, 24)
                } else {
                    ForEach(groupedKeys(for: done), id: \.self) { key in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(key)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.secondaryText)
                            ForEach(done.filter { monthKey($0) == key }) { task in
                                TaskRowView(task: task)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("已完成任务")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "搜索已完成任务、客户、设备")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    export()
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .sheet(isPresented: $showShare) {
            ActivityView(items: shareItems)
        }
    }

    private var filteredTasks: [TaskItem] {
        let base = store.data.tasks.filter { $0.status == .completed }
        if query.trimmed.isEmpty {
            return base.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        }
        return store.searchTasks(query).filter { $0.status == .completed }
    }

    private var headerCard: some View {
        let done = filteredTasks
        let onTime = done.filter { task in
            guard let d = task.completedAt, let due = task.dueDate else { return false }
            return d <= due
        }.count
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(done.count) 条完成记录").font(.system(size: 17, weight: .bold, design: .rounded))
                Text("按时完成 \(onTime) 条 · 逾期完成 \(done.count - onTime) 条")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 28))
                .foregroundStyle(Theme.success)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func groupedKeys(for tasks: [TaskItem]) -> [String] {
        var keys: [String] = []
        for task in tasks {
            let key = monthKey(task)
            if !keys.contains(key) { keys.append(key) }
        }
        return keys
    }

    private func monthKey(_ task: TaskItem) -> String {
        let date = task.completedAt ?? task.createdAt
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return "\(comps.year ?? 0)年\(comps.month ?? 0)月"
    }

    private func export() {
        let csv = ExportService.tasksCSV(filteredTasks, store: store)
        if let url = ExportService.write(text: csv, fileName: "已完成任务_\(DateFmt.fileStamp.string(from: Date())).csv") {
            shareItems = [url]
            showShare = true
        }
    }
}

// MARK: - 附件库

struct AttachmentLibraryView: View {
    @EnvironmentObject private var store: AppStore
    @State private var previewItem: PreviewItem?
    @State private var pendingDelete: Attachment?
    @State private var showDeleteConfirm = false
    @State private var kindFilter: AttachmentKind?

    var body: some View {
        let items = store.data.attachments.filter { kindFilter == nil || $0.kind == kindFilter }
        ScrollView {
            VStack(spacing: 12) {
                filterRow
                if items.isEmpty {
                    EmptyStateView(icon: "paperclip", title: "暂无附件",
                                   message: "在任务、客户或设备记录中添加照片、PDF、Word、Excel 文件")
                        .padding(.top, 24)
                } else {
                    ForEach(items.sorted(by: { $0.createdAt > $1.createdAt })) { attachment in
                        AttachmentRow(attachment: attachment) { url in
                            previewItem = PreviewItem(url: url)
                        } onDelete: {
                            pendingDelete = attachment
                            showDeleteConfirm = true
                        }
                        .padding(.horizontal, 12)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("附件资料库")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewItem) { item in
            QuickLookPreview(url: item.url).ignoresSafeArea()
        }
        .alert("删除该附件？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                if let pendingDelete {
                    store.deleteAttachment(id: pendingDelete.id)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后文件将从本地移除，关联任务或设备记录中的引用同时失效。")
        }
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("全部", active: kindFilter == nil, color: Theme.accent) { kindFilter = nil }
                ForEach(AttachmentKind.allCases, id: \.self) { kind in
                    chip(kind.label, active: kindFilter == kind, color: Theme.accent) {
                        kindFilter = kindFilter == kind ? nil : kind
                    }
                }
            }
        }
    }

    private func chip(_ title: String, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(active ? .white : Theme.secondaryText)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? color : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
