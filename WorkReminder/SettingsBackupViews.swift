import SwiftUI
import UIKit
import UserNotifications

// MARK: - 设置

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var lock: LockManager
    @Environment(\.openURL) private var openURL

    @State private var activeAlert: SettingsAlert?
    @State private var showSummary = false
    @State private var pendingCount = 0
    @State private var nextPendingText = "读取中…"
    @State private var scheduleError: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("通知权限", value: notificationStatusText)
                Button {
                    handleNotificationButton()
                } label: {
                    Text(notificationButtonTitle)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                if store.notificationStatus != .authorized {
                    Text("未获得权限时，09:00 / 15:00 / 20:00 的持续提醒无法送达，这是 iOS 系统限制，App 无法绕过。")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            } header: {
                FormSectionHeader(text: "通知")
            }

            Section {
                LabeledContent("待发送提醒", value: "\(pendingCount) 条")
                Text(nextPendingText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                if let scheduleError {
                    Text("排程失败：\(scheduleError)")
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                }
                Button {
                    NotificationManager.shared.scheduleTest()
                } label: {
                    Label("发送 5 秒后的测试通知", systemImage: "bell.badge")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                }
                Button {
                    NotificationManager.shared.rebuild(tasks: store.data.tasks,
                                                       settings: store.data.settings,
                                                       companies: store.data.companies)
                    Task {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        await refreshPending()
                    }
                } label: {
                    Label("立即重新排程全部提醒", systemImage: "arrow.clockwise")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                }
                Text("先点测试通知：若 5 秒后仍没有横幅，请到 iPhone「设置 > 通知 > 智能工作提醒」确认允许通知、横幅和声音。")
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
            } header: {
                FormSectionHeader(text: "通知自检")
            }

            Section {
                ForEach(Array(store.settings.reminderHours.enumerated()), id: \.offset) { index, _ in
                    HStack {
                        DatePicker("时段 \(index + 1)", selection: hourBinding(index),
                                   displayedComponents: .hourAndMinute)
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                        if store.settings.reminderHours.count > 1 {
                            Button {
                                removeSlot(index)
                            } label: {
                                Image(systemName: "minus.circle")
                                    .foregroundStyle(Theme.danger)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Button {
                    addSlot()
                } label: {
                    Label("增加提醒时段", systemImage: "plus.circle")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                }
                Text("未确认完成的任务会在这些时间持续提醒，直到完成、取消或关闭提醒。")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            } header: {
                FormSectionHeader(text: "每日提醒时段")
            }

            Section {
                Stepper("默认稍后提醒：\(store.settings.snoozeMinutes) 分钟",
                        value: Binding(
                            get: { store.settings.snoozeMinutes },
                            set: { value in
                                var s = store.settings
                                s.snoozeMinutes = value
                                store.updateSettings(s)
                            }
                        ), in: 15...120, step: 15)
            } header: {
                FormSectionHeader(text: "快捷操作")
            }

            Section {
                NavigationLink {
                    WeChatDigestListView()
                } label: {
                    Label("AI 微信纪要（截图导入 + 自动摘要）", systemImage: "sparkles")
                        .font(.footnote)
                }
            } header: {
                FormSectionHeader(text: "智能整理")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { store.settings.faceIDEnabled },
                    set: { isOn in
                        if isOn && !BiometricAuth.isAvailable() {
                            activeAlert = .biometrics
                            return
                        }
                        var s = store.settings
                        s.faceIDEnabled = isOn
                        store.updateSettings(s)
                        if !isOn { lock.isLocked = false }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(BiometricAuth.label()) 应用锁")
                        Text("保护客户、设备与项目资料")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            } header: {
                FormSectionHeader(text: "隐私与安全")
            }

            Section {
                LabeledContent("任务记录", value: "\(store.data.tasks.count) 条")
                LabeledContent("附件占用", value: attachmentSizeText)
                LabeledContent("数据存储", value: "仅本机")
                Button(role: .destructive) {
                    activeAlert = .wipeFirst
                } label: {
                    Text("清空全部本地数据")
                        .font(.footnote)
                }
            } header: {
                FormSectionHeader(text: "数据")
            } footer: {
                Text("核心数据保存在 iPhone 本地沙盒，不上传云端；换机前请先在「备份与恢复」中导出备份。")
            }

            Section {
                LabeledContent("版本", value: appVersion)
                Button {
                    showSummary = true
                } label: {
                    Text("查看本周工作总结")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                }
                Text("智能工作提醒 V1.1.2 · 待办 / 客户 / UPS 设备 / 项目一体化本地管理")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            } header: {
                FormSectionHeader(text: "关于")
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task { await refreshPending() }
        }
        .alert(item: $activeAlert) { alert in
            switch alert {
            case .biometrics:
                return Alert(title: Text("当前设备无法使用 \(BiometricAuth.label())"),
                             message: Text("请先在系统设置中为设备启用 Face ID 或 Touch ID，再开启应用锁。"),
                             dismissButton: .default(Text("好")))
            case .wipeFirst:
                return Alert(title: Text("清空全部本地数据？"),
                             message: Text("任务、客户、设备、项目、维修记录和附件都会删除；该操作不可恢复，建议先导出备份。"),
                             primaryButton: .destructive(Text("继续")) { activeAlert = .wipeFinal },
                             secondaryButton: .cancel())
            case .wipeFinal:
                return Alert(title: Text("确认永久清空？"),
                             message: Text("清空后没有云端副本可以恢复。"),
                             primaryButton: .destructive(Text("永久清空")) {
                                 store.wipeAll()
                                 NotificationManager.shared.clearAll()
                                 activeAlert = .wiped
                             },
                             secondaryButton: .cancel())
            case .wiped:
                return Alert(title: Text("已清空"), dismissButton: .default(Text("好")))
            case .rebuildDone:
                return Alert(title: Text("提醒计划已重建"),
                             message: Text("已按当前任务和提醒时段重新排程最近的通知。"),
                             dismissButton: .default(Text("好")))
            }
        }
        .sheet(isPresented: $showSummary) {
            SummarySheet()
        }
    }

    private var notificationStatusText: String {
        switch store.notificationStatus {
        case .authorized: return "已允许"
        case .denied: return "已关闭"
        case .provisional: return "临时授权"
        case .ephemeral: return "临时授权"
        case .notDetermined: return "未请求"
        @unknown default: return "未知"
        }
    }

    private var notificationButtonTitle: String {
        switch store.notificationStatus {
        case .authorized: return "重建提醒计划"
        case .denied: return "前往系统设置开启"
        default: return "请求通知权限"
        }
    }

    private func handleNotificationButton() {
        switch store.notificationStatus {
        case .denied:
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        case .authorized:
            NotificationManager.shared.rebuild(tasks: store.data.tasks,
                                               settings: store.data.settings,
                                               companies: store.data.companies)
            activeAlert = .rebuildDone
        default:
            Task { @MainActor in
                _ = await NotificationManager.requestAuthorization()
                await store.refreshNotificationStatus()
                NotificationManager.shared.rebuild(tasks: store.data.tasks,
                                                   settings: store.data.settings,
                                                   companies: store.data.companies)
            }
        }
    }

    @MainActor
    private func refreshPending() async {
        let snapshot = await NotificationManager.shared.pendingSnapshot()
        pendingCount = snapshot.count
        scheduleError = NotificationManager.shared.lastScheduleError
        if snapshot.nextDates.isEmpty {
            nextPendingText = "暂无待发送提醒：请确认任务未完成、提醒已开启，并设置了时段。"
        } else {
            let text = snapshot.nextDates.prefix(3).map { $0.dateTimeText }.joined(separator: "、")
            nextPendingText = "最近待发：\(text)"
        }
    }

    private func hourBinding(_ index: Int) -> Binding<Date> {
        Binding(
            get: {
                let hours = store.settings.reminderHours
                let hour = index < hours.count ? hours[index] : 9
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = hour
                comps.minute = 0
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { newValue in
                var s = store.settings
                guard index < s.reminderHours.count else { return }
                s.reminderHours[index] = Calendar.current.component(.hour, from: newValue)
                s.reminderHours = Array(Set(s.reminderHours)).sorted()
                store.updateSettings(s)
            }
        )
    }

    private func addSlot() {
        var s = store.settings
        let candidate = [9, 12, 15, 18, 20, 8, 10, 14, 16, 21].first { !s.reminderHours.contains($0) } ?? 9
        s.reminderHours.append(candidate)
        s.reminderHours.sort()
        store.updateSettings(s)
    }

    private func removeSlot(_ index: Int) {
        var s = store.settings
        guard index < s.reminderHours.count, s.reminderHours.count > 1 else { return }
        s.reminderHours.remove(at: index)
        store.updateSettings(s)
    }

    private var attachmentSizeText: String {
        let total = store.data.attachments.reduce(0) { $0 + $1.byteSize }
        let mb = Double(total) / 1024 / 1024
        if mb < 1 { return String(format: "%.0f KB", max(Double(total) / 1024, 0)) }
        return String(format: "%.1f MB", mb)
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

enum SettingsAlert: String, Identifiable {
    case biometrics
    case wipeFirst
    case wipeFinal
    case wiped
    case rebuildDone

    var id: String { rawValue }
}

// MARK: - 备份与恢复

struct BackupView: View {
    @EnvironmentObject private var store: AppStore
    @State private var usePassword = false
    @State private var password = ""
    @State private var importPassword = ""
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var showImporter = false
    @State private var alertText: String?
    @State private var showAlert = false
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                CardContainer(title: "导出备份", icon: "arrow.up.doc") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("备份包含全部任务、客户、设备、项目、维修记录和附件文件，可在换机或重装后恢复。")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                        Toggle("使用密码加密", isOn: $usePassword)
                        if usePassword {
                            SecureField("设置备份密码", text: $password)
                                .textFieldStyle(.roundedBorder)
                        }
                        Button {
                            exportBackup()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "square.and.arrow.up")
                                Text("生成备份文件")
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                CardContainer(title: "从备份恢复", icon: "arrow.down.doc") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("选择之前导出的 .wrbackup / .wrbackup.json 文件。恢复会覆盖当前本地数据，请谨慎操作。")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                        SecureField("备份密码（未加密可留空）", text: $importPassword)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            showImporter = true
                        } label: {
                            HStack(spacing: 6) {
                                if importing { ProgressView().tint(.white) }
                                Image(systemName: "folder")
                                Text(importing ? "正在恢复…" : "选择备份文件")
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Theme.purple, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(importing)
                    }
                }

                CardContainer(title: "说明", icon: "info.circle") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("· 数据仅保存在本机，卸载 App 会连同附件一起删除。")
                        Text("· 建议每周导出一次备份，保存到「文件」或 iCloud 云盘。")
                        Text("· 恢复前请确认当前数据已备份，恢复会整体替换本地数据库。")
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShare) {
            ActivityView(items: shareItems)
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .alert("提示", isPresented: $showAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertText ?? "")
        }
    }

    private func exportBackup() {
        let pwd = usePassword ? password : nil
        if usePassword && password.isEmpty {
            alertText = "请先设置备份密码，或关闭加密选项。"
            showAlert = true
            return
        }
        guard let url = BackupService.export(store: store, password: pwd) else {
            alertText = "备份生成失败，请检查存储空间后重试。"
            showAlert = true
            return
        }
        shareItems = [url]
        showShare = true
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        importing = true
        Task { @MainActor in
            do {
                let summary = try BackupService.restore(from: url,
                                                       password: importPassword.isEmpty ? nil : importPassword,
                                                       store: store)
                alertText = "恢复完成：任务 \(summary.tasks) 条，客户 \(summary.companies) 个，设备 \(summary.devices) 台，附件 \(summary.files) 个。"
            } catch {
                alertText = error.localizedDescription
            }
            importing = false
            showAlert = true
        }
    }
}

