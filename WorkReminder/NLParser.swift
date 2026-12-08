import Foundation

struct ParsedTask {
    var title: String = ""
    var note: String = ""
    var remindDate: Date?
    var dueDate: Date?
    var priority: Priority = .normal
    var companyID: UUID?
    var contactID: UUID?
    var deviceID: UUID?
    var companyName: String?
    var contactName: String?
    var contactPhone: String?
    var deviceModel: String?
    var sourceText: String = ""
    var matchedAnyDate: Bool = false
}

enum NLParser {

    // MARK: 入口

    static func parse(_ text: String,
                      now: Date = Date(),
                      companies: [Company] = [],
                      contacts: [Contact] = [],
                      devices: [Device] = []) -> ParsedTask {
        var result = ParsedTask()
        let raw = text.trimmed
        result.sourceText = raw
        guard !raw.isEmpty else { return result }

        var working = raw
        let cal = calendar()

        // 1. 扫描日期
        let hits = dateHits(in: raw, now: now, calendar: cal)
        var actionHit: DateHit?
        var deadlineHit: DateHit?
        for hit in hits.sorted(by: { $0.range.location < $1.range.location }) {
            let deadline = isDeadline(hit, in: raw)
            if deadline {
                if deadlineHit == nil { deadlineHit = hit }
            } else if actionHit == nil {
                actionHit = hit
            }
        }
        result.matchedAnyDate = actionHit != nil || deadlineHit != nil

        // 2. 时间
        let timeHit = firstTime(in: raw, calendar: cal)

        // 3. 组合提醒时间
        if let act = actionHit {
            var comps = cal.dateComponents([.year, .month, .day], from: act.day)
            if let t = timeHit {
                comps.hour = t.hour
                comps.minute = t.minute
            } else {
                comps.hour = defaultHour(for: timeHit?.period)
                comps.minute = 0
            }
            var date = cal.date(from: comps) ?? act.day
            if act.range.location == NSNotFound { date = act.day }
            result.remindDate = date
            result.dueDate = endOfDay(act.day, calendar: cal)
            working = working.replacingOccurrences(of: act.token, with: " ")
        } else if let t = timeHit, t.hour >= 0 {
            var comps = cal.dateComponents([.year, .month, .day], from: now)
            comps.hour = t.hour
            comps.minute = t.minute
            var date = cal.date(from: comps) ?? now
            if date < now { date = date.addingDays(1) }
            result.remindDate = date
            result.dueDate = endOfDay(date, calendar: cal)
        }

        // 4. 截止日期覆盖
        if let deadline = deadlineHit {
            var comps = cal.dateComponents([.year, .month, .day], from: deadline.day)
            if let t = timeHit, !actionHit.isSameToken(deadline) {
                comps.hour = t.hour
                comps.minute = t.minute
            } else {
                comps.hour = 18
                comps.minute = 0
            }
            result.dueDate = cal.date(from: comps) ?? deadline.day
            if result.remindDate == nil {
                result.remindDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: deadline.day)
            }
            working = working.replacingOccurrences(of: deadline.token, with: " ")
        }

        // 5. 时间词从标题中去除
        if let t = timeHit {
            working = working.replacingOccurrences(of: t.token, with: " ")
        }

        // 6. 客户 / 联系人 / 设备
        if let existing = bestCompany(in: raw, companies: companies) {
            result.companyID = existing.id
            result.companyName = existing.name
        } else if let name = extractCompanyName(from: raw) {
            result.companyName = name
        }

        if let existing = bestContact(in: raw, contacts: contacts) {
            result.contactID = existing.id
            result.contactName = existing.name
            if !existing.phone.isEmpty {
                result.contactPhone = existing.phone
            } else if let phone = phoneHit(in: raw)?.value {
                result.contactPhone = phone
            }
        } else if let name = extractContactName(from: raw) {
            result.contactName = name
        }

        if let hit = phoneHit(in: raw) {
            if result.contactPhone == nil { result.contactPhone = hit.value }
            working = working.replacingOccurrences(of: hit.token, with: " ")
        }

        if let existing = bestDevice(in: raw, devices: devices) {
            result.deviceID = existing.id
            result.deviceModel = existing.model.isEmpty ? existing.name : existing.model
        } else if let model = extractDeviceModel(from: raw) {
            result.deviceModel = model
        }

        // 7. 优先级
        result.priority = inferPriority(raw, due: result.dueDate, now: now)

        // 8. 标题与备注
        let cleaned = cleanup(working)
        let (title, note) = buildTitleAndNote(from: cleaned, fallback: raw)
        result.title = title
        result.note = note

        return result
    }

    // MARK: 日期扫描

    struct DateHit {
        var range: NSRange
        var day: Date
        var token: String
    }

    private static func dateHits(in text: String, now: Date, calendar cal: Calendar) -> [DateHit] {
        var hits: [DateHit] = []
        let ns = text as NSString

        func add(_ pattern: String, _ resolver: (String, NSTextCheckingResult) -> Date?) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for m in matches {
                let token = ns.substring(with: m.range)
                if let day = resolver(token, m) {
                    hits.append(DateHit(range: m.range, day: day, token: token))
                }
            }
        }

        add("大后天|后天|明天|明日|今天|今日") { token, _ in
            let offset: Int
            if token.contains("大后") { offset = 3 }
            else if token.contains("后") { offset = 2 }
            else if token.contains("明") { offset = 1 }
            else { offset = 0 }
            return cal.startOfDay(for: now).addingDays(offset)
        }

        add("(下下|下|本|这)?(?:周|星期|礼拜)([一二三四五六日天])") { token, m in
            let prefixRange = m.range(at: 1)
            let prefix = prefixRange.location == NSNotFound ? "" : ns.substring(with: prefixRange)
            let dayChar = ns.substring(with: m.range(at: 2))
            guard let offset = weekdayOffset(dayChar) else { return nil }
            let weekStart = startOfWeek(for: now, calendar: cal)
            if prefix == "下" { return weekStart.addingDays(7 + offset) }
            if prefix == "下下" { return weekStart.addingDays(14 + offset) }
            if prefix == "本" || prefix == "这" { return weekStart.addingDays(offset) }
            let today = cal.startOfDay(for: now)
            var diff = offset - weekdayOffsetFromMonday(today, calendar: cal)
            if diff < 0 { diff += 7 }
            return today.addingDays(diff)
        }

        add("(?:下|本|这)?个?月(\\d{1,2}|[一二三四五六七八九十]{1,3})[号日]") { _, m in
            let dayStr = ns.substring(with: m.range(at: 1))
            guard let day = chineseNumber(dayStr), day >= 1, day <= 31 else { return nil }
            var comps = cal.dateComponents([.year, .month], from: now)
            comps.day = day
            return cal.date(from: comps)
        }

        add("(\\d{1,2})月(\\d{1,2})[日号]") { _, m in
            let monthStr = ns.substring(with: m.range(at: 1))
            let dayStr = ns.substring(with: m.range(at: 2))
            guard let month = Int(monthStr), let day = Int(dayStr) else { return nil }
            var comps = cal.dateComponents([.year], from: now)
            comps.month = month
            comps.day = day
            guard let date = cal.date(from: comps) else { return nil }
            if date < cal.startOfDay(for: now).addingDays(-1) {
                return cal.date(byAdding: .year, value: 1, to: date)
            }
            return date
        }

        add("(\\d{1,2})天(?:后|以后|之后)") { _, m in
            guard let days = Int(ns.substring(with: m.range(at: 1))) else { return nil }
            return cal.startOfDay(for: now).addingDays(days)
        }

        add("月底|月末") { _, _ in
            var comps = cal.dateComponents([.year, .month], from: now)
            comps.day = 1
            guard let first = cal.date(from: comps),
                  let range = cal.range(of: .day, in: .month, for: first) else { return nil }
            comps.day = range.count
            return cal.date(from: comps)
        }

        add("月初") { _, _ in
            var comps = cal.dateComponents([.year, .month], from: now)
            comps.day = 1
            return cal.date(from: comps)
        }

        add("周末") { _, _ in
            let weekStart = startOfWeek(for: now, calendar: cal)
            return weekStart.addingDays(5)
        }

        add("下周|下星期") { _, _ in
            startOfWeek(for: now, calendar: cal).addingDays(7)
        }

        // 去重：同一位置只保留一个
        var seen: [Int] = []
        var unique: [DateHit] = []
        for hit in hits.sorted(by: { $0.range.length > $1.range.length }) {
            if seen.contains(hit.range.location) { continue }
            seen.append(hit.range.location)
            unique.append(hit)
        }
        return unique
    }

    private static func isDeadline(_ hit: DateHit, in text: String) -> Bool {
        let ns = text as NSString
        let afterStart = hit.range.location + hit.range.length
        let afterLen = min(6, ns.length - afterStart)
        if afterLen > 0 {
            let after = ns.substring(with: NSRange(location: afterStart, length: afterLen))
            if after.contains("之前") || after.contains("以前") || after.hasPrefix("前") ||
                after.contains("截止") || after.contains("为止") { return true }
        }
        let beforeStart = max(0, hit.range.location - 4)
        let beforeLen = hit.range.location - beforeStart
        if beforeLen > 0 {
            let before = ns.substring(with: NSRange(location: beforeStart, length: beforeLen))
            if before.contains("截止") || before.contains("最晚") || before.contains("务必") { return true }
        }
        return false
    }

    // MARK: 时间扫描

    struct TimeHit {
        var hour: Int
        var minute: Int
        var period: String?
        var token: String
    }

    private static func firstTime(in text: String, calendar cal: Calendar) -> TimeHit? {
        let patterns = [
            "(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|夜里|晚间)?\\s*(\\d{1,2}|[一二三四五六七八九十]{1,3})\\s*[点時时:：]\\s*(半|\\d{1,2}\\s*分?)?",
            "(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|夜里|晚间)\\s*(?=联系|沟通|开会|到|去|处理|拜访)"
        ]
        let ns = text as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            guard let m = matches.first else { continue }
            let token = ns.substring(with: m.range)
            var period: String?
            if m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound {
                period = ns.substring(with: m.range(at: 1))
            }
            var hour: Int
            var minute = 0
            if m.numberOfRanges > 2, m.range(at: 2).location != NSNotFound {
                let hourStr = ns.substring(with: m.range(at: 2))
                guard let h = chineseNumber(hourStr) else { continue }
                hour = h
            } else {
                hour = defaultHour(for: period)
            }
            if m.numberOfRanges > 3, m.range(at: 3).location != NSNotFound {
                let minuteStr = ns.substring(with: m.range(at: 3)).replacingOccurrences(of: "分", with: "").trimmed
                if minuteStr == "半" { minute = 30 }
                else if let mm = Int(minuteStr) { minute = mm }
            }
            hour = adjustHour(hour, period: period)
            guard hour >= 0 && hour < 24 else { continue }
            return TimeHit(hour: hour, minute: minute, period: period, token: token)
        }
        return nil
    }

    private static func adjustHour(_ hour: Int, period: String?) -> Int {
        guard let period else { return hour }
        switch period {
        case "下午", "傍晚":
            return hour < 12 ? hour + 12 : hour
        case "晚上", "夜里", "晚间":
            if hour == 12 { return 0 }
            return hour < 12 ? hour + 12 : hour
        case "中午":
            return hour < 11 ? hour + 12 : hour
        case "凌晨":
            return hour == 12 ? 0 : hour
        default:
            return hour
        }
    }

    private static func defaultHour(for period: String?) -> Int {
        switch period {
        case "凌晨": return 6
        case "早上", "早晨": return 8
        case "上午": return 9
        case "中午": return 12
        case "下午": return 15
        case "傍晚": return 18
        case "晚上", "夜里", "晚间": return 20
        default: return 9
        }
    }

    // MARK: 客户 / 联系人 / 设备

    private static func bestCompany(in text: String, companies: [Company]) -> Company? {
        companies
            .filter { !$0.name.isEmpty && text.contains($0.name) }
            .max { $0.name.count < $1.name.count }
    }

    private static func bestContact(in text: String, contacts: [Contact]) -> Contact? {
        contacts
            .filter { !$0.name.isEmpty && text.contains($0.name) }
            .max { $0.name.count < $1.name.count }
    }

    private static func bestDevice(in text: String, devices: [Device]) -> Device? {
        let upper = text.uppercased()
        return devices.first { device in
            if !device.serialNumber.isEmpty && upper.contains(device.serialNumber.uppercased()) { return true }
            if !device.model.isEmpty && upper.contains(device.model.uppercased()) { return true }
            return false
        }
    }

    private static func extractCompanyName(from text: String) -> String? {
        let pattern = "([\\u4e00-\\u9fa5]{2,12}(?:公司|集团|移动|联通|电信|银行|医院|学校|大学|学院|中心|分局|局|厂|店|商场|酒店|大厦|园区))"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard let first = matches.first else { return nil }
        return ns.substring(with: first.range(at: 1))
    }

    private struct PhoneHit {
        var token: String
        var value: String
    }

    private static func phoneHit(in text: String) -> PhoneHit? {
        let patterns = [
            "(?:\\+?86[\\s-]?)?1[3-9]\\d{9}",
            "0\\d{2,3}[-\\s]?\\d{7,8}"
        ]
        let ns = text as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for match in matches {
                let token = ns.substring(with: match.range)
                var digits = token.filter { $0.isNumber }
                if digits.count == 13, digits.hasPrefix("86") {
                    digits.removeFirst(2)
                }
                if digits.count >= 7 {
                    return PhoneHit(token: token, value: digits)
                }
            }
        }
        return nil
    }

    private static func extractContactName(from text: String) -> String? {
        let pattern = "([\\u4e00-\\u9fa5]{1,2})(经理|主任|主管|部长|总监|站长|工程师|老师|师傅)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard let first = matches.first else { return nil }
        let surname = ns.substring(with: first.range(at: 1))
        let title = ns.substring(with: first.range(at: 2))
        let blocked = ["负责", "客户", "项目", "公司", "请", "让", "找", "与", "和"]
        if blocked.contains(surname) { return nil }
        return surname + title
    }

    private static func extractDeviceModel(from text: String) -> String? {
        let pattern = "(?<![A-Za-z])([A-Za-z]{2,}[0-9]{2,}[A-Za-z0-9\\-]*)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard let first = matches.first else { return nil }
        let model = ns.substring(with: first.range(at: 1)).uppercased()
        let ignored = ["UPS", "IOS", "APP", "VIP", "ID", "OK"]
        if ignored.contains(model) { return nil }
        return model
    }

    // MARK: 优先级 / 标题

    private static func inferPriority(_ text: String, due: Date?, now: Date) -> Priority {
        let urgentWords = ["紧急", "加急", "马上", "立刻", "立即", "务必", "十万火急", "尽快"]
        if urgentWords.contains(where: { text.contains($0) }) { return .urgent }
        let highWords = ["重要", "关键", "优先", "今天必须", "今天之内"]
        if highWords.contains(where: { text.contains($0) }) { return .high }
        if let due {
            let hours = due.timeIntervalSince(now) / 3600
            if hours >= 0 && hours <= 24 { return .high }
        }
        if text.contains("不急") || text.contains("有空") || text.contains("闲了") { return .low }
        return .normal
    }

    private static func cleanup(_ text: String) -> String {
        var result = text
        let fillers = ["别忘了", "记得", "帮我", "帮忙", "提醒我", "记得要", "需要", "要去", "安排一下", "一下"]
        for filler in fillers {
            result = result.replacingOccurrences(of: filler, with: " ")
        }
        result = result.replacingOccurrences(of: "，之前", with: " ")
        result = result.replacingOccurrences(of: "之前", with: " ")
        result = result.replacingOccurrences(of: "以前", with: " ")
        result = result.replacingOccurrences(of: "截止", with: " ")
        result = result.replacingOccurrences(of: "最晚", with: " ")
        // 压缩空白与多余标点
        while result.contains("  ") { result = result.replacingOccurrences(of: "  ", with: " ") }
        result = result.trimmed
        while let first = result.first, " ，,。；;：:、".contains(first) {
            result.removeFirst()
        }
        return result
    }

    private static func buildTitleAndNote(from cleaned: String, fallback: String) -> (String, String) {
        let separators = CharacterSet(charactersIn: "，,。；;\n")
        let clauses = cleaned.components(separatedBy: separators)
            .map { $0.trimmed }
            .filter { !$0.isEmpty }

        guard !clauses.isEmpty else {
            let short = String(fallback.prefix(24))
            return (short, "")
        }

        var title = ""
        var used = 0
        for clause in clauses {
            if title.isEmpty {
                title = clause
            } else {
                if title.count >= 34 { break }
                title += "，" + clause
            }
            used += 1
            if title.count >= 18 { break }
        }
        if title.count > 40 {
            title = String(title.prefix(40))
        }
        let note = clauses.dropFirst(used).joined(separator: "；")
        return (title, note)
    }

    // MARK: 工具

    static func calendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "zh_CN")
        cal.timeZone = TimeZone.current
        cal.firstWeekday = 2
        return cal
    }

    private static func startOfWeek(for date: Date, calendar cal: Calendar) -> Date {
        let today = cal.startOfDay(for: date)
        let fromMonday = weekdayOffsetFromMonday(today, calendar: cal)
        return today.addingDays(-fromMonday)
    }

    private static func weekdayOffsetFromMonday(_ date: Date, calendar cal: Calendar) -> Int {
        let weekday = cal.component(.weekday, from: date) // 1 = Sunday
        return (weekday + 5) % 7 // Monday = 0 ... Sunday = 6
    }

    private static func weekdayOffset(_ text: String) -> Int? {
        switch text {
        case "一": return 0
        case "二": return 1
        case "三": return 2
        case "四": return 3
        case "五": return 4
        case "六": return 5
        case "日", "天": return 6
        default: return nil
        }
    }

    private static func endOfDay(_ day: Date, calendar cal: Calendar) -> Date {
        cal.date(bySettingHour: 23, minute: 59, second: 0, of: day) ?? day
    }

    static func chineseNumber(_ text: String) -> Int? {
        let t = text.trimmed
        if t.isEmpty { return nil }
        if let n = Int(t) { return n }
        let map: [Character: Int] = ["零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
                                     "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        if t == "十" { return 10 }
        if t.count == 1, let v = map[t.first!] { return v }
        if t.count == 2 {
            let first = t.first!
            let last = t.last!
            if first == "十", let v = map[last] { return 10 + v }
            if last == "十", let v = map[first] { return v * 10 }
        }
        if t.count == 3, t.first == "十" { return nil }
        return nil
    }
}

private extension Optional where Wrapped == NLParser.DateHit {
    func isSameToken(_ other: NLParser.DateHit) -> Bool {
        guard let self else { return false }
        return self.range.location == other.range.location && self.range.length == other.range.length
    }
}
