import Foundation

// MARK: - 枚举

enum TaskStatus: String, Codable, CaseIterable, Identifiable {
    case pending
    case inProgress
    case postponed
    case completed
    case archived
    case cancelled

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pending: return "待处理"
        case .inProgress: return "进行中"
        case .postponed: return "已延期"
        case .completed: return "已完成"
        case .archived: return "已归档"
        case .cancelled: return "已取消"
        }
    }

    var symbol: String {
        switch self {
        case .pending: return "circle"
        case .inProgress: return "circle.dotted"
        case .postponed: return "clock.arrow.circlepath"
        case .completed: return "checkmark.circle.fill"
        case .archived: return "archivebox.fill"
        case .cancelled: return "xmark.circle"
        }
    }

    /// 是否仍属于“需要提醒的未结束任务”
    var isOpen: Bool {
        self == .pending || self == .inProgress || self == .postponed
    }
}

enum Priority: String, Codable, CaseIterable, Identifiable {
    case low
    case normal
    case high
    case urgent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .low: return "低"
        case .normal: return "普通"
        case .high: return "高"
        case .urgent: return "紧急"
        }
    }

    var weight: Int {
        switch self {
        case .low: return 1
        case .normal: return 2
        case .high: return 3
        case .urgent: return 4
        }
    }
}

enum DeviceStatus: String, Codable, CaseIterable, Identifiable {
    case normal
    case warning
    case fault
    case repairing
    case disabled

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal: return "正常"
        case .warning: return "告警"
        case .fault: return "故障"
        case .repairing: return "维修中"
        case .disabled: return "停用"
        }
    }
}

enum ProjectStage: String, Codable, CaseIterable, Identifiable {
    case requirement
    case solution
    case procurement
    case implementation
    case acceptance
    case settlement

    var id: String { rawValue }

    var label: String {
        switch self {
        case .requirement: return "需求确认"
        case .solution: return "方案与报价"
        case .procurement: return "备件与采购"
        case .implementation: return "实施与维修"
        case .acceptance: return "验收与交付"
        case .settlement: return "商务收尾"
        }
    }

    var index: Int {
        ProjectStage.allCases.firstIndex(of: self) ?? 0
    }
}

enum ProjectStatus: String, Codable, CaseIterable, Identifiable {
    case active
    case paused
    case completed
    case archived

    var id: String { rawValue }

    var label: String {
        switch self {
        case .active: return "进行中"
        case .paused: return "暂停"
        case .completed: return "已完成"
        case .archived: return "已归档"
        }
    }
}

enum AttachmentKind: String, Codable, CaseIterable {
    case image
    case pdf
    case word
    case excel
    case other

    var label: String {
        switch self {
        case .image: return "图片"
        case .pdf: return "PDF"
        case .word: return "Word"
        case .excel: return "Excel"
        case .other: return "文件"
        }
    }

    var symbol: String {
        switch self {
        case .image: return "photo"
        case .pdf: return "doc.richtext"
        case .word: return "doc.text"
        case .excel: return "tablecells"
        case .other: return "paperclip"
        }
    }

    static func from(fileName: String) -> AttachmentKind {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp":
            return .image
        case "pdf":
            return .pdf
        case "doc", "docx":
            return .word
        case "xls", "xlsx", "csv":
            return .excel
        default:
            return .other
        }
    }
}

// MARK: - 记录型小结构

struct Postponement: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var at: Date = Date()
    var fromDue: Date?
    var toDue: Date?
    var reason: String = ""
}

struct HistoryEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var at: Date = Date()
    var action: String
    var note: String = ""
}

// MARK: - 任务

struct TaskItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var detail: String = ""
    var status: TaskStatus = .pending
    var priority: Priority = .normal
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var remindStart: Date?
    var dueDate: Date?
    var originalDueDate: Date?
    var completedAt: Date?
    var remindEnabled: Bool = true
    var snoozeUntil: Date?
    /// 每个任务可单独指定每天的提醒时段（小时，0-23）；为空时使用全局设置
    var customReminderHours: [Int]? = nil
    var companyID: UUID?
    var contactID: UUID?
    var projectID: UUID?
    var deviceID: UUID?
    var attachmentIDs: [UUID] = []
    var postponements: [Postponement] = []
    var history: [HistoryEntry] = []
    var sourceText: String = ""

    var isOpen: Bool { status.isOpen }

    var isOverdue: Bool {
        guard isOpen, let due = dueDate else { return false }
        return due < Calendar.current.startOfDay(for: Date())
    }
}

// MARK: - 客户与联系人

struct Company: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var industry: String = ""
    var customerType: String = ""
    var region: String = ""
    var address: String = ""
    var note: String = ""
    var createdAt: Date = Date()
}

struct Contact: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var companyID: UUID?
    var name: String
    var title: String = ""
    var department: String = ""
    var phone: String = ""
    var wechat: String = ""
    var email: String = ""
    var note: String = ""
    var createdAt: Date = Date()
}

struct CustomerNeed: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var companyID: UUID
    var content: String
    var expectedDate: Date?
    var isClosed: Bool = false
    var createdAt: Date = Date()
}

struct CommunicationLog: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var companyID: UUID
    var contactID: UUID?
    var at: Date = Date()
    var channel: String = "电话"
    var content: String = ""
    var nextAction: String = ""
    var taskID: UUID?
}

// MARK: - 项目

struct Project: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var companyID: UUID?
    var owner: String = ""
    var startDate: Date?
    var endDate: Date?
    var stage: ProjectStage = .requirement
    var status: ProjectStatus = .active
    var note: String = ""
    var createdAt: Date = Date()
}

// MARK: - UPS 设备

struct Device: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var companyID: UUID?
    var projectID: UUID?
    var name: String = "UPS"
    var brand: String = ""
    var model: String = ""
    var ratedPower: String = ""
    var category: String = ""
    var serialNumber: String = ""
    var assetNumber: String = ""
    var customerNumber: String = ""
    var location: String = ""
    var room: String = ""
    var installDate: Date?
    var commissionDate: Date?
    var batteryBrand: String = ""
    var batteryModel: String = ""
    var batteryCount: Int = 0
    var batteryCapacity: String = ""
    var batteryGroups: Int = 0
    var batteryInstallDate: Date?
    var warrantyStart: Date?
    var warrantyEnd: Date?
    var contract: String = ""
    var serviceUnit: String = ""
    var serviceContact: String = ""
    var status: DeviceStatus = .normal
    var faultPhenomenon: String = ""
    var faultCode: String = ""
    var causeAnalysis: String = ""
    var riskNote: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}

struct MaintenanceRecord: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var deviceID: UUID
    var date: Date = Date()
    var type: String = "维修"
    var phenomenon: String = ""
    var process: String = ""
    var parts: String = ""
    var result: String = ""
    var testData: String = ""
    var technician: String = ""
    var attachmentIDs: [UUID] = []
}

// MARK: - 附件

struct Attachment: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var fileName: String
    var storedName: String
    var kind: AttachmentKind = .other
    var byteSize: Int = 0
    var note: String = ""
    var createdAt: Date = Date()
}

// MARK: - 设置

struct AppSettings: Codable {
    var reminderHours: [Int] = [9, 15, 20]
    var faceIDEnabled: Bool = false
    var autoCreateArchive: Bool = true
    var snoozeMinutes: Int = 30
}

// MARK: - 微信沟通纪要

struct WeChatMessage: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var sender: String = ""
    var text: String = ""
    var date: Date?
}

struct WeChatDigest: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var rangeStart: Date?
    var rangeEnd: Date?
    var messageCount: Int = 0
    var participants: [String] = []
    var summary: String = ""
    var highlights: [String] = []
    var actionItems: [String] = []
    var sourceNote: String = ""
    var createdAt: Date = Date()
}

// MARK: - 根数据

struct AppData: Codable {
    var schemaVersion: Int = 1
    var tasks: [TaskItem] = []
    var companies: [Company] = []
    var contacts: [Contact] = []
    var projects: [Project] = []
    var devices: [Device] = []
    var maintenanceRecords: [MaintenanceRecord] = []
    var attachments: [Attachment] = []
    var needs: [CustomerNeed] = []
    var communications: [CommunicationLog] = []
    var settings: AppSettings = AppSettings()
    var weChatDigests: [WeChatDigest]? = nil
}

// MARK: - 日期工具

extension Date {
    var dayStart: Date { Calendar.current.startOfDay(for: self) }
    var dayEnd: Date { Calendar.current.date(byAdding: .day, value: 1, to: dayStart) ?? self }

    func addingDays(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self) ?? self
    }

    func addingMinutes(_ minutes: Int) -> Date {
        Calendar.current.date(byAdding: .minute, value: minutes, to: self) ?? self
    }

    var shortDate: String { DateFmt.md.string(from: self) }
    var fullDate: String { DateFmt.ymd.string(from: self) }
    var timeText: String { DateFmt.hm.string(from: self) }
    var dateTimeText: String { DateFmt.ymdhm.string(from: self) }

    var weekdayText: String {
        let idx = Calendar.current.component(.weekday, from: self)
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[(idx - 1 + 7) % 7]
    }

    func isSameDay(as other: Date) -> Bool {
        Calendar.current.isDate(self, inSameDayAs: other)
    }
}

enum DateFmt {
    static func make(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone.current
        f.dateFormat = format
        return f
    }

    static let md = make("M月d日")
    static let ymd = make("yyyy年M月d日")
    static let hm = make("HH:mm")
    static let ymdhm = make("yyyy年M月d日 HH:mm")
    static let monthTitle = make("yyyy年M月")
    static let fileStamp = make("yyyyMMdd_HHmm")
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    var nonEmpty: String? {
        let t = trimmed
        return t.isEmpty ? nil : t
    }
}

