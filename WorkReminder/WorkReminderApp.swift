import SwiftUI
import UserNotifications

@main
struct WorkReminderApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var lockManager = LockManager()

    init() {
        NotificationManager.shared.registerCategories()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(lockManager)
                .tint(Theme.accent)
                .preferredColorScheme(nil)
        }
    }
}

enum RootTab: Hashable {
    case home
    case calendar
    case add
    case customer
    case archive
}

struct IdentifiedTask: Identifiable {
    var id: UUID
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var lock: LockManager
    @Environment(\.scenePhase) private var scenePhase

    @State private var selection: RootTab = .home
    @State private var showQuickAdd = false
    @State private var openedTask: IdentifiedTask?
    @State private var didConfigure = false

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label("首页", systemImage: "rectangle.grid.2x2.fill") }
                .tag(RootTab.home)

            CalendarScreen()
                .tabItem { Label("日历", systemImage: "calendar") }
                .tag(RootTab.calendar)

            Color.clear
                .tabItem { Label("新增", systemImage: "plus.circle.fill") }
                .tag(RootTab.add)

            CustomerListView()
                .tabItem { Label("客户", systemImage: "person.2.fill") }
                .tag(RootTab.customer)

            ArchiveView()
                .tabItem { Label("档案", systemImage: "archivebox.fill") }
                .tag(RootTab.archive)
        }
        .onChange(of: selection) { oldValue, newValue in
            if newValue == .add {
                selection = oldValue
                showQuickAdd = true
            }
        }
        .sheet(isPresented: $showQuickAdd) {
            QuickAddView()
        }
        .sheet(item: $openedTask) { box in
            NavigationStack {
                TaskDetailView(taskID: box.id)
            }
        }
        .overlay {
            if lock.isLocked {
                LockScreen()
            }
        }
        .onAppear(perform: configure)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                if store.settings.faceIDEnabled && lock.isLocked {
                    lock.unlock(enabled: true)
                }
                Task {
                    await store.refreshNotificationStatus()
                    NotificationManager.shared.rebuild(tasks: store.data.tasks,
                                                       settings: store.data.settings,
                                                       companies: store.data.companies)
                }
            case .background:
                if store.settings.faceIDEnabled {
                    lock.lockIfEnabled(true)
                }
            default:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NotificationManager.openTaskNotification)) { note in
            if let id = note.object as? UUID {
                openedTask = IdentifiedTask(id: id)
            }
        }
    }

    private func configure() {
        guard !didConfigure else { return }
        didConfigure = true

        NotificationManager.shared.onAction = { action, taskID in
            Task { @MainActor in
                switch action {
                case NotificationManager.actionComplete:
                    store.completeTask(id: taskID)
                case NotificationManager.actionSnooze30:
                    store.snoozeTask(id: taskID, until: Date().addingMinutes(30), reason: "稍后提醒 30 分钟")
                case NotificationManager.actionSnooze60:
                    store.snoozeTask(id: taskID, until: Date().addingMinutes(60), reason: "稍后提醒 1 小时")
                case NotificationManager.actionTomorrow:
                    let tomorrow = Date().dayStart.addingDays(1)
                    let hour = store.settings.reminderHours.first ?? 9
                    let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: tomorrow) ?? tomorrow
                    store.snoozeTask(id: taskID, until: date, reason: "明天处理")
                case NotificationManager.actionMute:
                    store.toggleReminder(id: taskID, enabled: false)
                default:
                    break
                }
            }
        }

        if store.settings.faceIDEnabled {
            lock.lockIfEnabled(true)
            lock.unlock(enabled: true)
        }
    }
}

// MARK: - 锁屏

struct LockScreen: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var lock: LockManager

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.accent, Theme.purple.opacity(0.85)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 52, weight: .semibold))
                    .foregroundStyle(.white)

                VStack(spacing: 6) {
                    Text("智能工作提醒")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                    Text("客户、设备与项目资料已加密锁定")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.85))
                }

                Button {
                    lock.unlock(enabled: store.settings.faceIDEnabled)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "faceid")
                        Text("使用 \(BiometricAuth.label()) 解锁")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 13)
                    .background(.white, in: Capsule())
                }

                if let error = lock.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .padding(32)
        }
        .transition(.opacity)
    }
}
