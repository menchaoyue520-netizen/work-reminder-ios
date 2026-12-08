import Foundation
import UIKit
import Vision

enum WeChatDigestService {

    // MARK: OCR

    static func recognizeText(in image: UIImage) async -> String {
        guard let cgImage = image.cgImage else { return "" }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: "")
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
        }
    }

    // MARK: 解析

    static func suggestTitle(from ocr: String) -> String? {
        let lines = ocr.components(separatedBy: .newlines).map { $0.trimmed }.filter { !$0.isEmpty }
        for line in lines.prefix(6) {
            if line.count < 2 || line.count > 24 { continue }
            if line.contains(":") || line.contains("：") { continue }
            if line.range(of: #"\d{1,2}:\d{2}"#, options: .regularExpression) != nil { continue }
            if line.contains("微信") || line.contains("消息") { continue }
            return line
        }
        return nil
    }

    static func parse(ocr: String, fallback: Date) -> [WeChatMessage] {
        var messages: [WeChatMessage] = []
        var currentDate = fallback.dayStart
        for rawLine in ocr.components(separatedBy: .newlines) {
            let line = rawLine.trimmed
            if line.isEmpty { continue }
            if let date = dateFromLine(line, reference: fallback) {
                currentDate = date
                continue
            }
            if let message = messageFrom(line, date: currentDate) {
                messages.append(message)
            }
        }
        return messages
    }

    private static func dateFromLine(_ line: String, reference: Date) -> Date? {
        let calendar = Calendar.current
        let now = reference

        if line.contains("今天") || line.contains("昨天") || line.contains("前天") {
            var offset = 0
            if line.contains("昨天") { offset = -1 }
            if line.contains("前天") { offset = -2 }
            let day = now.dayStart.addingDays(offset)
            return applyTime(on: day, from: line) ?? day
        }

        if let match = firstMatch(#"(\d{4})年(\d{1,2})月(\d{1,2})日"#, in: line) {
            let year = Int(match[0]) ?? calendar.component(.year, from: now)
            let month = Int(match[1]) ?? 1
            let day = Int(match[2]) ?? 1
            var comps = DateComponents()
            comps.year = year; comps.month = month; comps.day = day
            let base = calendar.date(from: comps) ?? now.dayStart
            return applyTime(on: base, from: line) ?? base
        }

        if let match = firstMatch(#"(\d{1,2})月(\d{1,2})日"#, in: line) {
            let month = Int(match[0]) ?? 1
            let day = Int(match[1]) ?? 1
            var comps = DateComponents()
            comps.year = calendar.component(.year, from: now)
            comps.month = month; comps.day = day
            guard var base = calendar.date(from: comps) else { return nil }
            if base > now.addingDays(2) {
                comps.year = comps.year.map { $0 - 1 }
                base = calendar.date(from: comps) ?? base
            }
            return applyTime(on: base, from: line) ?? base
        }

        return nil
    }

    private static func applyTime(on day: Date, from line: String) -> Date? {
        guard let match = firstMatch(#"(\d{1,2}):(\d{2})"#, in: line) else { return nil }
        let hour = Int(match[0]) ?? 0
        let minute = Int(match[1]) ?? 0
        let isAfternoon = line.contains("下午") || line.contains("晚上")
        let adjustedHour = (isAfternoon && hour < 12) ? hour + 12 : hour
        return Calendar.current.date(bySettingHour: adjustedHour, minute: minute, second: 0, of: day)
    }

    private static func messageFrom(_ line: String, date: Date) -> WeChatMessage? {
        if line.hasPrefix("http") || line.hasPrefix("www.") { return nil }
        if line.count < 2 { return nil }
        if line.range(of: #"^(\d{1,2}:\d{2}|昨天|今天|前天)$"#, options: .regularExpression) != nil { return nil }

        if let match = firstMatch(#"^([^：:]{1,24})[：:]\s*(.+)$"#, in: line) {
            let sender = match[0].trimmed
            let text = match[1].trimmed
            if sender.range(of: #"\d{3,}"#, options: .regularExpression) != nil { return nil }
            return WeChatMessage(sender: sender, text: text, date: date)
        }
        return WeChatMessage(sender: "", text: line, date: date)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let result = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        guard result.numberOfRanges > 1 else { return [] }
        return (1..<result.numberOfRanges).compactMap { index in
            Range(result.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    // MARK: 摘要

    struct Summary {
        var summary: String
        var highlights: [String]
        var actionItems: [String]
        var participants: [String]
        var count: Int
    }

    static func summarize(messages: [WeChatMessage], title: String, start: Date, end: Date) -> Summary {
        let decisions = extract(messages, keywords: ["确认", "确定", "同意", "没问题", "已安排", "已发货", "已完成", "定了", "敲定", "可以"])
        let actions = extract(messages, keywords: ["需要", "请", "麻烦", "尽快", "安排", "回复", "跟进", "处理", "提供", "发送", "对接", "上门", "报价", "发货", "维修", "验收", "测试"])
        let risks = extract(messages, keywords: ["投诉", "异常", "故障", "报警", "延期", "催", "缺货", "涨价", "停机", "无法", "失败"])
        let topics = detectTopics(messages)
        let participants = Array(Set(messages.map { $0.sender.trimmed }.filter { !$0.isEmpty })).sorted()

        var summaryParts: [String] = []
        summaryParts.append("「\(title)」\(start.shortDate) 至 \(end.shortDate) 共 \(messages.count) 条消息")
        if !participants.isEmpty {
            summaryParts.append("参与人：\(participants.prefix(6).joined(separator: "、"))")
        }
        if !topics.isEmpty {
            summaryParts.append("主要话题：\(topics.joined(separator: "、"))")
        }
        summaryParts.append("确认事项 \(decisions.count) 项，待办 \(actions.count) 项，风险 \(risks.count) 项")

        var highlights = decisions
        if highlights.isEmpty {
            highlights = messages
                .map { $0.text.trimmed }
                .filter { $0.count >= 8 }
                .prefix(4)
                .map { $0 }
        }

        var items = actions
        for risk in risks where !items.contains(risk) {
            items.append("【风险】\(risk)")
        }

        return Summary(summary: summaryParts.joined(separator: "；") + "。",
                       highlights: Array(highlights.prefix(6)),
                       actionItems: Array(items.prefix(8)),
                       participants: participants,
                       count: messages.count)
    }

    private static func detectTopics(_ messages: [WeChatMessage]) -> [String] {
        let dictionary: [(String, [String])] = [
            ("发货物流", ["发货", "物流", "快递", "到货"]),
            ("报价合同", ["报价", "合同", "价格", "付款", "发票", "回款"]),
            ("设备故障", ["故障", "报警", "异常", "维修", "更换"]),
            ("项目进度", ["项目", "进度", "验收", "交付", "施工", "调试"]),
            ("电池维保", ["电池", "续航", "充放电", "维保", "巡检"]),
            ("售后培训", ["培训", "售后", "指导", "操作"]),
            ("订单需求", ["订单", "需求", "采购", "备货"])
        ]
        var results: [String] = []
        for (topic, keys) in dictionary {
            let hit = messages.contains { message in keys.contains { message.text.contains($0) } }
            if hit { results.append(topic) }
        }
        return results
    }

    private static func extract(_ messages: [WeChatMessage], keywords: [String]) -> [String] {
        var results: [String] = []
        for message in messages {
            let sentences = message.text
                .components(separatedBy: CharacterSet(charactersIn: "。！？!?；;\n"))
                .map { $0.trimmed }
                .filter { $0.count >= 4 }
            for sentence in sentences {
                guard keywords.contains(where: { sentence.contains($0) }) else { continue }
                let clipped = String(sentence.prefix(80))
                if !results.contains(where: { $0.hasPrefix(String(clipped.prefix(18))) }) {
                    results.append(clipped)
                }
            }
        }
        return results
    }
}
