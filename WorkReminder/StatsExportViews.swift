import SwiftUI
import UIKit

// MARK: - 工作统计

struct StatsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showSummary = false

    var body: some View {
        let stats = store.stats()
        ScrollView {
            VStack(spacing: 14) {
                summaryHeader(stats)
                metricGrid(stats)
                weekChart
                followUpCard
                deviceCard
                projectCard
                Button {
                    showSummary = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                        Text("生成本周工作总结")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                .buttonStyle(.plain)

                Text("统计基于本地任务、客户、设备与项目记录，不依赖云端。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("工作统计")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSummary) {
            SummarySheet()
        }
    }

    private func summaryHeader(_ stats: WorkStats) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(DateFmt.monthTitle.string(from: Date()))
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
            Text("本周完成 \(stats.weekCompleted) 项，新增 \(stats.monthCreated) 项")
                .font(.system(size: 19, weight: .bold, design: .rounded))
            Text("未完成 \(stats.open) 项 · 逾期 \(stats.overdue) 项 · 延期 \(stats.postponed) 项")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func metricGrid(_ stats: WorkStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            StatTile(title: "今日新增", value: "\(stats.todayCreated)", icon: "plus.circle", color: Theme.accent)
            StatTile(title: "今日完成", value: "\(stats.todayCompleted)", icon: "checkmark.circle", color: Theme.success)
            StatTile(title: "本月完成", value: "\(stats.monthCompleted)", icon: "checkmark.seal", color: Theme.success)
            StatTile(title: "累计逾期", value: "\(stats.overdue)", icon: "exclamationmark.triangle", color: Theme.danger)
            StatTile(title: "客户", value: "\(stats.companies)", icon: "person.2", color: Theme.purple)
            StatTile(title: "设备", value: "\(stats.devices)", icon: "bolt", color: Theme.warning)
        }
    }

    private var weekChart: some View {
        let history = store.completionHistory(days: 7)
        let maxValue = max(1, history.map { $0.1 }.max() ?? 1)
        return CardContainer(title: "近 7 天完成", icon: "chart.bar") {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(history.enumerated()), id: \.offset) { _, item in
                    VStack(spacing: 4) {
                        Text("\(item.1)")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(item.1 > 0 ? Theme.primaryText : Theme.tertiaryText)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(item.1 > 0 ? Theme.accent.opacity(0.75) : Theme.separator.opacity(0.3))
                            .frame(height: max(5, CGFloat(item.1) / CGFloat(maxValue) * 76))
                        Text(shortWeekday(item.0))
                            .font(.system(size: 8))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 106)
        }
    }

    private func shortWeekday(_ date: Date) -> String {
        let idx = Calendar.current.component(.weekday, from: date)
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        return names[(idx - 1 + 7) % 7]
    }

    private var followUpCard: some View {
        let companies = store.followUpCompanies()
        return CardContainer(title: "需要跟进的客户（\(companies.count)）", icon: "person.crop.circle.badge.exclamationmark") {
            VStack(alignment: .leading, spacing: 8) {
                if companies.isEmpty {
                    Text("暂无需要跟进的客户").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(companies.prefix(6)) { company in
                    NavigationLink {
                        CompanyDetailView(companyID: company.id)
                    } label: {
                        HStack {
                            Text(company.name).font(.caption).foregroundStyle(Theme.primaryText)
                            Spacer()
                            let open = store.tasks(of: company.id, includeClosed: false).count
                            Text("未完成 \(open)").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                            Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(Theme.tertiaryText)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var deviceCard: some View {
        let devices = store.data.devices
        let fault = devices.filter { $0.status == .fault || $0.status == .warning }.count
        let repairing = devices.filter { $0.status == .repairing }.count
        return CardContainer(title: "设备运行情况", icon: "bolt") {
            VStack(spacing: 6) {
                LabelValueRow(label: "设备总数", value: "\(devices.count) 台")
                LabelValueRow(label: "故障 / 告警", value: "\(fault) 台")
                LabelValueRow(label: "维修中", value: "\(repairing) 台")
                LabelValueRow(label: "维修记录", value: "\(store.data.maintenanceRecords.count) 条")
            }
        }
    }

    private var projectCard: some View {
        let projects = store.data.projects.filter { $0.status == .active }
        return CardContainer(title: "进行中项目（\(projects.count)）", icon: "folder") {
            VStack(alignment: .leading, spacing: 10) {
                if projects.isEmpty {
                    Text("暂无进行中的项目").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(projects.prefix(5)) { project in
                    let tasks = store.tasks(of: project.id)
                    let done = tasks.filter { $0.status == .completed }.count
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(project.name).font(.caption.weight(.medium)).foregroundStyle(Theme.primaryText)
                            Spacer()
                            Text("\(done)/\(tasks.count)").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                        }
                        ProgressBar(progress: tasks.isEmpty ? 0 : Double(done) / Double(tasks.count))
                    }
                }
            }
        }
    }
}

// MARK: - 工作总结

struct SummarySheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("AI 生成的总结草稿，可自由编辑后导出；不会自动对外发送。")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                    TextEditor(text: $text)
                        .font(.system(size: 13))
                        .frame(minHeight: 460)
                        .padding(8)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("工作总结")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = text
                        copied = true
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    }
                    Button {
                        exportPDF()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                ActivityView(items: shareItems)
            }
            .onAppear {
                if text.isEmpty {
                    text = ExportService.summaryText(store: store)
                }
            }
        }
    }

    private func exportPDF() {
        let lines = text.components(separatedBy: "\n").filter { !$0.trimmed.isEmpty }
        if let url = ExportService.makePDF(title: "工作总结",
                                          subtitle: "\(Date().dayStart.addingDays(-6).fullDate) — \(Date().fullDate)",
                                          sections: [PDFSection(title: "", lines: lines)],
                                          fileName: "工作总结_\(DateFmt.fileStamp.string(from: Date())).pdf") {
            shareItems = [url]
            showShare = true
        }
    }
}

// MARK: - 数据导出

enum ExportKind: String, CaseIterable, Identifiable {
    case tasks = "任务清单"
    case companies = "客户清单"
    case devices = "设备清单"
    case records = "维修记录"
    case projects = "项目进度"

    var id: String { rawValue }
}

enum ExportRange: String, CaseIterable, Identifiable {
    case all = "全部"
    case week = "本周"
    case month = "本月"

    var id: String { rawValue }

    var start: Date? {
        let today = Date().dayStart
        switch self {
        case .all: return nil
        case .week: return today.addingDays(-6)
        case .month: return Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: Date()))
        }
    }
}

struct ExportView: View {
    @EnvironmentObject private var store: AppStore

    @State private var kind: ExportKind = .tasks
    @State private var range: ExportRange = .month
    @State private var statusFilter = "全部"
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var message: String?

    private let statuses = ["全部", "未完成", "已完成", "逾期"]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                CardContainer(title: "导出内容", icon: "doc.badge.arrow.up") {
                    VStack(spacing: 10) {
                        Picker("类型", selection: $kind) {
                            ForEach(ExportKind.allCases) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.menu)

                        Picker("时间范围", selection: $range) {
                            ForEach(ExportRange.allCases) { item in
                                Text(item.rawValue).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)

                        if kind == .tasks {
                            Picker("任务状态", selection: $statusFilter) {
                                ForEach(statuses, id: \.self) { item in
                                    Text(item).tag(item)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                }

                CardContainer(title: "预览", icon: "eye") {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("将导出 \(previewCount) 条记录")
                            .font(.footnote.weight(.semibold))
                        Text("CSV 可直接用 Excel / Numbers 打开；PDF 适合发送给客户或归档。")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }

                HStack(spacing: 10) {
                    exportButton(title: "导出 CSV", icon: "tablecells", color: Theme.accent) {
                        exportCSV()
                    }
                    exportButton(title: "导出 PDF", icon: "doc.richtext", color: Theme.purple) {
                        exportPDF()
                    }
                }

                if let message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }

                Text("导出文件保存在「文件」App 的临时目录，可通过分享面板保存到 iCloud 或发送给同事。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("数据导出")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShare) {
            ActivityView(items: shareItems)
        }
    }

    private func exportButton(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 数据筛选

    private var filteredTasks: [TaskItem] {
        var list = store.data.tasks
        if let start = range.start {
            list = list.filter { $0.createdAt >= start || ($0.completedAt ?? .distantPast) >= start }
        }
        switch statusFilter {
        case "未完成": list = list.filter { $0.isOpen }
        case "已完成": list = list.filter { $0.status == .completed }
        case "逾期": list = list.filter { $0.isOverdue }
        default: break
        }
        return list.sorted { $0.createdAt > $1.createdAt }
    }

    private var filteredRecords: [MaintenanceRecord] {
        var list = store.data.maintenanceRecords
        if let start = range.start { list = list.filter { $0.date >= start } }
        return list.sorted { $0.date > $1.date }
    }

    private var filteredProjects: [Project] {
        store.data.projects
    }

    private var previewCount: Int {
        switch kind {
        case .tasks: return filteredTasks.count
        case .companies: return store.data.companies.count
        case .devices: return store.data.devices.count
        case .records: return filteredRecords.count
        case .projects: return filteredProjects.count
        }
    }

    // MARK: 导出

    private func exportCSV() {
        let stamp = DateFmt.fileStamp.string(from: Date())
        let content: String
        let fileName: String
        switch kind {
        case .tasks:
            content = ExportService.tasksCSV(filteredTasks, store: store)
            fileName = "任务清单_\(stamp).csv"
        case .companies:
            content = ExportService.companiesCSV(store.data.companies, store: store)
            fileName = "客户清单_\(stamp).csv"
        case .devices:
            content = ExportService.devicesCSV(store.data.devices, store: store)
            fileName = "设备清单_\(stamp).csv"
        case .records:
            content = ExportService.recordsCSV(filteredRecords, store: store)
            fileName = "维修记录_\(stamp).csv"
        case .projects:
            content = ExportService.projectsCSV(filteredProjects, store: store)
            fileName = "项目进度_\(stamp).csv"
        }
        guard previewCount > 0 else {
            message = "当前筛选条件下没有可导出的记录。"
            return
        }
        if let url = ExportService.write(text: content, fileName: fileName) {
            shareItems = [url]
            showShare = true
            message = nil
        } else {
            message = "导出失败，请稍后重试。"
        }
    }

    private func exportPDF() {
        guard previewCount > 0 else {
            message = "当前筛选条件下没有可导出的记录。"
            return
        }
        let stamp = DateFmt.fileStamp.string(from: Date())
        let title: String
        let lines: [String]

        switch kind {
        case .tasks:
            title = "任务清单"
            lines = filteredTasks.prefix(45).map { task in
                var line = "· [\(task.status.label)] \(task.title)"
                if let company = store.company(task.companyID) { line += "｜\(company.name)" }
                if let due = task.dueDate { line += "｜截止 \(due.shortDate)" }
                return line
            }
        case .companies:
            title = "客户清单"
            lines = store.data.companies.prefix(45).map { company in
                let contacts = store.contacts(of: company.id)
                return "· \(company.name)｜联系人 \(contacts.count) 位｜未完成 \(store.tasks(of: company.id, includeClosed: false).count) 项"
            }
        case .devices:
            title = "设备清单"
            lines = store.data.devices.prefix(45).map { device in
                "· \(device.brand) \(device.model)｜SN \(device.serialNumber)｜\(device.status.label)｜\(store.company(device.companyID)?.name ?? "未关联客户")"
            }
        case .records:
            title = "维修记录"
            lines = filteredRecords.prefix(45).map { record in
                let device = store.device(record.deviceID)
                return "· \(record.date.fullDate)｜\(record.type)｜\(device?.model ?? "")｜\(record.result)"
            }
        case .projects:
            title = "项目进度"
            lines = filteredProjects.prefix(45).map { project in
                let tasks = store.tasks(of: project.id)
                let done = tasks.filter { $0.status == .completed }.count
                return "· \(project.name)｜\(project.stage.label)｜完成 \(done)/\(tasks.count)"
            }
        }

        let subtitle = "\(range.rawValue) · 生成于 \(Date().dateTimeText) · 共 \(previewCount) 条"
        if let url = ExportService.makePDF(title: title, subtitle: subtitle,
                                          sections: [PDFSection(title: kind.rawValue, lines: lines)],
                                          fileName: "\(kind.rawValue)_\(stamp).pdf") {
            shareItems = [url]
            showShare = true
            message = nil
        } else {
            message = "PDF 生成失败，请稍后重试。"
        }
    }
}

