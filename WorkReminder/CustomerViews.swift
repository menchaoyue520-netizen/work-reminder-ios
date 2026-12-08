import SwiftUI
import UIKit

struct CustomerListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    @State private var showAdd = false
    @State private var showAddContact = false
    @State private var showTextImport = false
    @State private var editingContact: Contact?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    headerCard
                    if filtered.isEmpty {
                        EmptyStateView(icon: "building.2", title: "还没有客户档案",
                                       message: "新建公司后，可关联联系人、项目、UPS 设备和待办任务")
                            .padding(.top, 24)
                    } else {
                        ForEach(filtered) { company in
                            companyRow(company)
                        }
                    }
                    if !unassignedContacts.isEmpty {
                        independentContactsCard
                    }
                }
                .padding(16)
                .padding(.bottom, 20)
            }
            .background(Theme.background)
            .navigationTitle("客户")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "公司名称、联系人、手机号、地区")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showAdd = true
                        } label: {
                            Label("新建客户", systemImage: "building.2")
                        }
                        Button {
                            showAddContact = true
                        } label: {
                            Label("新建联系人（可从通讯录导入）", systemImage: "person.crop.circle.badge.plus")
                        }
                        Button {
                            showTextImport = true
                        } label: {
                            Label("粘贴文字自动识别客户/电话", systemImage: "text.magnifyingglass")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                NavigationStack { CompanyEditView() }
            }
            .sheet(isPresented: $showAddContact) {
                NavigationStack { ContactEditView(companyID: nil) }
            }
            .sheet(isPresented: $showTextImport) {
                NavigationStack { ContactTextImportView() }
            }
            .sheet(item: $editingContact) { contact in
                NavigationStack { ContactEditView(companyID: contact.companyID, contact: contact) }
            }
        }
    }

    private var filtered: [Company] {
        guard !query.trimmed.isEmpty else { return store.data.companies }
        return store.searchCompanies(query)
    }

    private var unassignedContacts: [Contact] {
        let list = store.data.contacts.filter { $0.companyID == nil }
        guard !query.trimmed.isEmpty else { return list }
        let q = query.trimmed.lowercased()
        return list.filter {
            $0.name.lowercased().contains(q) || $0.phone.contains(q) || $0.wechat.lowercased().contains(q)
        }
    }

    private var independentContactsCard: some View {
        CardContainer(title: "独立联系人（\(unassignedContacts.count)）", icon: "person.crop.circle") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(unassignedContacts) { contact in
                    HStack(alignment: .top, spacing: 10) {
                        IconBadge(icon: "person.fill", color: Theme.accent, size: 30)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(contact.name).font(.footnote.weight(.semibold))
                            HStack(spacing: 10) {
                                if !contact.phone.isEmpty {
                                    Button { ContactActions.call(contact.phone) } label: {
                                        Label(contact.phone, systemImage: "phone.fill")
                                            .font(.system(size: 10)).foregroundStyle(Theme.accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                                if !contact.wechat.isEmpty {
                                    Button { ContactActions.openWeChat(contact.wechat) } label: {
                                        Label("微信", systemImage: "message.fill")
                                            .font(.system(size: 10)).foregroundStyle(Theme.success)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        Spacer()
                        Button { editingContact = contact } label: {
                            Image(systemName: "pencil").font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 3)
                    if contact != unassignedContacts.last { Divider() }
                }
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: 12) {
            IconBadge(icon: "building.2.fill", color: Theme.accent, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.data.companies.count) 家公司 · \(store.data.contacts.count) 位联系人")
                    .font(.footnote.weight(.semibold))
                Text("客户需求、沟通记录与任务统一归档")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func companyRow(_ company: Company) -> some View {
        let contacts = store.contacts(of: company.id)
        let openTasks = store.tasks(of: company.id, includeClosed: false)
        return NavigationLink {
            CompanyDetailView(companyID: company.id)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(icon: "building.2", color: Theme.accent, size: 36)
                VStack(alignment: .leading, spacing: 5) {
                    Text(company.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                    HStack(spacing: 5) {
                        if !company.industry.isEmpty { MetaChip(text: company.industry, icon: "tag") }
                        if !company.region.isEmpty { MetaChip(text: company.region, icon: "mappin") }
                        MetaChip(text: "联系人 \(contacts.count)", icon: "person.2")
                        if !openTasks.isEmpty {
                            StatusChip(text: "待办 \(openTasks.count)", color: Theme.accent)
                        }
                    }
                    if let first = contacts.first {
                        Text("\(first.name)\(first.title.isEmpty ? "" : " · \(first.title)")\(first.phone.isEmpty ? "" : " · \(first.phone)")")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.top, 6)
            }
            .padding(13)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 文字识别客户与电话

struct ContactTextImportView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var companyName = ""
    @State private var contactName = ""
    @State private var phone = ""
    @State private var companyID: UUID?
    @State private var contactID: UUID?

    var body: some View {
        Form {
            Section {
                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("粘贴聊天记录、名片文字或邮件签名，例如：\n济南移动 刘经理 13800138000")
                            .font(.footnote)
                            .foregroundStyle(Theme.tertiaryText)
                            .padding(.top, 8)
                            .padding(.leading, 4)
                    }
                    TextEditor(text: $text)
                        .frame(minHeight: 130)
                        .font(.footnote)
                }
            } header: {
                FormSectionHeader(text: "粘贴文字")
            } footer: {
                Text("自动识别公司/客户名称、联系人称呼和手机号/座机号。")
                    .font(.caption2)
            }

            Section("识别结果（可修改）") {
                TextField("客户 / 公司名称", text: $companyName)
                TextField("联系人", text: $contactName)
                TextField("联系电话", text: $phone)
                    .keyboardType(.phonePad)
                if let companyID, let company = store.company(companyID) {
                    Text("匹配到已有客户：\(company.name)")
                        .font(.caption)
                        .foregroundStyle(Theme.success)
                }
                if let contactID, let contact = store.contact(contactID) {
                    Text("匹配到已有联系人：\(contact.name)")
                        .font(.caption)
                        .foregroundStyle(Theme.success)
                }
            }

            Section {
                Button {
                    save()
                } label: {
                    Label("保存到客户信息", systemImage: "person.crop.circle.badge.checkmark")
                        .font(.footnote.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .disabled(companyName.trimmed.isEmpty && contactName.trimmed.isEmpty && phone.trimmed.isEmpty)
            }
        }
        .navigationTitle("文字识别客户")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
        }
        .onChange(of: text) { _, _ in parseText() }
    }

    private func parseText() {
        let parsed = NLParser.parse(text,
                                    companies: store.data.companies,
                                    contacts: store.data.contacts,
                                    devices: store.data.devices)
        companyName = parsed.companyName ?? ""
        contactName = parsed.contactName ?? ""
        phone = parsed.contactPhone ?? ""
        companyID = parsed.companyID
        contactID = parsed.contactID
    }

    private func save() {
        var targetCompany = companyID
        let companyText = companyName.trimmed
        if targetCompany == nil, !companyText.isEmpty {
            if let matched = store.data.companies.first(where: { $0.name == companyText }) {
                targetCompany = matched.id
            } else {
                targetCompany = store.addCompany(Company(name: companyText)).id
            }
        }

        var targetContact = contactID
        let phoneText = phone.trimmed
        if targetContact == nil, !phoneText.isEmpty,
           let matched = store.data.contacts.first(where: { $0.phone == phoneText }) {
            targetContact = matched.id
        }

        if let targetContact, let existing = store.contact(targetContact) {
            var updated = existing
            if !phoneText.isEmpty { updated.phone = phoneText }
            if let targetCompany { updated.companyID = targetCompany }
            if !contactName.trimmed.isEmpty { updated.name = contactName.trimmed }
            store.updateContact(updated)
        } else if !contactName.trimmed.isEmpty {
            store.addContact(Contact(companyID: targetCompany,
                                     name: contactName.trimmed,
                                     phone: phoneText))
        }
        dismiss()
    }
}

// MARK: - 客户详情

struct CompanyDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.openURL) private var openURL

    let companyID: UUID

    @State private var showEdit = false
    @State private var showAddContact = false
    @State private var editingContact: Contact?
    @State private var showAddNeed = false
    @State private var showAddLog = false
    @State private var showDeleteConfirm = false

    var body: some View {
        Group {
            if let company = store.company(companyID) {
                content(company)
            } else {
                EmptyStateView(icon: "building.2", title: "客户不存在", message: "该客户档案可能已被删除")
            }
        }
        .background(Theme.background)
        .navigationTitle("客户详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showEdit = true } label: { Label("编辑客户", systemImage: "pencil") }
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("删除客户", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let company = store.company(companyID) {
                NavigationStack { CompanyEditView(company: company) }
            }
        }
        .sheet(isPresented: $showAddContact) {
            NavigationStack { ContactEditView(companyID: companyID) }
        }
        .sheet(item: $editingContact) { contact in
            NavigationStack { ContactEditView(companyID: companyID, contact: contact) }
        }
        .sheet(isPresented: $showAddNeed) {
            NavigationStack { NeedSheet(companyID: companyID) }
        }
        .sheet(isPresented: $showAddLog) {
            NavigationStack { CommunicationSheet(companyID: companyID) }
        }
        .alert("删除该客户档案？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                store.deleteCompany(id: companyID)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("联系人、客户需求与沟通记录会一并删除；关联任务、项目和设备会解除关联但保留。")
        }
    }

    @ViewBuilder
    private func content(_ company: Company) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                profileCard(company)
                contactsCard(company)
                needsCard(company)
                logsCard(company)
                relatedTasksCard(company)
                relatedProjectsCard(company)
                relatedDevicesCard(company)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
    }

    private func profileCard(_ company: Company) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text(company.name)
                        .font(.system(size: 20, weight: .bold))
                    Spacer()
                }
                HStack(spacing: 5) {
                    if !company.industry.isEmpty { MetaChip(text: company.industry, icon: "tag") }
                    if !company.customerType.isEmpty { MetaChip(text: company.customerType, icon: "person.crop.rectangle") }
                    if !company.region.isEmpty { MetaChip(text: company.region, icon: "mappin") }
                }
                if !company.address.isEmpty {
                    Button {
                        if let url = URL(string: "http://maps.apple.com/?q=\(company.address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
                            openURL(url)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "map")
                            Text(company.address)
                                .font(.caption)
                                .lineLimit(2)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9))
                        }
                        .foregroundStyle(Theme.accent)
                        .padding(9)
                        .background(Theme.accentSoft.opacity(0.7), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                if !company.note.isEmpty {
                    Text(company.note).font(.caption).foregroundStyle(Theme.secondaryText)
                }
            }
        }
    }

    private func contactsCard(_ company: Company) -> some View {
        let contacts = store.contacts(of: company.id)
        return CardContainer(title: "联系人（\(contacts.count)）", icon: "person.2") {
            VStack(alignment: .leading, spacing: 8) {
                if contacts.isEmpty {
                    Text("尚未添加联系人").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(contacts) { contact in
                    HStack(alignment: .top, spacing: 10) {
                        IconBadge(icon: "person.crop.circle", color: Theme.accent, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(contact.name).font(.footnote.weight(.semibold))
                                if !contact.title.isEmpty {
                                    Text(contact.title).font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                                }
                            }
                            HStack(spacing: 8) {
                                if !contact.phone.isEmpty {
                                    Button {
                                        call(contact.phone)
                                    } label: {
                                        Label(contact.phone, systemImage: "phone.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                                if !contact.wechat.isEmpty {
                                    Button {
                                        ContactActions.openWeChat(contact.wechat)
                                    } label: {
                                        Label("微信 \(contact.wechat)", systemImage: "message.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.success)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        Spacer()
                        Button {
                            editingContact = contact
                        } label: {
                            Image(systemName: "pencil").font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                    if contact != contacts.last { Divider() }
                }

                Button {
                    showAddContact = true
                } label: {
                    Label("添加联系人", systemImage: "plus")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private func needsCard(_ company: Company) -> some View {
        let needs = store.data.needs.filter { $0.companyID == company.id }
        return CardContainer(title: "客户需求（\(needs.count)）", icon: "list.clipboard") {
            VStack(alignment: .leading, spacing: 8) {
                if needs.isEmpty {
                    Text("暂无需求记录").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(needs) { need in
                    HStack(alignment: .top, spacing: 8) {
                        Button {
                            store.toggleNeed(id: need.id)
                        } label: {
                            Image(systemName: need.isClosed ? "checkmark.circle.fill" : "circle")
                                .font(.footnote)
                                .foregroundStyle(need.isClosed ? Theme.success : Theme.accent)
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(need.content)
                                .font(.caption)
                                .strikethrough(need.isClosed)
                                .foregroundStyle(need.isClosed ? Theme.secondaryText : Theme.primaryText)
                            if let date = need.expectedDate {
                                Text("期望完成 \(date.shortDate)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(need.isClosed ? Theme.tertiaryText : Theme.warning)
                            }
                        }
                        Spacer()
                    }
                }
                Button {
                    showAddNeed = true
                } label: {
                    Label("记录客户需求", systemImage: "plus")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func logsCard(_ company: Company) -> some View {
        let logs = store.data.communications.filter { $0.companyID == company.id }
        return CardContainer(title: "沟通记录（\(logs.count)）", icon: "bubble.left.and.bubble.right") {
            VStack(alignment: .leading, spacing: 10) {
                if logs.isEmpty {
                    Text("暂无沟通记录").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(logs.prefix(8)) { log in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(log.channel)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.accentSoft, in: Capsule())
                            if let contact = store.contact(log.contactID) {
                                Text(contact.name).font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                            }
                            Spacer()
                            Text(log.at.shortDate).font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                        }
                        if !log.content.isEmpty {
                            Text(log.content).font(.caption).foregroundStyle(Theme.primaryText)
                        }
                        if !log.nextAction.isEmpty {
                            Text("后续：\(log.nextAction)").font(.system(size: 10)).foregroundStyle(Theme.warning)
                        }
                    }
                    if log.id != logs.prefix(8).last?.id { Divider() }
                }
                Button {
                    showAddLog = true
                } label: {
                    Label("记录一次沟通", systemImage: "plus")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func relatedTasksCard(_ company: Company) -> some View {
        let tasks = store.tasks(of: company.id)
        return CardContainer(title: "关联任务（\(tasks.count)）", icon: "checklist") {
            VStack(alignment: .leading, spacing: 8) {
                if tasks.isEmpty {
                    Text("暂无关联任务").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(tasks.prefix(5)) { task in
                    NavigationLink {
                        TaskDetailView(taskID: task.id)
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(task.isOverdue ? Theme.danger : task.status.color)
                                .frame(width: 5, height: 5)
                            Text(task.title).font(.caption).foregroundStyle(Theme.primaryText).lineLimit(1)
                            Spacer()
                            Text(task.status.label).font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func relatedProjectsCard(_ company: Company) -> some View {
        let projects = store.projects(of: company.id)
        return CardContainer(title: "关联项目（\(projects.count)）", icon: "folder") {
            VStack(alignment: .leading, spacing: 8) {
                if projects.isEmpty {
                    Text("暂无关联项目").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(projects) { project in
                    NavigationLink {
                        ProjectDetailView(projectID: project.id)
                    } label: {
                        HStack {
                            Text(project.name).font(.caption).foregroundStyle(Theme.primaryText)
                            Spacer()
                            StatusChip(text: project.stage.label, color: project.status.color)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func relatedDevicesCard(_ company: Company) -> some View {
        let devices = store.devices(of: company.id)
        return CardContainer(title: "UPS 设备（\(devices.count)）", icon: "bolt") {
            VStack(alignment: .leading, spacing: 8) {
                if devices.isEmpty {
                    Text("暂无设备档案").font(.caption).foregroundStyle(Theme.secondaryText)
                }
                ForEach(devices) { device in
                    NavigationLink {
                        DeviceDetailView(deviceID: device.id)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(device.brand) \(device.model)").font(.caption.weight(.medium)).foregroundStyle(Theme.primaryText)
                                Text("SN \(device.serialNumber)").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                            }
                            Spacer()
                            StatusChip(text: device.status.label, color: device.status.color)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func call(_ phone: String) {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        if let url = URL(string: "tel://\(digits)") {
            openURL(url)
        }
    }
}

// MARK: - 客户编辑

struct CompanyEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let existing: Company?
    @State private var name = ""
    @State private var industry = ""
    @State private var customerType = ""
    @State private var region = ""
    @State private var address = ""
    @State private var note = ""

    init(company: Company? = nil) {
        existing = company
        _name = State(initialValue: company?.name ?? "")
        _industry = State(initialValue: company?.industry ?? "")
        _customerType = State(initialValue: company?.customerType ?? "")
        _region = State(initialValue: company?.region ?? "")
        _address = State(initialValue: company?.address ?? "")
        _note = State(initialValue: company?.note ?? "")
    }

    var body: some View {
        Form {
            Section("基本信息") {
                TextField("公司名称 *", text: $name)
                TextField("所属行业", text: $industry)
                TextField("客户类型（如运营商 / 政企 / 金融）", text: $customerType)
                TextField("所在地区", text: $region)
                TextField("详细地址", text: $address, axis: .vertical)
            }
            Section("备注") {
                TextEditor(text: $note).frame(minHeight: 80)
            }
        }
        .navigationTitle(existing == nil ? "新建客户" : "编辑客户")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    let clean = name.trimmed
                    guard !clean.isEmpty else { return }
                    if var company = existing {
                        company.name = clean
                        company.industry = industry.trimmed
                        company.customerType = customerType.trimmed
                        company.region = region.trimmed
                        company.address = address.trimmed
                        company.note = note.trimmed
                        store.updateCompany(company)
                    } else {
                        store.addCompany(Company(name: clean,
                                                 industry: industry.trimmed,
                                                 customerType: customerType.trimmed,
                                                 region: region.trimmed,
                                                 address: address.trimmed,
                                                 note: note.trimmed))
                    }
                    dismiss()
                }
                .fontWeight(.semibold)
                .disabled(name.trimmed.isEmpty)
            }
        }
    }
}

struct ContactEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let companyID: UUID?
    let existing: Contact?
    @State private var name = ""
    @State private var title = ""
    @State private var department = ""
    @State private var phone = ""
    @State private var wechat = ""
    @State private var email = ""
    @State private var note = ""
    @State private var companyDraft = ""
    @State private var showContactPicker = false

    init(companyID: UUID?, contact: Contact? = nil) {
        self.companyID = companyID
        existing = contact
        _name = State(initialValue: contact?.name ?? "")
        _title = State(initialValue: contact?.title ?? "")
        _department = State(initialValue: contact?.department ?? "")
        _phone = State(initialValue: contact?.phone ?? "")
        _wechat = State(initialValue: contact?.wechat ?? "")
        _email = State(initialValue: contact?.email ?? "")
        _note = State(initialValue: contact?.note ?? "")
    }

    var body: some View {
        Form {
            Section {
                Button {
                    showContactPicker = true
                } label: {
                    Label("从手机通讯录导入姓名和手机号", systemImage: "person.crop.circle.badge.plus")
                        .font(.footnote)
                }
            }
            Section("联系人") {
                TextField("姓名 *", text: $name)
                TextField("职务（如 客户经理）", text: $title)
                TextField("部门", text: $department)
            }
            Section("联系方式") {
                TextField("手机号", text: $phone).keyboardType(.phonePad)
                TextField("微信号", text: $wechat)
                TextField("电子邮箱", text: $email).keyboardType(.emailAddress)
            }
            Section("备注") {
                TextEditor(text: $note).frame(minHeight: 60)
            }

            if companyID == nil {
                Section {
                    TextField("公司 / 单位名称", text: $companyDraft)
                    Text("保存后会按该名称创建客户档案，并把联系人挂到该客户下；留空则保存为独立联系人。")
                        .font(.caption2)
                        .foregroundStyle(Theme.tertiaryText)
                } header: {
                    FormSectionHeader(text: "所属客户")
                }
            }
        }
        .navigationTitle(existing == nil ? "添加联系人" : "编辑联系人")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showContactPicker = true
                } label: {
                    Label("通讯录", systemImage: "person.crop.circle.badge.plus")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    let clean = name.trimmed
                    guard !clean.isEmpty else { return }
                    var targetCompanyID = companyID
                    if targetCompanyID == nil, !companyDraft.trimmed.isEmpty {
                        let draft = companyDraft.trimmed
                        if let matched = store.data.companies.first(where: { $0.name == draft }) {
                            targetCompanyID = matched.id
                        } else {
                            targetCompanyID = store.addCompany(Company(name: draft)).id
                        }
                    }
                    if var contact = existing {
                        contact.name = clean
                        contact.title = title.trimmed
                        contact.department = department.trimmed
                        contact.phone = phone.trimmed
                        contact.wechat = wechat.trimmed
                        contact.email = email.trimmed
                        contact.note = note.trimmed
                        contact.companyID = targetCompanyID
                        store.updateContact(contact)
                    } else {
                        store.addContact(Contact(companyID: targetCompanyID, name: clean, title: title.trimmed,
                                                 department: department.trimmed, phone: phone.trimmed,
                                                 wechat: wechat.trimmed, email: email.trimmed, note: note.trimmed))
                    }
                    dismiss()
                }
                .fontWeight(.semibold)
                .disabled(name.trimmed.isEmpty)
            }
        }
        .sheet(isPresented: $showContactPicker) {
            ContactPickerView { contact in
                name = ContactImport.fullName(contact)
                let importedPhone = ContactImport.phone(contact)
                if !importedPhone.isEmpty { phone = importedPhone }
                let org = ContactImport.organization(contact)
                if !org.isEmpty {
                    companyDraft = org
                }
                showContactPicker = false
            }
        }
    }
}

// MARK: - 需求 / 沟通

struct NeedSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let companyID: UUID
    @State private var content = ""
    @State private var hasExpect = false
    @State private var expected = Date().addingDays(7)

    var body: some View {
        NavigationStack {
            Form {
                Section("客户需求") {
                    TextEditor(text: $content).frame(minHeight: 100)
                }
                Section("期望完成时间") {
                    Toggle("设置期望时间", isOn: $hasExpect)
                    if hasExpect {
                        DatePicker("期望", selection: $expected, displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                    }
                }
            }
            .navigationTitle("记录客户需求")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard !content.trimmed.isEmpty else { return }
                        store.addNeed(CustomerNeed(companyID: companyID, content: content.trimmed,
                                                   expectedDate: hasExpect ? expected : nil))
                        dismiss()
                    }
                    .disabled(content.trimmed.isEmpty)
                }
            }
        }
    }
}

struct CommunicationSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let companyID: UUID
    @State private var channel = "电话"
    @State private var contactID: UUID?
    @State private var at = Date()
    @State private var content = ""
    @State private var nextAction = ""

    private let channels = ["电话", "微信", "现场", "邮件", "会议", "其他"]

    var body: some View {
        NavigationStack {
            Form {
                Section("沟通信息") {
                    Picker("方式", selection: $channel) {
                        ForEach(channels, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("联系人", selection: $contactID) {
                        Text("未指定").tag(nil as UUID?)
                        ForEach(store.contacts(of: companyID)) { contact in
                            Text(contact.name).tag(Optional(contact.id))
                        }
                    }
                    DatePicker("时间", selection: $at, displayedComponents: [.date, .hourAndMinute])
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }
                Section("沟通内容") {
                    TextEditor(text: $content).frame(minHeight: 90)
                }
                Section("后续动作") {
                    TextField("如：周五前反馈升级方案", text: $nextAction, axis: .vertical)
                }
            }
            .navigationTitle("沟通记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.addCommunication(CommunicationLog(companyID: companyID, contactID: contactID,
                                                                at: at, channel: channel,
                                                                content: content.trimmed,
                                                                nextAction: nextAction.trimmed))
                        dismiss()
                    }
                    .disabled(content.trimmed.isEmpty)
                }
            }
        }
    }
}
