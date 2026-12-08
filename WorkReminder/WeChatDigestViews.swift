import SwiftUI
import PhotosUI
import UIKit

// MARK: - 微信纪要列表

struct WeChatDigestListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showCompose = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                introCard
                if store.weChatDigests.isEmpty {
                    EmptyStateView(icon: "text.bubble",
                                   title: "还没有微信纪要",
                                   message: "导入微信聊天截图或粘贴文字，自动筛选近一个月消息并生成摘要")
                } else {
                    ForEach(store.weChatDigests) { digest in
                        NavigationLink {
                            WeChatDigestDetailView(digestID: digest.id)
                        } label: {
                            digestRow(digest)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("微信纪要")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCompose = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showCompose) {
            NavigationStack { WeChatDigestComposeView() }
        }
    }

    private var introCard: some View {
        CardContainer(title: "AI 微信纪要", icon: "sparkles") {
            VStack(alignment: .leading, spacing: 6) {
                Text("选择微信聊天截图（最多 9 张）或粘贴聊天文字，App 在本机识别联系人/群、按日期筛选最近一个月消息，并单独生成一份摘要。")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                Text("受 iOS 沙盒限制，App 无法直接读取微信数据库，需由你导入截图或文字。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
    }

    private func digestRow(_ digest: WeChatDigest) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(digest.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(digest.messageCount) 条").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                }
                if let start = digest.rangeStart, let end = digest.rangeEnd {
                    Text("\(start.shortDate) - \(end.shortDate)")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
                Text(digest.summary)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(3)
                if !digest.actionItems.isEmpty {
                    Text("待办 \(digest.actionItems.count) 项 · \(digest.createdAt.shortDate)")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

// MARK: - 生成纪要

struct WeChatDigestComposeView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var rangeStart = Date().addingDays(-30)
    @State private var rangeEnd = Date()
    @State private var pickedItems: [PhotosPickerItem] = []
    @State private var pastedText = ""
    @State private var summary = ""
    @State private var highlights: [String] = []
    @State private var actionItems: [String] = []
    @State private var participants: [String] = []
    @State private var messageCount = 0
    @State private var busy = false
    @State private var tip: String?
    @State private var showTip = false

    var body: some View {
        Form {
            Section("识别对象") {
                TextField("微信联系人 / 群名称", text: $title)
                DatePicker("起始日期", selection: $rangeStart, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                DatePicker("结束日期", selection: $rangeEnd, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            Section("导入聊天截图") {
                PhotosPicker(selection: $pickedItems, maxSelectionCount: 9, matching: .images) {
                    Label("选择微信聊天截图（最多 9 张）", systemImage: "photo.on.rectangle.angled")
                        .font(.footnote)
                }
                if !pickedItems.isEmpty {
                    Text("已选择 \(pickedItems.count) 张，生成时会逐张识别")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }

            Section("或粘贴聊天文字") {
                TextEditor(text: $pastedText)
                    .frame(minHeight: 90)
                    .font(.footnote)
                Text("可从微信「复制」多条消息后粘贴，日期行（如“12月5日 14:20”“昨天 10:30”）会被识别。")
                    .font(.caption2)
                    .foregroundStyle(Theme.tertiaryText)
            }

            Section {
                Button {
                    Task { await generate() }
                } label: {
                    HStack {
                        if busy { ProgressView().padding(.trailing, 4) }
                        Label(busy ? "正在识别并汇总…" : "生成 AI 摘要", systemImage: "sparkles")
                            .font(.footnote.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(busy)
            }

            if !summary.isEmpty {
                Section("摘要（可编辑）") {
                    TextEditor(text: $summary).frame(minHeight: 90)
                    if !participants.isEmpty {
                        Text("参与人：\(participants.prefix(8).joined(separator: "、"))")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Text("已汇总 \(messageCount) 条消息")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                if !highlights.isEmpty {
                    Section("关键结论") {
                        ForEach(highlights, id: \.self) { Text("· \($0)").font(.caption) }
                    }
                }
                if !actionItems.isEmpty {
                    Section("待办与风险") {
                        ForEach(actionItems, id: \.self) { Text("· \($0)").font(.caption) }
                    }
                }
            }
        }
        .navigationTitle("生成微信纪要")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .fontWeight(.semibold)
                    .disabled(summary.trimmed.isEmpty || title.trimmed.isEmpty)
            }
        }
        .alert("提示", isPresented: $showTip) {
            Button("好", role: .cancel) {}
        } message: {
            Text(tip ?? "")
        }
    }

    private func generate() async {
        busy = true
        defer { busy = false }
        var ocrText = pastedText.trimmed
        for item in pickedItems {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { continue }
            let text = await WeChatDigestService.recognizeText(in: image)
            if !text.trimmed.isEmpty { ocrText += "\n" + text }
        }
        if ocrText.trimmed.isEmpty {
            tip = "没有可识别的截图或文字，请先导入微信聊天截图，或粘贴聊天内容。"
            showTip = true
            return
        }
        let fallback = Date()
        let messages = WeChatDigestService.parse(ocr: ocrText, fallback: fallback)
        let startDay = rangeStart.dayStart
        let endDay = rangeEnd.dayEnd
        let filtered = messages.filter { message in
            let date = message.date ?? fallback
            return date >= startDay && date < endDay
        }
        if title.trimmed.isEmpty, let suggested = WeChatDigestService.suggestTitle(from: ocrText) {
            title = suggested
        }
        if filtered.isEmpty {
            tip = "已识别 \(messages.count) 条消息，但没有落在所选日期范围内的内容。可调整日期范围或检查截图是否包含时间标记。"
            showTip = true
            return
        }
        let result = WeChatDigestService.summarize(messages: filtered,
                                                   title: title.trimmed.isEmpty ? "微信沟通" : title.trimmed,
                                                   start: rangeStart,
                                                   end: rangeEnd)
        summary = result.summary
        highlights = result.highlights
        actionItems = result.actionItems
        participants = result.participants
        messageCount = result.count
    }

    private func save() {
        let digest = WeChatDigest(title: title.trimmed,
                                  rangeStart: rangeStart,
                                  rangeEnd: rangeEnd,
                                  messageCount: messageCount,
                                  participants: participants,
                                  summary: summary.trimmed,
                                  highlights: highlights,
                                  actionItems: actionItems,
                                  sourceNote: "截图 \(pickedItems.count) 张 · 文本 \(pastedText.trimmed.isEmpty ? "无" : "已粘贴")")
        store.addWeChatDigest(digest)
        dismiss()
    }
}

// MARK: - 纪要详情

struct WeChatDigestDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let digestID: UUID
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var showDelete = false
    @State private var tip: String?

    private var digest: WeChatDigest? {
        store.weChatDigests.first { $0.id == digestID }
    }

    var body: some View {
        Group {
            if let digest {
                ScrollView {
                    VStack(spacing: 14) {
                        CardContainer(title: "摘要", icon: "text.bubble") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(digest.title).font(.headline)
                                if let start = digest.rangeStart, let end = digest.rangeEnd {
                                    Text("\(start.fullDate) — \(end.fullDate) · \(digest.messageCount) 条消息")
                                        .font(.caption)
                                        .foregroundStyle(Theme.secondaryText)
                                }
                                Text(digest.summary).font(.footnote)
                            }
                        }
                        if !digest.highlights.isEmpty {
                            CardContainer(title: "关键结论", icon: "checkmark.bubble") {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(digest.highlights, id: \.self) { Text("· \($0)").font(.caption) }
                                }
                            }
                        }
                        if !digest.actionItems.isEmpty {
                            CardContainer(title: "待办与风险", icon: "exclamationmark.bubble") {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(digest.actionItems, id: \.self) { Text("· \($0)").font(.caption) }
                                }
                            }
                        }
                        if !digest.participants.isEmpty {
                            CardContainer(title: "参与人", icon: "person.2") {
                                Text(digest.participants.prefix(12).joined(separator: "、"))
                                    .font(.caption)
                            }
                        }
                        VStack(spacing: 10) {
                            BigActionButton(title: "复制摘要", icon: "doc.on.doc", color: Theme.accent) {
                                UIPasteboard.general.string = digest.summary
                            }
                            BigActionButton(title: "导出 PDF", icon: "square.and.arrow.up", color: Theme.success) {
                                exportPDF(digest)
                            }
                            BigActionButton(title: "用摘要建一条跟进任务", icon: "plus.circle", color: Theme.purple) {
                                createTask(from: digest)
                            }
                            BigActionButton(title: "删除这份纪要", icon: "trash", color: Theme.danger) {
                                showDelete = true
                            }
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
                .background(Theme.background)
                .navigationTitle("微信纪要")
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showShare) {
                    ActivityView(items: shareItems)
                }
                .alert("已创建跟进任务", isPresented: Binding(
                    get: { tip != nil },
                    set: { if !$0 { tip = nil } }
                )) {
                    Button("好", role: .cancel) { tip = nil }
                } message: {
                    Text(tip ?? "")
                }
                .confirmationDialog("删除这份微信纪要？", isPresented: $showDelete, titleVisibility: .visible) {
                    Button("删除", role: .destructive) {
                        store.deleteWeChatDigest(id: digest.id)
                        dismiss()
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("仅删除摘要，不会影响微信原始聊天记录。")
                }
            } else {
                EmptyStateView(icon: "questionmark.folder", title: "纪要不存在", message: "可能已被删除")
            }
        }
    }

    private func exportPDF(_ digest: WeChatDigest) {
        let lines = [digest.summary] + (digest.highlights.isEmpty ? [] : ["", "关键结论"] + digest.highlights)
            + (digest.actionItems.isEmpty ? [] : ["", "待办与风险"] + digest.actionItems)
        if let url = ExportService.makePDF(title: "微信纪要 · \(digest.title)",
                                           subtitle: Date().fullDate,
                                           sections: [PDFSection(title: "沟通摘要", lines: lines)],
                                           fileName: "微信纪要_\(DateFmt.fileStamp.string(from: Date())).pdf") {
            shareItems = [url]
            showShare = true
        }
    }

    private func createTask(from digest: WeChatDigest) {
        var task = TaskItem(title: "跟进：\(digest.title)")
        task.detail = digest.summary + (digest.actionItems.isEmpty ? "" : "\n\n待办：\n" + digest.actionItems.joined(separator: "\n"))
        task.priority = digest.actionItems.contains { $0.contains("风险") || $0.contains("投诉") } ? .high : .normal
        task.remindStart = Date()
        task.remindEnabled = true
        store.addTask(task)
        tip = "已创建任务「\(task.title)」，可在首页查看。"
    }
}
