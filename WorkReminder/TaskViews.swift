import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct PreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - 任务详情

struct TaskDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let taskID: UUID

    @State private var showEdit = false
    @State private var showPostpone = false
    @State private var showSnoozeDialog = false
    @State private var showCustomSnooze = false
    @State private var showDeleteConfirm = false
    @State private var showCancelConfirm = false
    @State private var previewItem: PreviewItem?
    @State private var showFileImporter = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showAttachmentPicker = false
    @State private var showReminderSheet = false

    var body: some View {
        Group {
            if let task = store.task(taskID) {
                content(task)
            } else {
                EmptyStateView(icon: "questionmark.folder", title: "任务不存在", message: "该任务可能已被删除")
            }
        }
        .background(Theme.background)
        .navigationTitle("任务详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showEdit = true
                    } label: {
                        Label("编辑任务", systemImage: "pencil")
                    }
                    if let task = store.task(taskID) {
                        Button {
                            store.toggleReminder(id: task.id, enabled: !task.remindEnabled)
                        } label: {
                            Label(task.remindEnabled ? "关闭提醒" : "开启提醒",
                                  systemImage: task.remindEnabled ? "bell.slash" : "bell")
                        }
                        Button {
                            showPostpone = true
                        } label: {
                            Label("延期任务", systemImage: "calendar.badge.clock")
                        }
                        Button(role: .destructive) {
                            showCancelConfirm = true
                        } label: {
                            Label("取消任务", systemImage: "xmark.circle")
                        }
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("永久删除", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let task = store.task(taskID) {
                NavigationStack {
                    TaskEditView(task: task)
                }
            }
        }
        .sheet(isPresented: $showPostpone) {
            if let task = store.task(taskID) {
                PostponeSheet(task: task)
            }
        }
        .sheet(isPresented: $showCustomSnooze) {
            CustomSnoozeSheet(taskID: taskID)
        }
        .sheet(isPresented: $showReminderSheet) {
            if let task = store.task(taskID) {
                TaskReminderSheet(task: task)
            }
        }
        .sheet(item: $previewItem) { item in
            QuickLookPreview(url: item.url)
                .ignoresSafeArea()
        }
        .confirmationDialog("稍后提醒", isPresented: $showSnoozeDialog, titleVisibility: .visible) {
            Button("30 分钟后") {
                store.snoozeTask(id: taskID, until: Date().addingMinutes(30), reason: "稍后提醒 30 分钟")
            }
            Button("1 小时后") {
                store.snoozeTask(id: taskID, until: Date().addingMinutes(60), reason: "稍后提醒 1 小时")
            }
            Button("明天上午 09:00") {
                let tomorrow = Date().dayStart.addingDays(1)
                let date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                store.snoozeTask(id: taskID, until: date, reason: "明天处理")
            }
            Button("自定义时间") { showCustomSnooze = true }
            Button("取消", role: .cancel) {}
        }
        .alert("取消这个任务？", isPresented: $showCancelConfirm) {
            Button("取消任务", role: .destructive) {
                store.cancelTask(id: taskID, reason: "用户在详情页主动取消")
                dismiss()
            }
            Button("再想想", role: .cancel) {}
        } message: {
            Text("取消后提醒会停止，记录仍保留在档案中可查询。")
        }
        .alert("永久删除该任务？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                store.deleteTask(id: taskID)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后任务、附件关联和历史记录将无法恢复。业务记录建议改为「取消任务」保留留痕。")
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            handleFileImport(result)
        }
        .photosPicker(isPresented: $showAttachmentPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { @MainActor in await importPhoto(item) }
        }
    }

    @ViewBuilder
    private func content(_ task: TaskItem) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                summaryCard(task)
                actionGrid(task)
                if task.status == .completed {
                    completedCard(task)
                }
                relationCard(task)
                if !task.detail.isEmpty {
                    CardContainer(title: "备注与原始记录", icon: "text.alignleft") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(task.detail).font(.footnote).foregroundStyle(Theme.primaryText)
                            if !task.sourceText.isEmpty {
                                Text("原始输入：\(task.sourceText)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                            }
                        }
                    }
                }
                reminderCard(task)
                attachmentCard(task)
                historyCard(task)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
    }

    private func summaryCard(_ task: TaskItem) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                Text(task.title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Theme.primaryText)
                    .strikethrough(task.status == .completed)

                HStack(spacing: 6) {
                    StatusChip(text: task.status.label, color: task.status.color)
                    StatusChip(text: "优先级 \(task.priority.label)", color: task.priority.color, icon: task.priority.icon)
                    if task.isOverdue {
                        StatusChip(text: "已逾期", color: Theme.danger)
                    }
                    if !task.remindEnabled {
                        StatusChip(text: "提醒关闭", color: Theme.secondaryText, icon: "bell.slash")
                    }
                }

                Divider()

                VStack(spacing: 7) {
                    LabelValueRow(label: "创建时间", value: task.createdAt.dateTimeText)
                    LabelValueRow(label: "计划提醒", value: task.remindStart?.dateTimeText ?? "未设置")
                    LabelValueRow(label: "截止日期", value: task.dueDate?.dateTimeText ?? "未设置")
                    if let original = task.originalDueDate {
                        LabelValueRow(label: "原截止", value: original.fullDate)
                    }
                    if let snooze = task.snoozeUntil, snooze > Date() {
                        LabelValueRow(label: "稍后提醒", value: snooze.dateTimeText)
                    }
                    LabelValueRow(label: "延期记录", value: task.postponements.isEmpty ? "无" : "\(task.postponements.count) 次")
                }
            }
        }
    }

    private func actionGrid(_ task: TaskItem) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            if task.status != .completed {
                BigActionButton(title: "确认完成", icon: "checkmark.circle.fill", color: Theme.success) {
                    store.completeTask(id: task.id)
                }
                BigActionButton(title: "延期", icon: "calendar.badge.clock", color: Theme.warning) {
                    showPostpone = true
                }
                BigActionButton(title: "稍后提醒", icon: "clock.arrow.circlepath", color: Theme.accent) {
                    showSnoozeDialog = true
                }
                BigActionButton(title: task.remindEnabled ? "关闭提醒" : "开启提醒",
                                icon: task.remindEnabled ? "bell.slash" : "bell",
                                color: Theme.purple) {
                    store.toggleReminder(id: task.id, enabled: !task.remindEnabled)
                }
            } else {
                BigActionButton(title: "重新打开", icon: "arrow.uturn.backward", color: Theme.accent) {
                    store.reopenTask(id: task.id)
                }
                BigActionButton(title: "导出记录", icon: "square.and.arrow.up", color: Theme.secondaryText) {
                    exportSingle(task)
                }
            }
        }
    }

    private func completedCard(_ task: TaskItem) -> some View {
        CardContainer(title: "完成档案", icon: "checkmark.seal.fill") {
            VStack(spacing: 8) {
                LabelValueRow(label: "完成时间", value: task.completedAt?.dateTimeText ?? "—")
                LabelValueRow(label: "按时情况", value: completionTiming(task))
                LabelValueRow(label: "历史修改", value: "\(task.history.count) 条")
            }
        }
    }

    private func completionTiming(_ task: TaskItem) -> String {
        guard let done = task.completedAt, let due = task.dueDate else { return "未设置截止日期" }
        if done <= due { return "按时完成" }
        let hours = done.timeIntervalSince(due) / 3600
        if hours < 24 { return String(format: "逾期 %.0f 小时完成", hours) }
        return String(format: "逾期 %.0f 天完成", hours / 24)
    }

    private func relationCard(_ task: TaskItem) -> some View {
        CardContainer(title: "关联档案", icon: "link") {
            VStack(spacing: 0) {
                if let company = store.company(task.companyID) {
                    NavigationLink {
                        CompanyDetailView(companyID: company.id)
                    } label: {
                        relationRow(icon: "building.2", title: "客户", value: company.name)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 34)
                }
                if let contact = store.contact(task.contactID) {
                    relationRow(icon: "person", title: "联系人", value: contact.name + (contact.phone.isEmpty ? "" : " · \(contact.phone)"))
                    Divider().padding(.leading, 34)
                }
                if let project = store.project(task.projectID) {
                    NavigationLink {
                        ProjectDetailView(projectID: project.id)
                    } label: {
                        relationRow(icon: "folder", title: "项目", value: project.name)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 34)
                }
                if let device = store.device(task.deviceID) {
                    NavigationLink {
                        DeviceDetailView(deviceID: device.id)
                    } label: {
                        relationRow(icon: "bolt", title: "设备", value: "\(device.brand) \(device.model) · SN \(device.serialNumber)")
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 34)
                }
                if task.companyID == nil && task.projectID == nil && task.deviceID == nil && task.contactID == nil {
                    Text("尚未关联客户、项目或设备，可在编辑页补充")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.vertical, 6)
                }
            }
        }
    }

    private func relationRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(Theme.accent)
                .frame(width: 18)
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 40, alignment: .leading)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 9))
                .foregroundStyle(Theme.tertiaryText)
        }
        .padding(.vertical, 8)
    }

    private func reminderCard(_ task: TaskItem) -> some View {
        let hours = task.customReminderHours ?? store.settings.reminderHours
        let times = hours.map { String(format: "%02d:00", $0) }.joined(separator: " / ")
        return CardContainer(title: "提醒计划", icon: "bell.badge") {
            VStack(alignment: .leading, spacing: 8) {
                if let first = task.remindStart {
                    Text("首次提醒：\(first.dateTimeText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.primaryText)
                }
                Text("每天 \(times) 提醒\(task.customReminderHours == nil ? "（跟随全局设置）" : "（已自定义）")，未确认完成会持续提醒；完成、取消或关闭提醒后停止。")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                if let next = nextReminder(for: task) {
                    HStack(spacing: 6) {
                        Image(systemName: "clock").font(.caption).foregroundStyle(Theme.accent)
                        Text("下次提醒：\(next.dateTimeText)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.primaryText)
                    }
                } else {
                    Text("当前没有可排程的提醒（已关闭、已完成或未到提醒开始时间）")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                Button {
                    showReminderSheet = true
                } label: {
                    Label("建成后仍可自定义提醒时间与时段", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private func attachmentCard(_ task: TaskItem) -> some View {
        CardContainer(title: "附件（\(task.attachmentIDs.count)）", icon: "paperclip") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("文件", systemImage: "folder")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Theme.accentSoft, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        showAttachmentPicker = true
                    } label: {
                        Label("照片", systemImage: "photo")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Theme.accentSoft, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                if task.attachmentIDs.isEmpty {
                    Text("支持相册、文件（PDF / Word / Excel）和现场照片")
                        .font(.caption)
                        .foregroundStyle(Theme.tertiaryText)
                } else {
                    ForEach(store.attachments(for: task.attachmentIDs)) { attachment in
                        AttachmentRow(attachment: attachment) { url in
                            previewItem = PreviewItem(url: url)
                        } onDelete: {
                            store.detach(attachment.id, fromTask: task.id)
                        }
                    }
                }
            }
        }
    }

    private func historyCard(_ task: TaskItem) -> some View {
        CardContainer(title: "操作历史", icon: "clock.arrow.circlepath") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(task.history.reversed()) { entry in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(Theme.accent.opacity(0.5))
                            .frame(width: 6, height: 6)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(entry.action).font(.caption.weight(.semibold)).foregroundStyle(Theme.primaryText)
                                Spacer()
                                Text(entry.at.dateTimeText).font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                            }
                            if !entry.note.isEmpty {
                                Text(entry.note).font(.caption).foregroundStyle(Theme.secondaryText)
                            }
                        }
                    }
                }
                if task.history.isEmpty {
                    Text("暂无历史记录").font(.caption).foregroundStyle(Theme.secondaryText)
                }
            }
        }
    }

    private func nextReminder(for task: TaskItem) -> Date? {
        guard task.isOpen, task.remindEnabled else { return nil }
        let now = Date()
        let start = max(task.remindStart ?? now, now)
        if let snooze = task.snoozeUntil, snooze > now { return snooze }
        var candidates: [Date] = []
        if let exact = task.remindStart, exact > now {
            candidates.append(exact)
        }
        let calendar = Calendar.current
        let hours = task.customReminderHours ?? store.settings.reminderHours
        for offset in 0...7 {
            let day = now.dayStart.addingDays(offset)
            for hour in hours {
                if let slot = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                   slot > now, slot >= start {
                    candidates.append(slot)
                }
            }
        }
        return candidates.min()
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        for url in urls {
            let needsScope = url.startAccessingSecurityScopedResource()
            defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
            guard let raw = try? Data(contentsOf: url) else { continue }
            if let attachment = store.addAttachment(data: raw, fileName: url.lastPathComponent) {
                store.attach(attachment.id, toTask: taskID)
            }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        guard let raw = try? await item.loadTransferable(type: Data.self) else { return }
        let name = "现场照片_\(DateFmt.fileStamp.string(from: Date())).jpg"
        if let attachment = store.addAttachment(data: raw, fileName: name) {
            store.attach(attachment.id, toTask: taskID)
        }
        photoItem = nil
    }

    private func exportSingle(_ task: TaskItem) {
        let csv = ExportService.tasksCSV([task], store: store)
        if let url = ExportService.write(text: csv, fileName: "任务记录_\(DateFmt.fileStamp.string(from: Date())).csv") {
            previewItem = PreviewItem(url: url)
        }
    }
}

// MARK: - 延期

struct PostponeSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let task: TaskItem
    @State private var newDue: Date
    @State private var reason = ""

    init(task: TaskItem) {
        self.task = task
        _newDue = State(initialValue: task.dueDate?.addingDays(1) ?? Date().dayStart.addingDays(1))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("新的截止日期") {
                    DatePicker("截止", selection: $newDue, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
                Section("延期原因（可留空）") {
                    TextEditor(text: $reason)
                        .frame(minHeight: 70)
                }
                if let original = task.dueDate {
                    Section {
                        LabelValueRow(label: "原截止", value: original.dateTimeText)
                    }
                }
            }
            .navigationTitle("延期任务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.postponeTask(id: task.id, to: newDue, reason: reason.trimmed)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

struct CustomSnoozeSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let taskID: UUID
    @State private var date = Date().addingMinutes(120)

    var body: some View {
        NavigationStack {
            Form {
                Section("下次提醒时间") {
                    DatePicker("时间", selection: $date, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
                Section {
                    Text("仅在所选时间额外提醒一次；若仍未完成，会继续按每日固定时段提醒。")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .navigationTitle("自定义提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        store.snoozeTask(id: taskID, until: date, reason: "自定义稍后提醒")
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - 自定义提醒计划

struct TaskReminderSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let task: TaskItem
    @State private var enabled: Bool
    @State private var startHas: Bool
    @State private var start: Date
    @State private var useGlobal: Bool
    @State private var hours: [Int]
    @State private var showEmptyHours = false

    init(task: TaskItem) {
        self.task = task
        let stored = task.customReminderHours ?? []
        _enabled = State(initialValue: task.remindEnabled)
        _startHas = State(initialValue: task.remindStart != nil)
        _start = State(initialValue: task.remindStart ?? Date())
        _useGlobal = State(initialValue: stored.isEmpty)
        _hours = State(initialValue: stored.isEmpty ? [9, 15, 20] : stored)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("提醒开关") {
                    Toggle("持续提醒，直到确认为止", isOn: $enabled)
                    if enabled {
                        Toggle("设置首次提醒时间", isOn: $startHas)
                        if startHas {
                            DatePicker("首次提醒", selection: $start, displayedComponents: [.date, .hourAndMinute])
                                .environment(\.locale, Locale(identifier: "zh_CN"))
                        }
                    }
                }

                Section("每天提醒时段") {
                    Toggle("跟随全局设置（\(globalText)）", isOn: $useGlobal)
                    if !useGlobal {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                            ForEach(0..<24, id: \.self) { hour in
                                Button {
                                    toggle(hour)
                                } label: {
                                    Text(String(format: "%02d", hour))
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background(hours.contains(hour) ? Theme.accent : Theme.accentSoft,
                                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .foregroundStyle(hours.contains(hour) ? Color.white : Theme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    Text("选中的整点会各提醒一次；至少选择一个时段。")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                    Text("若首次提醒时间已过当前时间，保存后会自动顺延到 1 分钟后提醒一次。")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .navigationTitle("自定义提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                }
            }
            .alert("请至少选择一个提醒时段", isPresented: $showEmptyHours) {
                Button("好", role: .cancel) {}
            } message: {
                Text("也可以打开「跟随全局设置」使用默认的 09:00 / 15:00 / 20:00。")
            }
        }
    }

    private var globalText: String {
        store.settings.reminderHours.map { String(format: "%02d:00", $0) }.joined(separator: " / ")
    }

    private func toggle(_ hour: Int) {
        if let index = hours.firstIndex(of: hour) {
            hours.remove(at: index)
        } else {
            hours.append(hour)
        }
    }

    private func save() {
        if !useGlobal && hours.isEmpty {
            showEmptyHours = true
            return
        }
        var effectiveStart: Date?
        if startHas {
            // DatePicker 只到分钟，秒数通常已过；若选的就是当前分钟，
            // 直接顺延到 1 分钟后，保证保存后能收到一次提醒。
            effectiveStart = start > Date().addingTimeInterval(5) ? start : Date().addingTimeInterval(60)
        }
        store.setReminderSchedule(id: task.id,
                                  start: effectiveStart,
                                  enabled: enabled,
                                  hours: useGlobal ? nil : hours.sorted())
        dismiss()
    }
}

// MARK: - 新建 / 编辑任务

struct TaskEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let existing: TaskItem?
    @State private var title: String
    @State private var detail: String
    @State private var priority: Priority
    @State private var status: TaskStatus
    @State private var hasRemind: Bool
    @State private var remindDate: Date
    @State private var hasDue: Bool
    @State private var dueDate: Date
    @State private var remindEnabled: Bool
    @State private var companyID: UUID?
    @State private var contactID: UUID?
    @State private var projectID: UUID?
    @State private var deviceID: UUID?
    @State private var showValidation = false
    @State private var showNewCompany = false
    @State private var showNewContact = false
    @State private var showNewProject = false
    @State private var showNewDevice = false

    init(task: TaskItem? = nil, presetDue: Date? = nil, presetProject: UUID? = nil) {
        existing = task
        let now = Date()
        _title = State(initialValue: task?.title ?? "")
        _detail = State(initialValue: task?.detail ?? "")
        _priority = State(initialValue: task?.priority ?? .normal)
        _status = State(initialValue: task?.status ?? .pending)
        _hasRemind = State(initialValue: task?.remindStart != nil || task == nil)
        _remindDate = State(initialValue: task?.remindStart ?? now)
        _hasDue = State(initialValue: task?.dueDate != nil || presetDue != nil)
        _dueDate = State(initialValue: task?.dueDate ?? presetDue ?? now)
        _remindEnabled = State(initialValue: task?.remindEnabled ?? true)
        _companyID = State(initialValue: task?.companyID)
        _contactID = State(initialValue: task?.contactID)
        _projectID = State(initialValue: task?.projectID ?? presetProject)
        _deviceID = State(initialValue: task?.deviceID)
    }

    var body: some View {
        Form {
            Section {
                TextField("任务标题", text: $title, axis: .vertical)
                    .font(.body.weight(.medium))
                TextField("补充说明（可留空）", text: $detail, axis: .vertical)
                    .lineLimit(3...8)
                    .font(.footnote)
            } header: {
                FormSectionHeader(text: "任务内容")
            }

            Section {
                Picker("优先级", selection: $priority) {
                    ForEach(Priority.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                if existing != nil {
                    Picker("状态", selection: $status) {
                        ForEach([TaskStatus.pending, .inProgress, .postponed, .completed, .cancelled]) { item in
                            Text(item.label).tag(item)
                        }
                    }
                }
            } header: {
                FormSectionHeader(text: "状态")
            }

            Section {
                Toggle("设置计划提醒", isOn: $hasRemind)
                if hasRemind {
                    DatePicker("提醒时间", selection: $remindDate, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
                Toggle("持续提醒", isOn: $remindEnabled)
                Text("未确认完成前，每天 \(store.settings.reminderHours.map { String(format: "%02d:00", $0) }.joined(separator: " / ")) 持续提醒")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            } header: {
                FormSectionHeader(text: "提醒")
            }

            Section {
                Toggle("设置截止日期", isOn: $hasDue)
                if hasDue {
                    DatePicker("截止日期", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
            } header: {
                FormSectionHeader(text: "截止")
            }

            Section {
                Picker("客户", selection: $companyID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(store.data.companies) { company in
                        Text(company.name).tag(Optional(company.id))
                    }
                }
                Picker("联系人", selection: $contactID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(availableContacts) { contact in
                        Text(contact.name).tag(Optional(contact.id))
                    }
                }
                Picker("项目", selection: $projectID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(store.data.projects) { project in
                        Text(project.name).tag(Optional(project.id))
                    }
                }
                Picker("设备", selection: $deviceID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(store.data.devices) { device in
                        Text("\(device.brand) \(device.model) · \(device.serialNumber)").tag(Optional(device.id))
                    }
                }
            } header: {
                FormSectionHeader(text: "关联档案")
            }

            Section {
                Menu {
                    Button("新建客户") { showNewCompany = true }
                    Button("新建联系人") { showNewContact = true }
                    Button("新建项目") { showNewProject = true }
                    Button("新建 UPS 设备") { showNewDevice = true }
                } label: {
                    Label("手动新建档案并关联", systemImage: "plus.circle")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
            } footer: {
                Text("新建后返回本页，在上方选择对应档案即可完成关联。")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .navigationTitle(existing == nil ? "新建任务" : "编辑任务")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save)
                    .fontWeight(.semibold)
            }
        }
        .alert("请填写任务标题", isPresented: $showValidation) {
            Button("好", role: .cancel) {}
        }
        .sheet(isPresented: $showNewCompany) {
            NavigationStack { CompanyEditView() }
        }
        .sheet(isPresented: $showNewContact) {
            NavigationStack { ContactEditView(companyID: companyID) }
        }
        .sheet(isPresented: $showNewProject) {
            NavigationStack { ProjectEditView() }
        }
        .sheet(isPresented: $showNewDevice) {
            NavigationStack { DeviceEditView() }
        }
        .onChange(of: companyID) { _, _ in
            if let contactID, let contract = store.contact(contactID), contract.companyID != companyID {
                self.contactID = nil
            }
        }
    }

    private var availableContacts: [Contact] {
        guard let companyID else { return store.data.contacts }
        return store.data.contacts.filter { $0.companyID == companyID }
    }

    private func save() {
        let cleanTitle = title.trimmed
        guard !cleanTitle.isEmpty else {
            showValidation = true
            return
        }

        var task = existing ?? TaskItem(title: cleanTitle)
        task.title = cleanTitle
        task.detail = detail.trimmed
        task.priority = priority
        task.status = status
        task.remindStart = hasRemind ? remindDate : nil
        task.dueDate = hasDue ? dueDate : nil
        task.remindEnabled = remindEnabled
        task.companyID = companyID
        task.contactID = contactID
        task.projectID = projectID
        task.deviceID = deviceID
        if task.status == .completed && task.completedAt == nil { task.completedAt = Date() }

        if existing == nil {
            store.addTask(task)
        } else {
            store.updateTask(task)
        }
        dismiss()
    }
}

