import SwiftUI

struct QuickAddView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @StateObject private var speech = SpeechRecognizer()
    @State private var text = ""
    @State private var parsed: ParsedTask?
    @State private var showConfirm = false
    @State private var showManual = false
    @State private var didSave = false
    @State private var showEmptyAlert = false

    private let examples = [
        "明天下午联系济南移动刘经理，确认 YMK3300 模块升级进度，周五之前给客户反馈",
        "下周一上午去德州机房巡检 UPS，检查电池组和告警记录",
        "月底前完成移动项目验收报告并提交客户"
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    inputCard
                    hintRow
                    exampleSection
                    manualEntry
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("新增")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        parse()
                    } label: {
                        Text("识别").fontWeight(.semibold)
                    }
                    .disabled(text.trimmed.isEmpty)
                }
            }
            .sheet(isPresented: $showConfirm, onDismiss: {
                if didSave { dismiss() }
            }) {
                if let parsed {
                    NavigationStack {
                        ParseConfirmView(parsed: parsed) {
                            didSave = true
                            showConfirm = false
                        }
                    }
                }
            }
            .sheet(isPresented: $showManual) {
                NavigationStack {
                    TaskEditView()
                }
            }
            .alert("请先输入工作内容", isPresented: $showEmptyAlert) {
                Button("好", role: .cancel) {}
            }
            .onChange(of: speech.transcript) { _, newValue in
                if speech.isRecording || !newValue.isEmpty {
                    text = newValue
                }
            }
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("一句话记录工作", systemImage: "text.bubble")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Spacer()
                if speech.isRecording {
                    HStack(spacing: 5) {
                        Circle().fill(Theme.danger).frame(width: 6, height: 6)
                        Text("录音中").font(.caption2).foregroundStyle(Theme.danger)
                    }
                }
            }

            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("例如：明天下午联系济南移动刘经理，确认 YMK3300 模块升级进度，周五之前反馈")
                        .font(.footnote)
                        .foregroundStyle(Theme.tertiaryText)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                }
                TextEditor(text: $text)
                    .font(.system(size: 15))
                    .frame(minHeight: 130)
                    .scrollContentBackground(.hidden)
            }
            .padding(10)
            .background(Theme.separator.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 10) {
                Button {
                    speech.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: speech.isRecording ? "stop.circle.fill" : "mic.fill")
                            .font(.system(size: 16, weight: .semibold))
                        Text(speech.isRecording ? "停止录音" : "语音输入")
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(speech.isRecording ? Theme.danger : Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)

                Text(speech.isRecording ? speech.levelText : "识别结果会先进入确认页，不会直接创建")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                Spacer(minLength: 0)
            }

            if let error = speech.errorMessage {
                Text(error).font(.caption).foregroundStyle(Theme.danger)
            }

            if speech.isRecording && !speech.transcript.isEmpty {
                Text("实时转写：\(speech.transcript)")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.accentSoft.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            Button {
                parse()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars")
                    Text("智能识别并确认")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(text.trimmed.isEmpty ? Theme.accent.opacity(0.45) : Theme.accent,
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(text.trimmed.isEmpty)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var hintRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle").font(.caption).foregroundStyle(Theme.accent)
            Text("自动提取日期、客户、联系人与设备型号；不确定的信息可在确认页手动修改")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var exampleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("示例")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
            ForEach(examples, id: \.self) { example in
                Button {
                    text = example
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "quote.opening")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 2)
                        Text(example)
                            .font(.caption)
                            .foregroundStyle(Theme.primaryText)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var manualEntry: some View {
        Button {
            showManual = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                Text("手动填写完整字段")
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11))
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.primaryText)
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func parse() {
        let raw = text.trimmed
        guard !raw.isEmpty else {
            showEmptyAlert = true
            return
        }
        speech.stop()
        parsed = NLParser.parse(raw,
                                 companies: store.data.companies,
                                 contacts: store.data.contacts,
                                 devices: store.data.devices)
        showConfirm = true
    }
}

// MARK: - 识别确认

struct ParseConfirmView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let parsed: ParsedTask
    var onSaved: () -> Void

    @State private var title: String
    @State private var detail: String
    @State private var priority: Priority
    @State private var hasRemind: Bool
    @State private var remindDate: Date
    @State private var hasDue: Bool
    @State private var dueDate: Date
    @State private var companyID: UUID?
    @State private var contactID: UUID?
    @State private var deviceID: UUID?
    @State private var companyName: String
    @State private var contactName: String
    @State private var contactPhone: String
    @State private var deviceModel: String
    @State private var createCompany: Bool
    @State private var createContact: Bool
    @State private var createDevice: Bool
    @State private var showMissingTitle = false

    init(parsed: ParsedTask, onSaved: @escaping () -> Void) {
        self.parsed = parsed
        self.onSaved = onSaved
        let now = Date()
        _title = State(initialValue: parsed.title)
        _detail = State(initialValue: parsed.note)
        _priority = State(initialValue: parsed.priority)
        _hasRemind = State(initialValue: parsed.remindDate != nil)
        _remindDate = State(initialValue: parsed.remindDate ?? now)
        _hasDue = State(initialValue: parsed.dueDate != nil)
        _dueDate = State(initialValue: parsed.dueDate ?? now)
        _companyID = State(initialValue: parsed.companyID)
        _contactID = State(initialValue: parsed.contactID)
        _deviceID = State(initialValue: parsed.deviceID)
        _companyName = State(initialValue: parsed.companyName ?? "")
        _contactName = State(initialValue: parsed.contactName ?? "")
        _contactPhone = State(initialValue: parsed.contactPhone ?? "")
        _deviceModel = State(initialValue: parsed.deviceModel ?? "")
        _createCompany = State(initialValue: parsed.companyID == nil && parsed.companyName != nil)
        _createContact = State(initialValue: parsed.contactID == nil && parsed.contactName != nil)
        _createDevice = State(initialValue: parsed.deviceID == nil && parsed.deviceModel != nil)
    }

    var body: some View {
        Form {
            Section {
                recognitionSummary
            } header: {
                FormSectionHeader(text: "识别结果（请确认后保存）")
            }

            Section {
                TextField("任务标题", text: $title, axis: .vertical)
                    .font(.body.weight(.medium))
                TextField("备注 / 补充说明", text: $detail, axis: .vertical)
                    .lineLimit(2...6)
                    .font(.footnote)
                Picker("优先级", selection: $priority) {
                    ForEach(Priority.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
            } header: {
                FormSectionHeader(text: "任务内容")
            }

            Section {
                Toggle("计划提醒", isOn: $hasRemind)
                if hasRemind {
                    DatePicker("提醒时间", selection: $remindDate, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
                Toggle("截止日期", isOn: $hasDue)
                if hasDue {
                    DatePicker("截止", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
            } header: {
                FormSectionHeader(text: "时间")
            }

            Section {
                if let companyID, let company = store.company(companyID) {
                    LabeledContent("客户", value: company.name)
                    Picker("联系人", selection: $contactID) {
                        Text("未关联").tag(nil as UUID?)
                        ForEach(store.contacts(of: company.id)) { contact in
                            Text(contact.name).tag(Optional(contact.id))
                        }
                    }
                } else if !companyName.isEmpty {
                    TextField("客户名称", text: $companyName)
                    Toggle("保存时新建该客户档案", isOn: $createCompany)
                } else {
                    Picker("客户", selection: $companyID) {
                        Text("未关联").tag(nil as UUID?)
                        ForEach(store.data.companies) { company in
                            Text(company.name).tag(Optional(company.id))
                        }
                    }
                }
            } header: {
                FormSectionHeader(text: "客户与联系人")
            }

            if !contactName.isEmpty || !contactPhone.isEmpty || parsed.contactID != nil {
                Section {
                    if let contactID, let contact = store.contact(contactID) {
                        LabeledContent("联系人", value: contact.name)
                    } else {
                        TextField("联系人", text: $contactName)
                    }
                    TextField("联系电话", text: $contactPhone)
                        .keyboardType(.phonePad)
                    if parsed.contactID == nil, !contactName.isEmpty {
                        Toggle("保存时新建联系人", isOn: $createContact)
                    }
                } header: {
                    FormSectionHeader(text: "联系人电话")
                } footer: {
                    Text("从输入文字中自动识别手机号/座机号；保存后会写入客户联系人档案。")
                        .font(.caption2)
                }
            }

            Section {
                if let deviceID, let device = store.device(deviceID) {
                    LabeledContent("设备", value: "\(device.brand) \(device.model)")
                    LabeledContent("序列号", value: device.serialNumber)
                } else if !deviceModel.isEmpty {
                    TextField("设备型号", text: $deviceModel)
                    Toggle("保存时新建设备档案", isOn: $createDevice)
                } else {
                    TextField("设备型号（可留空）", text: $deviceModel)
                }
            } header: {
                FormSectionHeader(text: "设备")
            }

            Section {
                Text(reminderExplain)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .navigationTitle("确认任务")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("返回修改") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存任务", action: save)
                    .fontWeight(.semibold)
            }
        }
        .alert("请填写任务标题", isPresented: $showMissingTitle) {
            Button("好", role: .cancel) {}
        }
    }

    private var recognitionSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.caption).foregroundStyle(Theme.accent)
                Text("已自动识别")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            FlowRow(items: summaryItems)
            if !parsed.sourceText.isEmpty {
                Text("原始：\(parsed.sourceText)")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 2)
    }

    private var summaryItems: [String] {
        var items: [String] = []
        if let date = parsed.remindDate { items.append("提醒 \(date.shortDate) \(date.timeText)") }
        if let due = parsed.dueDate { items.append("截止 \(due.shortDate)") }
        if let company = parsed.companyName { items.append("客户 \(company)") }
        if let contact = parsed.contactName { items.append("联系人 \(contact)") }
        if let phone = parsed.contactPhone, !phone.isEmpty { items.append("电话 \(phone)") }
        if let device = parsed.deviceModel { items.append("设备 \(device)") }
        items.append("优先级 \(parsed.priority.label)")
        return items
    }

    private var reminderExplain: String {
        let slots = store.settings.reminderHours.map { String(format: "%02d:00", $0) }.joined(separator: " / ")
        return "未确认完成前，系统会在每天 \(slots) 持续提醒；完成后自动停止并进入完成档案。"
    }

    private func save() {
        let cleanTitle = title.trimmed
        guard !cleanTitle.isEmpty else {
            showMissingTitle = true
            return
        }

        var company = companyID
        var contact = contactID
        var device = deviceID

        if company == nil, createCompany, !companyName.trimmed.isEmpty {
            company = store.addCompany(Company(name: companyName.trimmed)).id
        }
        if contact == nil, createContact, !contactName.trimmed.isEmpty {
            var newContact = Contact(name: contactName.trimmed)
            newContact.phone = contactPhone.trimmed
            newContact.companyID = company
            contact = store.addContact(newContact).id
        } else if let contactID = contact,
                  let existing = store.contact(contactID),
                  !contactPhone.trimmed.isEmpty,
                  existing.phone != contactPhone.trimmed {
            var updated = existing
            updated.phone = contactPhone.trimmed
            store.updateContact(updated)
        }
        if device == nil, createDevice, !deviceModel.trimmed.isEmpty {
            var newDevice = Device()
            newDevice.model = deviceModel.trimmed
            newDevice.name = deviceModel.trimmed
            newDevice.companyID = company
            newDevice.status = .normal
            device = store.addDevice(newDevice).id
        }

        var task = TaskItem(title: cleanTitle)
        task.detail = detail.trimmed
        task.priority = priority
        task.remindStart = hasRemind ? remindDate : nil
        task.dueDate = hasDue ? dueDate : nil
        task.companyID = company
        task.contactID = contact
        task.deviceID = device
        task.sourceText = parsed.sourceText
        task.remindEnabled = true
        store.addTask(task)

        onSaved()
        dismiss()
    }
}

// MARK: - 简易流式布局

struct FlowRow: View {
    var items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(items, id: \.self) { item in
                Text(item)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.primaryText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.accentSoft, in: Capsule())
            }
        }
    }
}
