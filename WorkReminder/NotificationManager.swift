import Foundation
import UserNotifications
import UIKit

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    static let categoryTask = "WR_TASK"
    static let actionComplete = "WR_COMPLETE"
    static let actionSnooze30 = "WR_SNOOZE30"
    static let actionSnooze60 = "WR_SNOOZE60"
    static let actionTomorrow = "WR_TOMORROW"
    static let actionOpen = "WR_OPEN"
    static let actionMute = "WR_MUTE"

    static let openTaskNotification = Notification.Name("WROpenTaskNotification")
    /// 2.4 秒双音提示音，随 App 打包，不依赖系统默认音
    static let taskSound = UNNotificationSound(named: UNNotificationSoundName("reminder_chime.wav"))

    /// 由 App 在启动时注入，用于把通知动作写回数据
    var onAction: ((_ action: String, _ taskID: UUID) -> Void)?
    /// 最近一次排程失败原因，供设置页自检展示
    var lastScheduleError: String?

    func registerCategories() {
        let complete = UNNotificationAction(identifier: Self.actionComplete, title: "已完成", options: [])
        let snooze30 = UNNotificationAction(identifier: Self.actionSnooze30, title: "稍后 30 分钟", options: [])
        let snooze60 = UNNotificationAction(identifier: Self.actionSnooze60, title: "稍后 1 小时", options: [])
        let tomorrow = UNNotificationAction(identifier: Self.actionTomorrow, title: "明天处理", options: [])
        let open = UNNotificationAction(identifier: Self.actionOpen, title: "查看详情", options: [.foreground])
        let mute = UNNotificationAction(identifier: Self.actionMute, title: "关闭该任务提醒", options: [.destructive])

        let category = UNNotificationCategory(
            identifier: Self.categoryTask,
            actions: [complete, snooze30, snooze60, tomorrow, open, mute],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
        UNUserNotificationCenter.current().delegate = self
    }

    @discardableResult
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// 滚动排程：只保留最近的 60 条待发通知，其余在下次打开 App / 处理通知时补排
    func rebuild(tasks: [TaskItem], settings: AppSettings, companies: [Company] = []) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { [weak self] pending in
            let ids = pending.map { $0.identifier }.filter { $0.hasPrefix("wr.") }
            if !ids.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: ids)
            }
            self?.schedule(tasks: tasks, settings: settings, companies: companies)
        }
    }

    private func schedule(tasks: [TaskItem], settings: AppSettings, companies: [Company]) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        let now = Date()
        var entries: [(Date, TaskItem)] = []
        var seenKeys = Set<String>()

        func addEntry(_ date: Date, _ task: TaskItem) {
            let key = "\(task.id.uuidString)-\(Int(date.timeIntervalSince1970))"
            guard seenKeys.insert(key).inserted else { return }
            entries.append((date, task))
        }

        for task in tasks where task.isOpen && task.remindEnabled {
            let start = max(task.remindStart ?? now, now)
            let hours = task.customReminderHours.flatMap { $0.isEmpty ? nil : $0 } ?? settings.reminderHours

            // 首次提醒时间单独排一条：支持 14:37 这类非整点。
            // 如果用户就在当前这一分钟设置，秒数已过，按“尽快提醒”处理。
            if let exactStart = task.remindStart {
                if exactStart > now.addingTimeInterval(10) {
                    addEntry(exactStart, task)
                } else if exactStart > now.addingTimeInterval(-180) {
                    addEntry(now.addingTimeInterval(15), task)
                }
            }

            for offset in 0...7 {
                let day = calendar.startOfDay(for: now).addingDays(offset)
                for hour in hours {
                    guard let slot = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { continue }
                    if slot < now.addingTimeInterval(60) { continue }
                    if slot < start { continue }
                    if let snooze = task.snoozeUntil, slot <= snooze { continue }
                    addEntry(slot, task)
                }
            }
            if let snooze = task.snoozeUntil, snooze > now.addingTimeInterval(60) {
                addEntry(snooze, task)
            }
        }

        entries.sort { $0.0 < $1.0 }
        for (date, task) in entries.prefix(60) {
            let content = UNMutableNotificationContent()
            content.title = task.title
            var parts: [String] = []
            if let company = companyName(task: task, companies: companies) { parts.append(company) }
            if let due = task.dueDate {
                let overdue = due < now.dayStart
                parts.append((overdue ? "已逾期 · 原截止 " : "截止 ") + due.shortDate)
            }
            if task.priority == .urgent { parts.append("紧急") }
            content.body = parts.isEmpty ? "任务尚未完成，请确认进度" : parts.joined(separator: "｜")
            content.sound = Self.taskSound
            content.categoryIdentifier = Self.categoryTask
            content.userInfo = ["taskID": task.id.uuidString]
            content.threadIdentifier = "work-reminder"

            let interval = date.timeIntervalSinceNow
            guard interval > 5 else { continue }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let identifier = "wr.\(task.id.uuidString).\(Int(date.timeIntervalSince1970))"
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            center.add(request) { error in
                if let error {
                    DispatchQueue.main.async {
                        NotificationManager.shared.lastScheduleError = error.localizedDescription
                    }
                }
            }
        }
    }

    /// 立即发一条 5 秒后的测试通知，用于确认权限、声音和横幅是否正常
    func scheduleTest(after seconds: TimeInterval = 5) {
        let content = UNMutableNotificationContent()
        content.title = "测试提醒"
        content.body = "如果你看到这条通知，说明通知权限和送达都正常。"
        content.sound = Self.taskSound
        content.threadIdentifier = "work-reminder-test"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(5, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: "wr.test.\(UUID().uuidString)",
                                            content: content,
                                            trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    /// 读取当前待发送通知，用于设置页自检
    func pendingSnapshot() async -> (count: Int, nextDates: [Date]) {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        let dates = requests.compactMap { request -> Date? in
            (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                ?? (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
        }
        return (requests.count, dates.sorted())
    }

    private func companyName(task: TaskItem, companies: [Company]) -> String? {
        guard let id = task.companyID else { return nil }
        return companies.first { $0.id == id }?.name
    }

    func clearAll() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map { $0.identifier })
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let taskIDString = response.notification.request.content.userInfo["taskID"] as? String
        let taskID = taskIDString.flatMap { UUID(uuidString: $0) }
        DispatchQueue.main.async { [weak self] in
            guard let self, let taskID else { return }
            if action == Self.actionOpen {
                NotificationCenter.default.post(name: Self.openTaskNotification, object: taskID)
            } else {
                self.onAction?(action, taskID)
            }
        }
        completionHandler()
    }
}

