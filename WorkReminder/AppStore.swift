import Foundation
import SwiftUI
import UserNotifications

// MARK: - 数据仓库

@MainActor
final class AppStore: ObservableObject {
    @Published var data: AppData = AppData() {
        didSet {
            if !isLoading { scheduleSave() }
        }
    }
    @Published var notificationStatus: UNAuthorizationStatus = .notDetermined

    var settings: AppSettings {
        get { data.settings }
        set { data.settings = newValue }
    }

    // MARK: 微信纪要

    var weChatDigests: [WeChatDigest] {
        data.weChatDigests ?? []
    }

    func addWeChatDigest(_ digest: WeChatDigest) {
        var list = data.weChatDigests ?? []
        list.insert(digest, at: 0)
        data.weChatDigests = list
        commit()
    }

    func deleteWeChatDigest(id: UUID) {
        guard var list = data.weChatDigests else { return }
        list.removeAll { $0.id == id }
        data.weChatDigests = list
        commit()
    }

    private var isLoading = false
    private var saveTask: Task<Void, Never>?
    private let storeURL: URL
    let attachmentsDirectory: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("WorkReminder", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        storeURL = folder.appendingPathComponent("store.json")
        attachmentsDirectory = folder.appendingPathComponent("Attachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)
        load()
        Task {
            let current = await UNUserNotificationCenter.current().notificationSettings()
            if current.authorizationStatus == .notDetermined {
                _ = await NotificationManager.requestAuthorization()
            }
            await refreshNotificationStatus()
            NotificationManager.shared.rebuild(tasks: data.tasks, settings: data.settings, companies: data.companies)
        }
        NotificationManager.shared.registerCategories()
        NotificationManager.shared.rebuild(tasks: data.tasks, settings: data.settings, companies: data.companies)
    }

    // MARK: 持久化

    private func load() {
        isLoading = true
        defer { isLoading = false }
        guard let raw = try? Data(contentsOf: storeURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(AppData.self, from: raw) {
            data = decoded
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.saveNow() }
        }
    }

    func saveNow() {
        let snapshot = data
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let raw = try? encoder.encode(snapshot) else { return }
        let tmp = storeURL.appendingPathExtension("tmp")
        do {
            try raw.write(to: tmp, options: .atomic)
            _ = try? FileManager.default.replaceItemAt(storeURL, withItemAt: tmp)
        } catch {
            try? raw.write(to: storeURL, options: .atomic)
        }
    }

    private func commit() {
        saveNow()
        NotificationManager.shared.rebuild(tasks: data.tasks, settings: data.settings, companies: data.companies)
    }

    func updateSettings(_ newValue: AppSettings) {
        data.settings = newValue
        commit()
    }

    // MARK: 通知

    func refreshNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationStatus = settings.authorizationStatus
    }

    // MARK: 查询

    func company(_ id: UUID?) -> Company? {
        guard let id else { return nil }
        return data.companies.first { $0.id == id }
    }

    func contact(_ id: UUID?) -> Contact? {
        guard let id else { return nil }
        return data.contacts.first { $0.id == id }
    }

    func project(_ id: UUID?) -> Project? {
        guard let id else { return nil }
        return data.projects.first { $0.id == id }
    }

    func device(_ id: UUID?) -> Device? {
        guard let id else { return nil }
        return data.devices.first { $0.id == id }
    }

    func task(_ id: UUID?) -> TaskItem? {
        guard let id else { return nil }
        return data.tasks.first { $0.id == id }
    }

    func attachment(_ id: UUID) -> Attachment? {
        data.attachments.first { $0.id == id }
    }

    func attachments(for ids: [UUID]) -> [Attachment] {
        ids.compactMap { attachment($0) }
    }

    func attachmentURL(_ item: Attachment) -> URL {
        attachmentsDirectory.appendingPathComponent(item.storedName)
    }

    func contacts(of companyID: UUID) -> [Contact] {
        data.contacts.filter { $0.companyID == companyID }
    }

    func tasks(of companyID: UUID, includeClosed: Bool = true) -> [TaskItem] {
        data.tasks.filter { item in
            guard item.companyID == companyID else { return false }
            return includeClosed || item.isOpen
        }
    }

    func tasks(of projectID: UUID) -> [TaskItem] {
        data.tasks.filter { $0.projectID == projectID }
    }

    func devices(of companyID: UUID) -> [Device] {
        data.devices.filter { $0.companyID == companyID }
    }

    func projects(of companyID: UUID) -> [Project] {
        data.projects.filter { $0.companyID == companyID }
    }

    func records(of deviceID: UUID) -> [MaintenanceRecord] {
        data.maintenanceRecords.filter { $0.deviceID == deviceID }.sorted { $0.date > $1.date }
    }

    var openTasks: [TaskItem] {
        data.tasks.filter { $0.isOpen && $0.status != .cancelled }
    }

    var overdueTasks: [TaskItem] {
        openTasks.filter { $0.isOverdue }
    }

    func tasks(on day: Date) -> [TaskItem] {
        data.tasks.filter { task in
            if let due = task.dueDate, due.isSameDay(as: day) { return true }
            if let start = task.remindStart, start.isSameDay(as: day) { return true }
            return false
        }
        .sorted { lhs, rhs in
            let l = lhs.remindStart ?? lhs.dueDate ?? Date.distantFuture
            let r = rhs.remindStart ?? rhs.dueDate ?? Date.distantFuture
            return l < r
        }
    }

    func tasks(in range: ClosedRange<Date>) -> [TaskItem] {
        data.tasks.filter { task in
            if let due = task.dueDate, range.contains(due) { return true }
            if let created = Optional(task.createdAt), range.contains(created) { return true }
            if let done = task.completedAt, range.contains(done) { return true }
            return false
        }
    }

    // MARK: 任务操作

    func addTask(_ task: TaskItem) {
        var item = task
        item.updatedAt = Date()
        if item.remindStart == nil { item.remindStart = item.createdAt }
        item.history.append(HistoryEntry(action: "创建任务", note: item.sourceText.nonEmpty ?? ""))
        data.tasks.insert(item, at: 0)
        commit()
    }

    func updateTask(_ task: TaskItem, action: String = "修改任务", note: String = "") {
        guard let idx = data.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var item = task
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: action, note: note))
        data.tasks[idx] = item
        commit()
    }

    func completeTask(id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        guard item.status != .completed else { return }
        item.status = .completed
        item.completedAt = Date()
        item.snoozeUntil = nil
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: "确认完成", note: "后续提醒已停止，任务转入完成档案"))
        data.tasks[idx] = item
        commit()
    }

    func reopenTask(id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        item.status = .pending
        item.completedAt = nil
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: "重新打开", note: "恢复提醒"))
        data.tasks[idx] = item
        commit()
    }

    func postponeTask(id: UUID, to newDue: Date, reason: String) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        item.postponements.append(Postponement(at: Date(), fromDue: item.dueDate, toDue: newDue, reason: reason))
        if item.originalDueDate == nil { item.originalDueDate = item.dueDate }
        item.dueDate = newDue
        if item.status == .pending || item.status == .inProgress { item.status = .postponed }
        item.snoozeUntil = nil
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: "延期", note: "新截止：\(newDue.fullDate) \(reason.nonEmpty ?? "")"))
        data.tasks[idx] = item
        commit()
    }

    func snoozeTask(id: UUID, until date: Date, reason: String = "稍后提醒") {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        item.snoozeUntil = date
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: reason, note: "下次提醒：\(date.dateTimeText)"))
        data.tasks[idx] = item
        commit()
    }

    func toggleReminder(id: UUID, enabled: Bool) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        item.remindEnabled = enabled
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: enabled ? "开启提醒" : "关闭提醒"))
        data.tasks[idx] = item
        commit()
    }

    /// 任务建成后调整提醒计划：首次提醒时间、是否持续提醒、每日自定时段
    func setReminderSchedule(id: UUID, start: Date?, enabled: Bool, hours: [Int]?) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        item.remindStart = start
        item.remindEnabled = enabled
        item.customReminderHours = (hours?.isEmpty ?? true) ? nil : hours
        item.updatedAt = Date()
        let hourText = (item.customReminderHours ?? data.settings.reminderHours)
            .map { String(format: "%02d:00", $0) }.joined(separator: " / ")
        item.history.append(HistoryEntry(action: "调整提醒计划",
                                         note: "\(enabled ? "开启" : "关闭") · \(start?.dateTimeText ?? "立即") · 每天 \(hourText)"))
        data.tasks[idx] = item
        commit()
    }

    func cancelTask(id: UUID, reason: String = "") {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        var item = data.tasks[idx]
        item.status = .cancelled
        item.remindEnabled = false
        item.updatedAt = Date()
        item.history.append(HistoryEntry(action: "取消任务", note: reason))
        data.tasks[idx] = item
        commit()
    }

    func deleteTask(id: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        for attID in data.tasks[idx].attachmentIDs {
            removeAttachment(id: attID)
        }
        data.tasks.remove(at: idx)
        commit()
    }

    // MARK: 客户 / 联系人

    func addCompany(_ company: Company) -> Company {
        var item = company
        if item.createdAt == Date.distantPast { item.createdAt = Date() }
        data.companies.insert(item, at: 0)
        commit()
        return item
    }

    func updateCompany(_ company: Company) {
        guard let idx = data.companies.firstIndex(where: { $0.id == company.id }) else { return }
        data.companies[idx] = company
        commit()
    }

    func deleteCompany(id: UUID) {
        data.companies.removeAll { $0.id == id }
        data.contacts.removeAll { $0.companyID == id }
        for idx in data.tasks.indices where data.tasks[idx].companyID == id {
            data.tasks[idx].companyID = nil
        }
        for idx in data.projects.indices where data.projects[idx].companyID == id {
            data.projects[idx].companyID = nil
        }
        for idx in data.devices.indices where data.devices[idx].companyID == id {
            data.devices[idx].companyID = nil
        }
        data.needs.removeAll { $0.companyID == id }
        data.communications.removeAll { $0.companyID == id }
        commit()
    }

    func addContact(_ contact: Contact) -> Contact {
        data.contacts.append(contact)
        commit()
        return contact
    }

    func updateContact(_ contact: Contact) {
        guard let idx = data.contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        data.contacts[idx] = contact
        commit()
    }

    func deleteContact(id: UUID) {
        data.contacts.removeAll { $0.id == id }
        for idx in data.tasks.indices where data.tasks[idx].contactID == id {
            data.tasks[idx].contactID = nil
        }
        commit()
    }

    func addNeed(_ need: CustomerNeed) {
        data.needs.insert(need, at: 0)
        commit()
    }

    func toggleNeed(id: UUID) {
        guard let idx = data.needs.firstIndex(where: { $0.id == id }) else { return }
        data.needs[idx].isClosed.toggle()
        commit()
    }

    func addCommunication(_ log: CommunicationLog) {
        data.communications.insert(log, at: 0)
        commit()
    }

    // MARK: 项目

    func addProject(_ project: Project) -> Project {
        data.projects.insert(project, at: 0)
        commit()
        return project
    }

    func updateProject(_ project: Project) {
        guard let idx = data.projects.firstIndex(where: { $0.id == project.id }) else { return }
        data.projects[idx] = project
        commit()
    }

    func deleteProject(id: UUID) {
        data.projects.removeAll { $0.id == id }
        for idx in data.tasks.indices where data.tasks[idx].projectID == id {
            data.tasks[idx].projectID = nil
        }
        for idx in data.devices.indices where data.devices[idx].projectID == id {
            data.devices[idx].projectID = nil
        }
        commit()
    }

    // MARK: 设备

    func addDevice(_ device: Device) -> Device {
        data.devices.insert(device, at: 0)
        commit()
        return device
    }

    func updateDevice(_ device: Device) {
        guard let idx = data.devices.firstIndex(where: { $0.id == device.id }) else { return }
        var item = device
        item.updatedAt = Date()
        data.devices[idx] = item
        commit()
    }

    func deleteDevice(id: UUID) {
        data.devices.removeAll { $0.id == id }
        for record in data.maintenanceRecords where record.deviceID == id {
            for attID in record.attachmentIDs { removeAttachment(id: attID) }
        }
        data.maintenanceRecords.removeAll { $0.deviceID == id }
        for idx in data.tasks.indices where data.tasks[idx].deviceID == id {
            data.tasks[idx].deviceID = nil
        }
        commit()
    }

    func addMaintenance(_ record: MaintenanceRecord) {
        data.maintenanceRecords.insert(record, at: 0)
        if let idx = data.devices.firstIndex(where: { $0.id == record.deviceID }) {
            var device = data.devices[idx]
            if device.status == .fault { device.status = .normal }
            if record.type == "维修", device.status == .normal { device.status = .normal }
            data.devices[idx] = device
        }
        commit()
    }

    func deleteMaintenance(id: UUID) {
        guard let record = data.maintenanceRecords.first(where: { $0.id == id }) else { return }
        for attID in record.attachmentIDs { removeAttachment(id: attID) }
        data.maintenanceRecords.removeAll { $0.id == id }
        commit()
    }

    // MARK: 附件

    @discardableResult
    func addAttachment(data fileData: Data, fileName: String, note: String = "") -> Attachment? {
        let ext = (fileName as NSString).pathExtension
        let stored = UUID().uuidString + (ext.isEmpty ? "" : "." + ext.lowercased())
        let url = attachmentsDirectory.appendingPathComponent(stored)
        do {
            try fileData.write(to: url, options: .atomic)
        } catch {
            return nil
        }
        let item = Attachment(fileName: fileName, storedName: stored, kind: .from(fileName: fileName),
                              byteSize: fileData.count, note: note)
        data.attachments.append(item)
        return item
    }

    func attach(_ attachmentID: UUID, toTask taskID: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        if !data.tasks[idx].attachmentIDs.contains(attachmentID) {
            data.tasks[idx].attachmentIDs.append(attachmentID)
            data.tasks[idx].history.append(HistoryEntry(action: "添加附件", note: attachment(attachmentID)?.fileName ?? ""))
        }
        commit()
    }

    func attach(_ attachmentID: UUID, toDeviceRecord recordID: UUID) {
        guard let idx = data.maintenanceRecords.firstIndex(where: { $0.id == recordID }) else { return }
        if !data.maintenanceRecords[idx].attachmentIDs.contains(attachmentID) {
            data.maintenanceRecords[idx].attachmentIDs.append(attachmentID)
        }
        commit()
    }

    func detach(_ attachmentID: UUID, fromTask taskID: UUID) {
        guard let idx = data.tasks.firstIndex(where: { $0.id == taskID }) else { return }
        data.tasks[idx].attachmentIDs.removeAll { $0 == attachmentID }
        commit()
    }

    func removeAttachment(id: UUID) {
        guard let item = data.attachments.first(where: { $0.id == id }) else { return }
        try? FileManager.default.removeItem(at: attachmentURL(item))
        data.attachments.removeAll { $0.id == id }
        for idx in data.tasks.indices {
            data.tasks[idx].attachmentIDs.removeAll { $0 == id }
        }
        for idx in data.maintenanceRecords.indices {
            data.maintenanceRecords[idx].attachmentIDs.removeAll { $0 == id }
        }
    }

    func deleteAttachment(id: UUID) {
        removeAttachment(id: id)
        commit()
    }

    // MARK: 搜索

    func searchTasks(_ query: String) -> [TaskItem] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty else { return [] }
        return data.tasks.filter { task in
            if task.title.lowercased().contains(q) { return true }
            if task.detail.lowercased().contains(q) { return true }
            if let company = company(task.companyID), company.name.lowercased().contains(q) { return true }
            if let contact = contact(task.contactID), contact.name.lowercased().contains(q) { return true }
            if let device = device(task.deviceID),
               device.model.lowercased().contains(q) || device.serialNumber.lowercased().contains(q) { return true }
            if let project = project(task.projectID), project.name.lowercased().contains(q) { return true }
            return false
        }
    }

    func searchCompanies(_ query: String) -> [Company] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty else { return [] }
        return data.companies.filter { company in
            if company.name.lowercased().contains(q) { return true }
            if company.region.lowercased().contains(q) || company.address.lowercased().contains(q) { return true }
            return data.contacts.contains { contact in
                contact.companyID == company.id &&
                (contact.name.lowercased().contains(q) || contact.phone.contains(q) || contact.wechat.lowercased().contains(q))
            }
        }
    }

    func searchDevices(_ query: String) -> [Device] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty else { return [] }
        return data.devices.filter { device in
            device.model.lowercased().contains(q) ||
            device.serialNumber.lowercased().contains(q) ||
            device.name.lowercased().contains(q) ||
            device.assetNumber.lowercased().contains(q) ||
            (company(device.companyID)?.name.lowercased().contains(q) ?? false)
        }
    }

    // MARK: 统计

    func stats() -> WorkStats {
        let now = Date()
        let today = now.dayStart
        let weekStart = Calendar.current.date(byAdding: .day, value: -6, to: today) ?? today
        let monthStart = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: now)) ?? today

        var s = WorkStats()
        s.open = openTasks.count
        s.overdue = overdueTasks.count
        s.todayOpen = tasks(on: now).filter { $0.isOpen }.count
        s.todayCreated = data.tasks.filter { $0.createdAt >= today }.count
        s.todayCompleted = data.tasks.filter { ($0.completedAt ?? .distantPast) >= today }.count
        s.weekCompleted = data.tasks.filter { ($0.completedAt ?? .distantPast) >= weekStart }.count
        s.monthCompleted = data.tasks.filter { ($0.completedAt ?? .distantPast) >= monthStart }.count
        s.monthCreated = data.tasks.filter { $0.createdAt >= monthStart }.count
        s.postponed = data.tasks.filter { $0.status == .postponed }.count
        s.totalCompleted = data.tasks.filter { $0.status == .completed }.count
        s.companies = data.companies.count
        s.devices = data.devices.count
        s.projects = data.projects.count
        s.openProjects = data.projects.filter { $0.status == .active }.count
        s.total = data.tasks.count
        return s
    }

    func completionHistory(days: Int) -> [(Date, Int)] {
        let today = Date().dayStart
        return (0..<days).reversed().map { offset in
            let day = today.addingDays(-offset)
            let count = data.tasks.filter { task in
                guard let done = task.completedAt else { return false }
                return done.isSameDay(as: day)
            }.count
            return (day, count)
        }
    }

    func followUpCompanies() -> [Company] {
        data.companies.filter { company in
            if tasks(of: company.id, includeClosed: false).isEmpty == false { return true }
            let last = data.communications.filter { $0.companyID == company.id }.map { $0.at }.max()
            if let last { return last < Date().addingDays(-14) }
            return contacts(of: company.id).isEmpty == false
        }
    }

    // MARK: 全量替换（导入备份 / 清空）

    func replaceAll(with newData: AppData) {
        isLoading = true
        data = newData
        isLoading = false
        saveNow()
        NotificationManager.shared.rebuild(tasks: data.tasks, settings: data.settings, companies: data.companies)
    }

    func wipeAll() {
        let empty = AppData()
        replaceAll(with: empty)
    }
}

// MARK: - 统计结构

struct WorkStats {
    var open = 0
    var overdue = 0
    var todayOpen = 0
    var todayCreated = 0
    var todayCompleted = 0
    var weekCompleted = 0
    var monthCompleted = 0
    var monthCreated = 0
    var postponed = 0
    var totalCompleted = 0
    var total = 0
    var companies = 0
    var devices = 0
    var projects = 0
    var openProjects = 0
}



