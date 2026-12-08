import Foundation
import UIKit
import CryptoKit

// MARK: - 导出服务

struct PDFSection {
    var title: String
    var lines: [String]
}

enum ExportService {

    static func exportDirectory() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("WorkReminderExports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func write(text: String, fileName: String) -> URL? {
        let url = exportDirectory().appendingPathComponent(fileName)
        do {
            try text.data(using: .utf8)?.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: CSV

    static func csvEscape(_ value: String) -> String {
        let v = value.replacingOccurrences(of: "\"", with: "\"\"")
        if v.contains(",") || v.contains("\"") || v.contains("\n") {
            return "\"\(v)\""
        }
        return v
    }

    static func csv(rows: [[String]]) -> String {
        let body = rows.map { $0.map(csvEscape).joined(separator: ",") }.joined(separator: "\r\n")
        return "\u{FEFF}" + body + "\r\n"
    }

    @MainActor
    static func tasksCSV(_ tasks: [TaskItem], store: AppStore) -> String {
        var rows: [[String]] = [[
            "任务标题", "状态", "优先级", "客户", "联系人", "项目", "设备型号", "创建时间",
            "计划提醒", "截止日期", "完成时间", "延期次数", "提醒开关", "备注"
        ]]
        for task in tasks.sorted(by: { $0.createdAt > $1.createdAt }) {
            rows.append([
                task.title,
                task.status.label,
                task.priority.label,
                store.company(task.companyID)?.name ?? "",
                store.contact(task.contactID)?.name ?? "",
                store.project(task.projectID)?.name ?? "",
                store.device(task.deviceID)?.model ?? "",
                task.createdAt.dateTimeText,
                task.remindStart?.dateTimeText ?? "",
                task.dueDate?.dateTimeText ?? "",
                task.completedAt?.dateTimeText ?? "",
                "\(task.postponements.count)",
                task.remindEnabled ? "开启" : "关闭",
                task.detail
            ])
        }
        return csv(rows: rows)
    }

    @MainActor
    static func companiesCSV(_ companies: [Company], store: AppStore) -> String {
        var rows: [[String]] = [["公司名称", "行业", "客户类型", "地区", "地址", "联系人数", "未完成任务", "备注"]]
        for company in companies {
            let contacts = store.contacts(of: company.id)
            let open = store.tasks(of: company.id, includeClosed: false).count
            rows.append([
                company.name, company.industry, company.customerType, company.region, company.address,
                "\(contacts.count)", "\(open)", company.note
            ])
        }
        return csv(rows: rows)
    }

    @MainActor
    static func devicesCSV(_ devices: [Device], store: AppStore) -> String {
        var rows: [[String]] = [[
            "设备名称", "品牌", "型号", "额定功率", "序列号", "资产编号", "客户", "安装地点", "机房/网点",
            "投运日期", "电池配置", "质保到期", "运行状态", "维修记录数"
        ]]
        for device in devices {
            let battery = [device.batteryBrand, device.batteryModel, "\(device.batteryCount)只", device.batteryCapacity]
                .filter { !$0.isEmpty }.joined(separator: " ")
            rows.append([
                device.name, device.brand, device.model, device.ratedPower, device.serialNumber,
                device.assetNumber, store.company(device.companyID)?.name ?? "", device.location, device.room,
                device.commissionDate?.fullDate ?? "", battery, device.warrantyEnd?.fullDate ?? "",
                device.status.label, "\(store.records(of: device.id).count)"
            ])
        }
        return csv(rows: rows)
    }

    @MainActor
    static func recordsCSV(_ records: [MaintenanceRecord], store: AppStore) -> String {
        var rows: [[String]] = [["日期", "类型", "设备型号", "序列号", "客户", "故障现象", "处理过程", "更换配件", "处理结果", "测试数据", "处理人"]]
        for record in records.sorted(by: { $0.date > $1.date }) {
            let device = store.device(record.deviceID)
            rows.append([
                record.date.fullDate, record.type, device?.model ?? "", device?.serialNumber ?? "",
                store.company(device?.companyID)?.name ?? "", record.phenomenon, record.process,
                record.parts, record.result, record.testData, record.technician
            ])
        }
        return csv(rows: rows)
    }

    @MainActor
    static func projectsCSV(_ projects: [Project], store: AppStore) -> String {
        var rows: [[String]] = [["项目名称", "客户", "负责人", "阶段", "状态", "开始日期", "计划结束", "任务总数", "已完成", "未完成", "逾期"]]
        for project in projects {
            let tasks = store.tasks(of: project.id)
            let done = tasks.filter { $0.status == .completed }.count
            let open = tasks.filter { $0.isOpen }.count
            let overdue = tasks.filter { $0.isOverdue }.count
            rows.append([
                project.name, store.company(project.companyID)?.name ?? "", project.owner,
                project.stage.label, project.status.label,
                project.startDate?.fullDate ?? "", project.endDate?.fullDate ?? "",
                "\(tasks.count)", "\(done)", "\(open)", "\(overdue)"
            ])
        }
        return csv(rows: rows)
    }

    // MARK: PDF

    static func makePDF(title: String, subtitle: String, sections: [PDFSection], fileName: String) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 44
        let contentWidth = pageRect.width - margin * 2
        let bottom = pageRect.height - 48

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title,
            kCGPDFContextCreator as String: "智能工作提醒"
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)

        let data = renderer.pdfData { context in
            var y: CGFloat = 0

            func beginPage() {
                context.beginPage()
                y = margin
            }

            func ensure(_ needed: CGFloat) {
                if y + needed > bottom { beginPage() }
            }

            func drawText(_ text: String, font: UIFont, color: UIColor, x: CGFloat, width: CGFloat, lineSpacing: CGFloat = 2) {
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let rect = (text as NSString).boundingRect(
                    with: CGSize(width: width, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs,
                    context: nil
                )
                ensure(rect.height + lineSpacing + 2)
                (text as NSString).draw(
                    with: CGRect(x: x, y: y, width: width, height: rect.height + 2),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs,
                    context: nil
                )
                y += rect.height + lineSpacing + 2
            }

            beginPage()

            // 顶部色条
            UIColor(red: 0.11, green: 0.42, blue: 0.93, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: margin, y: y, width: contentWidth, height: 5), cornerRadius: 2.5).fill()
            y += 18

            drawText(title, font: .boldSystemFont(ofSize: 22), color: .label, x: margin, width: contentWidth)
            drawText(subtitle, font: .systemFont(ofSize: 11), color: .secondaryLabel, x: margin, width: contentWidth, lineSpacing: 4)
            y += 10

            for section in sections {
                ensure(70)
                UIColor(red: 0.11, green: 0.42, blue: 0.93, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: margin, y: y + 6, width: 3, height: 14), cornerRadius: 1.5).fill()
                drawText(section.title, font: .boldSystemFont(ofSize: 14), color: .label,
                         x: margin + 10, width: contentWidth - 10, lineSpacing: 6)
                for line in section.lines {
                    drawText(line, font: .systemFont(ofSize: 11), color: UIColor.label,
                             x: margin + 10, width: contentWidth - 10, lineSpacing: 1)
                }
                y += 10
            }

            // 页脚
            let footer = "由「智能工作提醒」生成 · \(Date().dateTimeText)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 8),
                .foregroundColor: UIColor.secondaryLabel
            ]
            let footerRect = CGRect(x: margin, y: pageRect.height - 34, width: contentWidth, height: 12)
            (footer as NSString).draw(in: footerRect, withAttributes: attrs)
        }

        let url = exportDirectory().appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: 工作总结

    @MainActor
    static func weeklySummarySections(store: AppStore) -> [PDFSection] {
        let now = Date()
        let start = now.dayStart.addingDays(-6)
        let tasks = store.data.tasks
        let done = tasks.filter { ($0.completedAt ?? .distantPast) >= start && ($0.completedAt ?? .distantPast) <= now }
        let open = tasks.filter { $0.isOpen }
        let overdue = open.filter { $0.isOverdue }
        let created = tasks.filter { $0.createdAt >= start }

        var sections: [PDFSection] = []

        sections.append(PDFSection(title: "一、本周完成（\(done.count) 项）", lines: done.isEmpty ? ["本周暂未确认完成的任务。"] : done.map {
            "· \($0.title)（完成于 \(($0.completedAt ?? now).shortDate)）"
        }))

        sections.append(PDFSection(title: "二、本周新增（\(created.count) 项）", lines: created.isEmpty ? ["本周暂无新增任务。"] : created.map {
            "· \($0.title)（创建于 \($0.createdAt.shortDate)）"
        }))

        sections.append(PDFSection(title: "三、未完成 / 需跟进（\(open.count) 项）", lines: open.isEmpty ? ["当前无未完成任务。"] : open.prefix(20).map {
            var line = "· \($0.title)"
            if let due = $0.dueDate { line += "（截止 \(due.shortDate)）" }
            if $0.isOverdue { line += "【已逾期】" }
            if let company = store.company($0.companyID) { line += "｜\(company.name)" }
            return line
        }))

        sections.append(PDFSection(title: "四、逾期提醒（\(overdue.count) 项）", lines: overdue.isEmpty ? ["暂无逾期任务。"] : overdue.map {
            "· \($0.title)（原截止 \($0.dueDate?.shortDate ?? "未设置")）"
        }))

        let companies = store.followUpCompanies().prefix(8)
        sections.append(PDFSection(title: "五、重点客户跟进", lines: companies.isEmpty ? ["暂无需要跟进的客户。"] : companies.map { company in
            let openCount = store.tasks(of: company.id, includeClosed: false).count
            let lastContact = store.data.communications.filter { $0.companyID == company.id }.map { $0.at }.max()
            var line = "· \(company.name)：未完成任务 \(openCount) 项"
            line += lastContact.map { "，最近沟通 \($0.shortDate)" } ?? "，暂无沟通记录"
            return line
        }))

        let projects = store.data.projects.filter { $0.status == .active }.prefix(8)
        sections.append(PDFSection(title: "六、进行中的项目", lines: projects.isEmpty ? ["暂无进行中的项目。"] : projects.map { project in
            let tasks = store.tasks(of: project.id)
            let doneCount = tasks.filter { $0.status == .completed }.count
            return "· \(project.name)（\(project.stage.label)）：\(doneCount)/\(tasks.count) 项任务完成"
        }))

        return sections
    }

    @MainActor
    static func summaryText(store: AppStore) -> String {
        let sections = weeklySummarySections(store: store)
        let head = "本周工作总结（\(Date().dayStart.addingDays(-6).shortDate) - \(Date().shortDate)）\n\n"
        let body = sections.map { section in
            section.title + "\n" + section.lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
        return head + body
    }
}

// MARK: - 备份服务

struct BackupPayload: Codable {
    var app: String = "WorkReminder"
    var version: Int = 1
    var exportedAt: Date = Date()
    var data: AppData
    var files: [String: Data] = [:]
}

private struct BackupEnvelope: Codable {
    var magic: String
    var salt: Data
    var box: Data
}

enum BackupService {

    @MainActor
    static func export(store: AppStore, password: String?) -> URL? {
        var payload = BackupPayload(data: store.data)
        payload.exportedAt = Date()
        for attachment in store.data.attachments {
            let url = store.attachmentURL(attachment)
            if let fileData = try? Data(contentsOf: url) {
                payload.files[attachment.storedName] = fileData
            }
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard var raw = try? encoder.encode(payload) else { return nil }

        if let password, !password.isEmpty {
            guard let encrypted = encrypt(raw, password: password) else { return nil }
            raw = encrypted
        }

        let stamp = DateFmt.fileStamp.string(from: Date())
        let ext = (password?.isEmpty == false) ? "wrbackup" : "wrbackup.json"
        let url = ExportService.exportDirectory().appendingPathComponent("智能工作提醒备份_\(stamp).\(ext)")
        do {
            try raw.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    static func decryptIfNeeded(_ raw: Data, password: String?) throws -> Data {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if (try? decoder.decode(BackupEnvelope.self, from: raw)) != nil {
            guard let password, !password.isEmpty else { throw BackupError.needPassword }
            guard let decrypted = decrypt(raw, password: password) else { throw BackupError.wrongPassword }
            return decrypted
        }
        return raw
    }

    @MainActor
    static func restore(from url: URL, password: String?, store: AppStore) throws -> (tasks: Int, companies: Int, devices: Int, files: Int) {
        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }

        let raw = try Data(contentsOf: url)
        let plain = try decryptIfNeeded(raw, password: password)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(BackupPayload.self, from: plain)

        var restoredFiles = 0
        for (name, fileData) in payload.files {
            let target = store.attachmentsDirectory.appendingPathComponent(name)
            do {
                try fileData.write(to: target, options: .atomic)
                restoredFiles += 1
            } catch {
                continue
            }
        }

        store.replaceAll(with: payload.data)
        return (payload.data.tasks.count, payload.data.companies.count, payload.data.devices.count, restoredFiles)
    }

    private static func encrypt(_ data: Data, password: String) -> Data? {
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        var material = Data(password.utf8)
        material.append(salt)
        let key = SymmetricKey(data: SHA256.hash(data: material))
        guard let sealed = try? AES.GCM.seal(data, using: key), let combined = sealed.combined else { return nil }
        let envelope = BackupEnvelope(magic: "WR-ENC-1", salt: salt, box: combined)
        let encoder = JSONEncoder()
        return try? encoder.encode(envelope)
    }

    private static func decrypt(_ data: Data, password: String) -> Data? {
        let decoder = JSONDecoder()
        guard let envelope = try? decoder.decode(BackupEnvelope.self, from: data), envelope.magic == "WR-ENC-1" else {
            return nil
        }
        var material = Data(password.utf8)
        material.append(envelope.salt)
        let key = SymmetricKey(data: SHA256.hash(data: material))
        guard let box = try? AES.GCM.SealedBox(combined: envelope.box) else { return nil }
        return try? AES.GCM.open(box, using: key)
    }
}

enum BackupError: LocalizedError {
    case needPassword
    case wrongPassword

    var errorDescription: String? {
        switch self {
        case .needPassword: return "该备份已加密，请输入导出时设置的密码"
        case .wrongPassword: return "密码不正确，无法解密备份"
        }
    }
}

