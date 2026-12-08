import Foundation

enum LocalAssistant {

    @MainActor
    static func answer(_ question: String, store: AppStore) -> String {
        let q = question.trimmed
        let lower = q.lowercased()

        if lower.contains("总结") || lower.contains("汇总") || lower.contains("周报") {
            return ExportService.summaryText(store: store)
        }

        if lower.contains("逾期") || lower.contains("超期") || lower.contains("过期") {
            let tasks = store.overdueTasks
            guard !tasks.isEmpty else { return "当前没有逾期任务，继续保持。" }
            var lines = ["当前有 \(tasks.count) 项逾期任务："]
            for task in tasks.prefix(8) {
                var line = "· \(task.title)"
                if let due = task.dueDate { line += "（原截止 \(due.shortDate)）" }
                if let company = store.company(task.companyID) { line += "｜\(company.name)" }
                lines.append(line)
            }
            if tasks.count > 8 { lines.append("还有 \(tasks.count - 8) 项，可在日历或搜索中查看。") }
            return lines.joined(separator: "\n")
        }

        if lower.contains("客户") || lower.contains("跟进") {
            let companies = store.followUpCompanies()
            guard !companies.isEmpty else { return "当前没有标记为需要跟进的客户。" }
            var lines = ["有 \(companies.count) 个客户建议跟进："]
            for company in companies.prefix(6) {
                let open = store.tasks(of: company.id, includeClosed: false).count
                let last = store.data.communications.filter { $0.companyID == company.id }.map { $0.at }.max()
                var line = "· \(company.name)：未完成 \(open) 项"
                line += last.map { "，最近沟通 \($0.shortDate)" } ?? "，暂无沟通记录"
                lines.append(line)
            }
            return lines.joined(separator: "\n")
        }

        if lower.contains("设备") || lower.contains("维修") || lower.contains("故障") || lower.contains("ups") {
            let devices = store.data.devices
            if devices.isEmpty { return "还没有设备档案，可在「档案 > 设备档案」中录入 UPS 型号与序列号。" }
            let abnormal = devices.filter { $0.status == .fault || $0.status == .warning || $0.status == .repairing }
            var lines = ["设备共 \(devices.count) 台，异常 \(abnormal.count) 台，维修记录 \(store.data.maintenanceRecords.count) 条。"]
            for device in abnormal.prefix(6) {
                lines.append("· \(device.brand) \(device.model)（SN \(device.serialNumber)）：\(device.status.label)")
            }
            if abnormal.isEmpty {
                lines.append("当前设备状态均正常。")
            }
            return lines.joined(separator: "\n")
        }

        if lower.contains("项目") {
            let projects = store.data.projects.filter { $0.status == .active }
            guard !projects.isEmpty else { return "当前没有进行中的项目。" }
            var lines = ["进行中的项目 \(projects.count) 个："]
            for project in projects.prefix(6) {
                let tasks = store.tasks(of: project.id)
                let done = tasks.filter { $0.status == .completed }.count
                lines.append("· \(project.name)（\(project.stage.label)）：\(done)/\(tasks.count) 项已完成")
            }
            return lines.joined(separator: "\n")
        }

        if lower.contains("本周") || lower.contains("这周") || lower.contains("完成") {
            let weekStart = Date().dayStart.addingDays(-6)
            let done = store.data.tasks.filter { ($0.completedAt ?? .distantPast) >= weekStart }
            let created = store.data.tasks.filter { $0.createdAt >= weekStart }
            var lines = ["本周完成 \(done.count) 项，新增 \(created.count) 项，未完成 \(store.openTasks.count) 项。"]
            for task in done.prefix(5) {
                lines.append("· 已完成：\(task.title)")
            }
            return lines.joined(separator: "\n")
        }

        if lower.contains("今天") || lower.contains("今日") || lower.contains("还有") || lower.contains("没做") {
            let open = store.openTasks
            let today = store.tasks(on: Date()).filter { $0.isOpen }
            let overdue = store.overdueTasks
            var lines: [String] = []
            if today.isEmpty && overdue.isEmpty {
                return "今天没有待处理任务，当前共 \(open.count) 项未完成，可提前安排后续工作。"
            }
            if !overdue.isEmpty {
                lines.append("逾期 \(overdue.count) 项：")
                for task in overdue.prefix(4) {
                    lines.append("· \(task.title)（截止 \(task.dueDate?.shortDate ?? "未设置")）")
                }
            }
            if !today.isEmpty {
                lines.append("今天安排 \(today.count) 项：")
                for task in today.prefix(5) {
                    var line = "· \(task.title)"
                    if let company = store.company(task.companyID) { line += "｜\(company.name)" }
                    lines.append(line)
                }
            }
            return lines.joined(separator: "\n")
        }

        if lower.contains("延期") || lower.contains("推迟") {
            let postponed = store.data.tasks.filter { $0.status == .postponed || $0.postponements.count > 0 }
            guard !postponed.isEmpty else { return "当前没有延期记录。" }
            var lines = ["有 \(postponed.count) 项任务被延期："]
            for task in postponed.prefix(6) {
                lines.append("· \(task.title)（延期 \(task.postponements.count) 次，当前截止 \(task.dueDate?.shortDate ?? "未设置")）")
            }
            return lines.joined(separator: "\n")
        }

        // 关键词检索兜底
        let search = store.searchTasks(q)
        if !search.isEmpty {
            var lines = ["找到 \(search.count) 条相关任务："]
            for task in search.prefix(6) {
                lines.append("· \(task.title)（\(task.status.label)）")
            }
            return lines.joined(separator: "\n")
        }

        return "可以问我：今天还有哪些事没做、哪些客户需要跟进、本周逾期任务、设备故障情况、项目进度，或直接说“生成本周总结”。"
    }
}
