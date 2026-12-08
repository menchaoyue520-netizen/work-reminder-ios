import SwiftUI
import PhotosUI
import UIKit

// MARK: - 设备列表

struct DeviceListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    @State private var filter: DeviceStatus?
    @State private var showAdd = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                filterRow
                if filtered.isEmpty {
                    EmptyStateView(icon: "bolt.slash", title: "暂无设备档案",
                                   message: "录入 UPS 型号与序列号后，可按序列号查看全部维修与配件更换记录")
                        .padding(.top, 20)
                } else {
                    ForEach(filtered) { device in
                        NavigationLink {
                            DeviceDetailView(deviceID: device.id)
                        } label: {
                            deviceRow(device)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(Theme.background)
        .navigationTitle("设备档案")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "型号、序列号、资产编号、客户")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack { DeviceEditView() }
        }
    }

    private var filtered: [Device] {
        var list = store.data.devices
        if let filter {
            list = list.filter { $0.status == filter }
        }
        if !query.trimmed.isEmpty {
            list = store.searchDevices(query)
        }
        return list
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterChip(title: "全部", active: filter == nil) { filter = nil }
                ForEach(DeviceStatus.allCases) { status in
                    filterChip(title: status.label, active: filter == status, color: status.color) {
                        filter = filter == status ? nil : status
                    }
                }
            }
        }
    }

    private func filterChip(title: String, active: Bool, color: Color = Theme.accent, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(active ? .white : Theme.secondaryText)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? color : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func deviceRow(_ device: Device) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(icon: "bolt.fill", color: device.status.color, size: 36)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text("\(device.brand.isEmpty ? "" : device.brand + " ")\(device.model.isEmpty ? device.name : device.model)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                    StatusChip(text: device.status.label, color: device.status.color)
                }
                Text("SN \(device.serialNumber.isEmpty ? "未录入" : device.serialNumber)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
                HStack(spacing: 5) {
                    if let company = store.company(device.companyID) {
                        MetaChip(text: company.name, icon: "building.2")
                    }
                    if !device.location.isEmpty { MetaChip(text: device.location, icon: "mappin") }
                    MetaChip(text: "维修 \(store.records(of: device.id).count)", icon: "wrench")
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.tertiaryText)
                .padding(.top, 4)
        }
        .padding(13)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - 设备详情

struct DeviceDetailView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.openURL) private var openURL

    let deviceID: UUID
    @State private var showEdit = false
    @State private var showAddRecord = false
    @State private var showDeleteConfirm = false
    @State private var previewItem: PreviewItem?

    var body: some View {
        Group {
            if let device = store.device(deviceID) {
                content(device)
            } else {
                EmptyStateView(icon: "bolt.slash", title: "设备不存在", message: "该设备档案可能已被删除")
            }
        }
        .background(Theme.background)
        .navigationTitle("设备详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showEdit = true } label: { Label("编辑设备", systemImage: "pencil") }
                    Button { showAddRecord = true } label: { Label("添加维修记录", systemImage: "wrench.and.screwdriver") }
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("删除设备", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let device = store.device(deviceID) {
                NavigationStack { DeviceEditView(device: device) }
            }
        }
        .sheet(isPresented: $showAddRecord) {
            NavigationStack { MaintenanceEditView(deviceID: deviceID) }
        }
        .sheet(item: $previewItem) { item in
            QuickLookPreview(url: item.url).ignoresSafeArea()
        }
        .alert("删除该设备档案？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                store.deleteDevice(id: deviceID)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("设备信息与全部维修记录、现场照片会一并删除，且无法恢复。")
        }
    }

    @ViewBuilder
    private func content(_ device: Device) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                headerCard(device)
                basicCard(device)
                installCard(device)
                batteryCard(device)
                warrantyCard(device)
                if !device.faultPhenomenon.isEmpty || !device.faultCode.isEmpty || !device.causeAnalysis.isEmpty {
                    faultCard(device)
                }
                recordsCard(device)
            }
            .padding(16)
            .padding(.bottom, 24)
        }
    }

    private func headerCard(_ device: Device) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("\(device.brand) \(device.model.isEmpty ? device.name : device.model)")
                        .font(.system(size: 20, weight: .bold))
                    Spacer()
                    StatusChip(text: device.status.label, color: device.status.color)
                }
                Text("SN \(device.serialNumber.isEmpty ? "未录入" : device.serialNumber)")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
                if let company = store.company(device.companyID) {
                    NavigationLink {
                        CompanyDetailView(companyID: company.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "building.2")
                            Text(company.name).font(.caption.weight(.medium))
                            Image(systemName: "chevron.right").font(.system(size: 9))
                        }
                        .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 5) {
                    if !device.location.isEmpty { MetaChip(text: device.location, icon: "mappin") }
                    if !device.room.isEmpty { MetaChip(text: device.room, icon: "door.left.hand.open") }
                    if !device.ratedPower.isEmpty { MetaChip(text: device.ratedPower, icon: "powerplug") }
                }
            }
        }
    }

    private func basicCard(_ device: Device) -> some View {
        CardContainer(title: "基本信息", icon: "info.circle") {
            VStack(spacing: 6) {
                LabelValueRow(label: "设备名称", value: device.name)
                LabelValueRow(label: "品牌", value: device.brand)
                LabelValueRow(label: "型号", value: device.model)
                LabelValueRow(label: "额定功率", value: device.ratedPower)
                LabelValueRow(label: "设备类别", value: device.category)
                LabelValueRow(label: "资产编号", value: device.assetNumber)
                LabelValueRow(label: "客户编号", value: device.customerNumber)
            }
        }
    }

    private func installCard(_ device: Device) -> some View {
        CardContainer(title: "安装信息", icon: "mappin.and.ellipse") {
            VStack(spacing: 6) {
                LabelValueRow(label: "安装地点", value: device.location)
                LabelValueRow(label: "机房/网点", value: device.room)
                LabelValueRow(label: "安装日期", value: device.installDate?.fullDate ?? "未录入")
                LabelValueRow(label: "投运日期", value: device.commissionDate?.fullDate ?? "未录入")
            }
        }
    }

    private func batteryCard(_ device: Device) -> some View {
        CardContainer(title: "电池配置", icon: "battery.100") {
            VStack(spacing: 6) {
                LabelValueRow(label: "电池品牌", value: device.batteryBrand)
                LabelValueRow(label: "电池型号", value: device.batteryModel)
                LabelValueRow(label: "数量", value: device.batteryCount > 0 ? "\(device.batteryCount) 只" : "未录入")
                LabelValueRow(label: "容量", value: device.batteryCapacity)
                LabelValueRow(label: "组数", value: device.batteryGroups > 0 ? "\(device.batteryGroups) 组" : "未录入")
                LabelValueRow(label: "安装日期", value: device.batteryInstallDate?.fullDate ?? "未录入")
            }
        }
    }

    private func warrantyCard(_ device: Device) -> some View {
        CardContainer(title: "维保信息", icon: "shield.checkerboard") {
            VStack(spacing: 6) {
                LabelValueRow(label: "质保起", value: device.warrantyStart?.fullDate ?? "未录入")
                LabelValueRow(label: "质保止", value: device.warrantyEnd?.fullDate ?? "未录入")
                LabelValueRow(label: "维保合同", value: device.contract)
                LabelValueRow(label: "维保单位", value: device.serviceUnit)
                LabelValueRow(label: "服务联系人", value: device.serviceContact)
            }
        }
    }

    private func faultCard(_ device: Device) -> some View {
        CardContainer(title: "故障与风险", icon: "exclamationmark.triangle") {
            VStack(spacing: 6) {
                LabelValueRow(label: "故障现象", value: device.faultPhenomenon)
                LabelValueRow(label: "故障代码", value: device.faultCode)
                LabelValueRow(label: "原因分析", value: device.causeAnalysis)
                LabelValueRow(label: "风险说明", value: device.riskNote)
            }
        }
    }

    private func recordsCard(_ device: Device) -> some View {
        let records = store.records(of: device.id)
        return CardContainer(title: "维修与巡检记录（\(records.count)）", icon: "wrench.and.screwdriver") {
            VStack(alignment: .leading, spacing: 12) {
                if records.isEmpty {
                    Text("暂无记录，点「添加维修记录」录入处理过程与测试数据")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
                ForEach(records) { record in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(record.type)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.accentSoft, in: Capsule())
                            Text(record.date.fullDate)
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.secondaryText)
                            Spacer()
                            if !record.technician.isEmpty {
                                Text(record.technician)
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                        }
                        if !record.phenomenon.isEmpty {
                            Text("现象：\(record.phenomenon)").font(.caption)
                        }
                        if !record.process.isEmpty {
                            Text("处理：\(record.process)").font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                        if !record.parts.isEmpty {
                            Text("更换配件：\(record.parts)").font(.system(size: 11)).foregroundStyle(Theme.warning)
                        }
                        if !record.result.isEmpty {
                            Text("结果：\(record.result)").font(.system(size: 11)).foregroundStyle(Theme.success)
                        }
                        if !record.testData.isEmpty {
                            Text("测试数据：\(record.testData)").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.secondaryText)
                        }
                        if !record.attachmentIDs.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(store.attachments(for: record.attachmentIDs)) { attachment in
                                    AttachmentRow(attachment: attachment) { url in
                                        previewItem = PreviewItem(url: url)
                                    }
                                }
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.separator.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Button {
                    showAddRecord = true
                } label: {
                    Label("添加维修记录", systemImage: "plus")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 设备编辑

struct DeviceEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let existing: Device?
    @State private var draft: Device

    init(device: Device? = nil) {
        existing = device
        var initial = device ?? Device()
        if initial.name.isEmpty { initial.name = "UPS" }
        _draft = State(initialValue: initial)
    }

    var body: some View {
        Form {
            Section("设备基本信息") {
                TextField("设备名称", text: $draft.name)
                TextField("品牌（如 科士达 / 华为）", text: $draft.brand)
                TextField("型号 *", text: $draft.model)
                TextField("额定功率（如 10kVA）", text: $draft.ratedPower)
                TextField("设备类别", text: $draft.category)
            }

            Section("设备标识") {
                TextField("设备序列号", text: $draft.serialNumber)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                TextField("资产编号", text: $draft.assetNumber)
                TextField("客户内部编号", text: $draft.customerNumber)
            }

            Section("所属客户与项目") {
                Picker("客户", selection: $draft.companyID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(store.data.companies) { company in
                        Text(company.name).tag(Optional(company.id))
                    }
                }
                Picker("项目", selection: $draft.projectID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(store.data.projects) { project in
                        Text(project.name).tag(Optional(project.id))
                    }
                }
            }

            Section("安装信息") {
                TextField("安装地点", text: $draft.location)
                TextField("机房 / 网点", text: $draft.room)
                optionalDate("安装日期", keyPath: \.installDate)
                optionalDate("投运日期", keyPath: \.commissionDate)
            }

            Section("电池配置") {
                TextField("电池品牌", text: $draft.batteryBrand)
                TextField("电池型号", text: $draft.batteryModel)
                Stepper("数量：\(draft.batteryCount) 只", value: $draft.batteryCount, in: 0...400)
                TextField("容量（如 12V100Ah）", text: $draft.batteryCapacity)
                Stepper("组数：\(draft.batteryGroups) 组", value: $draft.batteryGroups, in: 0...40)
                optionalDate("电池安装日期", keyPath: \.batteryInstallDate)
            }

            Section("维保信息") {
                optionalDate("质保开始", keyPath: \.warrantyStart)
                optionalDate("质保结束", keyPath: \.warrantyEnd)
                TextField("维保合同", text: $draft.contract)
                TextField("维保单位", text: $draft.serviceUnit)
                TextField("服务联系人", text: $draft.serviceContact)
            }

            Section("运行状态") {
                Picker("状态", selection: $draft.status) {
                    ForEach(DeviceStatus.allCases) { status in
                        Text(status.label).tag(status)
                    }
                }
                TextField("故障现象", text: $draft.faultPhenomenon, axis: .vertical)
                TextField("故障代码", text: $draft.faultCode)
                TextField("原因分析", text: $draft.causeAnalysis, axis: .vertical)
                TextField("风险说明", text: $draft.riskNote, axis: .vertical)
            }
        }
        .navigationTitle(existing == nil ? "新建设备" : "编辑设备")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    guard !draft.model.trimmed.isEmpty || !draft.name.trimmed.isEmpty else { return }
                    if existing == nil {
                        store.addDevice(draft)
                    } else {
                        store.updateDevice(draft)
                    }
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
    }

    @ViewBuilder
    private func optionalDate(_ title: String, keyPath: WritableKeyPath<Device, Date?>) -> some View {
        Toggle(title, isOn: Binding(
            get: { draft[keyPath: keyPath] != nil },
            set: { isOn in
                draft[keyPath: keyPath] = isOn ? (draft[keyPath: keyPath] ?? Date()) : nil
            }
        ))
        if let stored = draft[keyPath: keyPath] {
            DatePicker(title, selection: Binding(
                get: { draft[keyPath: keyPath] ?? stored },
                set: { draft[keyPath: keyPath] = $0 }
            ), displayedComponents: .date)
            .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }
}

// MARK: - 维修记录

struct MaintenanceEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let deviceID: UUID
    @State private var draft = MaintenanceRecord(deviceID: UUID())
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var saving = false

    private let types = ["维修", "巡检", "更换配件", "升级", "验收"]

    var body: some View {
        Form {
            Section("记录信息") {
                Picker("类型", selection: $draft.type) {
                    ForEach(types, id: \.self) { Text($0).tag($0) }
                }
                DatePicker("日期", selection: $draft.date, displayedComponents: [.date, .hourAndMinute])
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                TextField("处理人", text: $draft.technician)
            }
            Section("故障现象") {
                TextEditor(text: $draft.phenomenon).frame(minHeight: 60)
            }
            Section("处理过程") {
                TextEditor(text: $draft.process).frame(minHeight: 70)
            }
            Section("更换配件") {
                TextField("如：电池 12V100Ah × 20、风扇 × 2", text: $draft.parts, axis: .vertical)
            }
            Section("处理结果") {
                TextField("如：恢复正常，告警消除", text: $draft.result, axis: .vertical)
            }
            Section("测试数据") {
                TextField("如：输入 220V，输出 220V，负载 30%，放电 15 分钟", text: $draft.testData, axis: .vertical)
            }
            Section("现场照片") {
                PhotosPicker(selection: $photoItems, maxSelectionCount: 5, matching: .images) {
                    Label("选择照片（最多 5 张）", systemImage: "photo.on.rectangle.angled")
                        .font(.footnote)
                }
                if !photoItems.isEmpty {
                    Text("已选择 \(photoItems.count) 张，保存后写入设备档案")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .navigationTitle("维修记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(saving ? "保存中…" : "保存") { save() }
                    .fontWeight(.semibold)
                    .disabled(saving)
            }
        }
    }

    private func save() {
        saving = true
        var record = draft
        record.deviceID = deviceID
        let photos = photoItems
        Task { @MainActor in
            var attachmentIDs: [UUID] = []
            for (index, item) in photos.enumerated() {
                if let raw = try? await item.loadTransferable(type: Data.self) {
                    let name = "维修照片_\(DateFmt.fileStamp.string(from: Date()))_\(index + 1).jpg"
                    if let attachment = store.addAttachment(data: raw, fileName: name) {
                        attachmentIDs.append(attachment.id)
                    }
                }
            }
            record.attachmentIDs = attachmentIDs
            store.addMaintenance(record)
            saving = false
            dismiss()
        }
    }
}
