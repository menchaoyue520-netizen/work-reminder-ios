import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.openURL) private var openURL

    @State private var query = ""
    @State private var showSettings = false
    @State private var showQuickAdd = false
    @State private var showPermissionAlert = false

    @State private var assistantQuestion = ""
    @State private var assistantAnswer: String?
    @State private var assistantBusy = false

    var body: some View {
        NavigationStack {
            Group {
                if query.trimmed.isEmpty {
                    mainContent
                } else {
                    SearchResultsView(query: query)
                }
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showQuickAdd = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "搜索任务、客户、设备型号或序列号")
            .sheet(isPresented: $showSettings) {
                NavigationStack { SettingsView() }
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddView()
            }
            .alert("需要开启通知权限", isPresented: $showPermissionAlert) {
                Button("去设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                Button("暂不", role: .cancel) {}
            } message: {
                Text("未获得通知权限时，09:00 / 15:00 / 20:00 的持续提醒无法送达。请在系统设置中允许「智能工作提醒」发送通知。")
            }
        }
    }

    // MARK: 主体

    private var mainContent: some View {
        ScrollView {
            VStack(spacing: 14) {
                header

                if store.notificationStatus != .authorized {
                    notificationBanner
                }

                statGrid
                assistantCard
                weChatDigestCard

                if !store.overdueTasks.isEmpty {
                    section(title: "逾期未完成", icon: "exclamationmark.triangle.fill", tint: Theme.danger,
                            tasks: store.overdueTasks)
                }

                section(title: "今天要处理", icon: "sun.max.fill", tint: Theme.warning, tasks: todayTasks)

                if !upcomingTasks.isEmpty {
                    section(title: "接下来 7 天", icon: "calendar.badge.clock", tint: Theme.accent, tasks: upcomingTasks)
                }

                recentCompleted
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 30)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(greeting)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                Text("\(Date().shortDate) \(Date().weekdayText)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text(summaryLine)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            ZStack {
                Circle().fill(Theme.accentSoft).frame(width: 46, height: 46)
                Text(DateFmt.make("d").string(from: Date()))
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.top, 4)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 6 { return "凌晨了，注意休息" }
        if hour < 11 { return "早上好，今天从关键事项开始" }
        if hour < 14 { return "中午好，记得跟进客户" }
        if hour < 18 { return "下午好，先处理逾期任务" }
        return "晚上好，收尾今天的工作"
    }

    private var summaryLine: String {
        let open = store.openTasks.count
        let overdue = store.overdueTasks.count
        if open == 0 { return "当前没有未完成任务，保持住" }
        if overdue > 0 { return "未完成 \(open) 项，其中 \(overdue) 项已逾期" }
        return "未完成 \(open) 项，提醒按时送达"
    }

    private var notificationBanner: some View {
        CardContainer {
            HStack(spacing: 12) {
                IconBadge(icon: "bell.badge.fill", color: Theme.warning, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.notificationStatus == .denied ? "通知权限已关闭" : "尚未开启任务提醒")
                        .font(.footnote.weight(.semibold))
                    Text("未完成任务将在 09:00 / 15:00 / 20:00 持续提醒")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Button {
                    requestNotifications()
                } label: {
                    Text(store.notificationStatus == .denied ? "去设置" : "开启")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var statGrid: some View {
        let stats = store.stats()
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            StatTile(title: "今日待办", value: "\(stats.todayOpen)", icon: "list.bullet", color: Theme.accent)
            StatTile(title: "逾期未完成", value: "\(stats.overdue)", icon: "exclamationmark.triangle", color: stats.overdue > 0 ? Theme.danger : Theme.success)
            StatTile(title: "本周已完成", value: "\(stats.weekCompleted)", icon: "checkmark.seal", color: Theme.success)
            StatTile(title: "进行中项目", value: "\(stats.openProjects)", icon: "folder", color: Theme.purple)
        }
    }

    private var assistantCard: some View {
        CardContainer(title: "智能助手", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    TextField("问点什么，比如今天还有哪些事没做", text: $assistantQuestion)
                        .font(.footnote)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.separator.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .submitLabel(.send)
                        .onSubmit(runAssistant)

                    Button(action: runAssistant) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }

                if let answer = assistantAnswer {
                    Text(answer)
                        .font(.caption)
                        .foregroundStyle(Theme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Theme.accentSoft.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(["今天还有哪些事没做？", "哪些客户需要跟进？", "本周有哪些逾期任务？", "设备故障情况"], id: \.self) { sample in
                                Button {
                                    assistantQuestion = sample
                                    runAssistant()
                                } label: {
                                    Text(sample)
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.accent)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(Theme.accentSoft, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private func section(title: String, icon: String, tint: Color, tasks: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text("\(tasks.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(tint.opacity(0.12), in: Capsule())
                Spacer()
            }
            ForEach(tasks.prefix(6)) { task in
                TaskRowView(task: task)
            }
            if tasks.count > 6 {
                Text("还有 \(tasks.count - 6) 项，进入日历查看全部")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.leading, 2)
            }
        }
    }

    private var weChatDigestCard: some View {
        NavigationLink {
            WeChatDigestListView()
        } label: {
            CardContainer {
                HStack(spacing: 12) {
                    IconBadge(icon: "sparkles", color: Theme.purple, size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AI 微信纪要")
                            .font(.subheadline.weight(.semibold))
                        Text(store.weChatDigests.isEmpty
                             ? "导入微信截图，自动筛选近一个月消息并生成摘要"
                             : "已保存 \(store.weChatDigests.count) 份纪要，最近：\(store.weChatDigests.first?.title ?? "")")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(2)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var recentCompleted: some View {        let done = store.data.tasks
            .filter { $0.status == .completed }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最近完成")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                NavigationLink("完成档案") {
                    CompletedTasksView()
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.accent)
            }
            if done.isEmpty {
                EmptyStateView(icon: "checkmark.seal", title: "还没有完成记录", message: "确认完成的任务会保留在这里，可随时检索和导出")
            } else {
                ForEach(done.prefix(3)) { task in
                    TaskRowView(task: task)
                }
            }
        }
    }

    private var todayTasks: [TaskItem] {
        store.tasks(on: Date()).filter { $0.isOpen }.sorted {
            prioritySort($0, $1)
        }
    }

    private var upcomingTasks: [TaskItem] {
        let todayEnd = Date().dayEnd
        let horizon = Date().dayStart.addingDays(8)
        return store.openTasks.filter { task in
            guard let due = task.dueDate else { return false }
            return due >= todayEnd && due < horizon
        }
        .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private func prioritySort(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        if lhs.isOverdue != rhs.isOverdue { return lhs.isOverdue }
        if lhs.priority.weight != rhs.priority.weight { return lhs.priority.weight > rhs.priority.weight }
        return (lhs.remindStart ?? .distantFuture) < (rhs.remindStart ?? .distantFuture)
    }

    private func requestNotifications() {
        if store.notificationStatus == .denied {
            showPermissionAlert = true
            return
        }
        Task { @MainActor in
            let granted = await NotificationManager.requestAuthorization()
            await store.refreshNotificationStatus()
            if granted {
                NotificationManager.shared.rebuild(tasks: store.data.tasks,
                                                   settings: store.data.settings,
                                                   companies: store.data.companies)
            } else {
                showPermissionAlert = true
            }
        }
    }

    private func runAssistant() {
        let q = assistantQuestion.trimmed
        guard !q.isEmpty else { return }
        assistantBusy = true
        let answerText = LocalAssistant.answer(q, store: store)
        assistantAnswer = answerText
        assistantBusy = false
    }
}

struct StatTile: View {
    var title: String
    var value: String
    var icon: String
    var color: Color

    var body: some View {
        HStack(spacing: 10) {
            IconBadge(icon: icon, color: color, size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.separator.opacity(0.3), lineWidth: 0.5)
        )
    }
}

// MARK: - 搜索结果

struct SearchResultsView: View {
    @EnvironmentObject private var store: AppStore
    let query: String

    var body: some View {
        let tasks = store.searchTasks(query)
        let companies = store.searchCompanies(query)
        let devices = store.searchDevices(query)
        let projects = store.data.projects.filter {
            $0.name.lowercased().contains(query.lowercased()) || $0.owner.lowercased().contains(query.lowercased())
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if tasks.isEmpty && companies.isEmpty && devices.isEmpty && projects.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "没有找到相关记录",
                                   message: "可以试试客户名、设备型号、序列号或任务关键词")
                        .padding(.top, 40)
                }

                if !tasks.isEmpty {
                    resultSection(title: "任务 \(tasks.count)") {
                        ForEach(tasks) { task in
                            TaskRowView(task: task)
                        }
                    }
                }

                if !companies.isEmpty {
                    resultSection(title: "客户 \(companies.count)") {
                        ForEach(companies) { company in
                            NavigationLink {
                                CompanyDetailView(companyID: company.id)
                            } label: {
                                HStack(spacing: 10) {
                                    IconBadge(icon: "building.2", color: Theme.accent, size: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(company.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.primaryText)
                                        Text([company.industry, company.region].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.secondaryText)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                                }
                                .padding(11)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !devices.isEmpty {
                    resultSection(title: "设备 \(devices.count)") {
                        ForEach(devices) { device in
                            NavigationLink {
                                DeviceDetailView(deviceID: device.id)
                            } label: {
                                HStack(spacing: 10) {
                                    IconBadge(icon: "bolt.fill", color: Theme.warning, size: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(device.brand) \(device.model)").font(.footnote.weight(.semibold)).foregroundStyle(Theme.primaryText)
                                        Text("SN \(device.serialNumber) · \(store.company(device.companyID)?.name ?? "未关联客户")")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.secondaryText)
                                    }
                                    Spacer()
                                    StatusChip(text: device.status.label, color: device.status.color)
                                }
                                .padding(11)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !projects.isEmpty {
                    resultSection(title: "项目 \(projects.count)") {
                        ForEach(projects) { project in
                            NavigationLink {
                                ProjectDetailView(projectID: project.id)
                            } label: {
                                HStack(spacing: 10) {
                                    IconBadge(icon: "folder.fill", color: Theme.purple, size: 32)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(project.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.primaryText)
                                        Text("\(project.stage.label) · \(project.status.label)")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.secondaryText)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                                }
                                .padding(11)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private func resultSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
            content()
        }
    }
}

