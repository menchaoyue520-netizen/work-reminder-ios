import SwiftUI

// MARK: - 项目列表

struct ProjectListView: View {
    @EnvironmentObject private var store: AppStore
    @State private var filter: ProjectStatus? = .active
    @State private var query = ""
    @State private var showAdd = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                filterRow
                if filtered.isEmpty {
                    EmptyStateView(icon: "folder", title: "暂无项目",
                                   message: "建立项目后，把相关任务、设备和客户归到同一项目下跟踪进度")
                        .padding(.top, 24)
                } else {
                    ForEach(filtered) { project in
                        NavigationLink {
                            ProjectDetailView(projectID: project.id)
                        } label: {
                            projectRow(project)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .background(Theme.background)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "项目名称、负责人")
        .navigationTitle("项目档案")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack { ProjectEditView() }
        }
    }

    private var filtered: [Project] {
        var list = store.data.projects
        if let filter { list = list.filter { $0.status == filter } }
        if !query.trimmed.isEmpty {
            list = list.filter { $0.name.lowercased().contains(query.lowercased()) || $0.owner.lowercased().contains(query.lowercased()) }
        }
        return list
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("全部", active: filter == nil, color: Theme.accent) { filter = nil }
                ForEach(ProjectStatus.allCases) { status in
                    chip(status.label, active: filter == status, color: status.color) {
                        filter = status
                    }
                }
            }
        }
    }

    private func chip(_ title: String, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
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

    private func projectRow(_ project: Project) -> some View {
        let tasks = store.tasks(of: project.id)
        let done = tasks.filter { $0.status == .completed }.count
        let progress = tasks.isEmpty ? 0 : Double(done) / Double(tasks.count)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.primaryText)
                    Text([store.company(project.companyID)?.name, project.owner].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    StatusChip(text: project.status.label, color: project.status.color)
                    Text(project.stage.label).font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                }
            }
            ProgressBar(progress: progress, color: project.status.color)
            HStack {
                Text("任务 \(done)/\(tasks.count)").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                Spacer()
                let overdue = tasks.filter { $0.isOverdue }.count
                if overdue > 0 {
                    Text("逾期 \(overdue)").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.danger)
                }
                if let end = project.endDate {
                    Text("计划至 \(end.shortDate)").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - 项目详情

struct ProjectDetailView: View {
    @EnvironmentObject private var store: AppStore
    let projectID: UUID

    @State private var showEdit = false
    @State private var showAddTask = false
    @State private var showDeleteConfirm = false
    @State private var showStageSheet = false

    var body: some View {
        Group {
            if let project = store.project(projectID) {
                content(project)
            } else {
                EmptyStateView(icon: "folder", title: "项目不存在", message: "该项目可能已被删除")
            }
        }
        .background(Theme.background)
        .navigationTitle("项目详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showEdit = true } label: { Label("编辑项目", systemImage: "pencil") }
                    Button { showStageSheet = true } label: { Label("推进阶段", systemImage: "arrow.right.circle") }
                    Button { showAddTask = true } label: { Label("添加任务", systemImage: "plus.circle") }
                    Button(role: .destructive) { showDeleteConfirm = true } label: {
                        Label("删除项目", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showEdit) {
            if let project = store.project(projectID) {
                NavigationStack { ProjectEditView(project: project) }
            }
        }
        .sheet(isPresented: $showAddTask) {
            NavigationStack { TaskEditView(presetProject: projectID) }
        }
        .sheet(isPresented: $showStageSheet) {
            if let project = store.project(projectID) {
                StageSheet(project: project)
            }
        }
        .alert("删除该项目？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                store.deleteProject(id: projectID)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("项目任务与设备会解除项目关联但保留记录。")
        }
    }

    @ViewBuilder
    private func content(_ project: Project) -> some View {
        let tasks = store.tasks(of: project.id)
        let done = tasks.filter { $0.status == .completed }.count
        let open = tasks.filter { $0.isOpen }.count
        let overdue = tasks.filter { $0.isOverdue }.count
        let progress = tasks.isEmpty ? 0 : Double(done) / Double(tasks.count)

        ScrollView {
            VStack(spacing: 14) {
                CardContainer {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(project.name).font(.system(size: 20, weight: .bold))
                            Spacer()
                            StatusChip(text: project.status.label, color: project.status.color)
                        }
                        if let company = store.company(project.companyID) {
                            NavigationLink {
                                CompanyDetailView(companyID: company.id)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "building.2").font(.caption)
                                    Text(company.name).font(.caption.weight(.medium))
                                    Image(systemName: "chevron.right").font(.system(size: 9))
                                }
                                .foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                        }
                        ProgressBar(progress: progress, color: project.status.color)
                        HStack(spacing: 14) {
                            statText("已完成", "\(done)", Theme.success)
                            statText("未完成", "\(open)", Theme.accent)
                            statText("逾期", "\(overdue)", Theme.danger)
                            Spacer()
                            Text(project.stage.label).font(.caption.weight(.medium)).foregroundStyle(Theme.secondaryText)
                        }
                    }
                }

                stageCard(project)

                CardContainer(title: "项目信息", icon: "info.circle") {
                    VStack(spacing: 6) {
                        LabelValueRow(label: "负责人", value: project.owner)
                        LabelValueRow(label: "开始日期", value: project.startDate?.fullDate ?? "未设置")
                        LabelValueRow(label: "计划结束", value: project.endDate?.fullDate ?? "未设置")
                        LabelValueRow(label: "当前阶段", value: project.stage.label)
                        if !project.note.isEmpty {
                            LabelValueRow(label: "备注", value: project.note)
                        }
                    }
                }

                CardContainer(title: "项目任务（\(tasks.count)）", icon: "checklist") {
                    VStack(alignment: .leading, spacing: 8) {
                        if tasks.isEmpty {
                            Text("暂无任务，点「添加任务」创建并归属本项目")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                        ForEach(tasks.sorted(by: { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) })) { task in
                            TaskRowView(task: task)
                        }
                        Button {
                            showAddTask = true
                        } label: {
                            Label("添加任务", systemImage: "plus")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }

                let devices = store.data.devices.filter { $0.projectID == project.id }
                CardContainer(title: "项目设备（\(devices.count)）", icon: "bolt") {
                    VStack(alignment: .leading, spacing: 8) {
                        if devices.isEmpty {
                            Text("暂无关联设备").font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                        ForEach(devices) { device in
                            NavigationLink {
                                DeviceDetailView(deviceID: device.id)
                            } label: {
                                HStack {
                                    Text("\(device.brand) \(device.model)").font(.caption).foregroundStyle(Theme.primaryText)
                                    Spacer()
                                    Text(device.serialNumber).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.secondaryText)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 24)
        }
    }

    private func statText(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(color)
            Text(title).font(.system(size: 9)).foregroundStyle(Theme.secondaryText)
        }
    }

    private func stageCard(_ project: Project) -> some View {
        CardContainer(title: "阶段进度", icon: "point.topleft.down.curvedto.point.bottomright.up") {
            VStack(spacing: 8) {
                ForEach(Array(ProjectStage.allCases.enumerated()), id: \.offset) { index, stage in
                    HStack(spacing: 10) {
                        Image(systemName: index <= project.stage.index ? "checkmark.circle.fill" : "circle")
                            .font(.footnote)
                            .foregroundStyle(index <= project.stage.index ? Theme.success : Theme.tertiaryText)
                        Text(stage.label)
                            .font(.caption)
                            .foregroundStyle(index == project.stage.index ? Theme.primaryText : Theme.secondaryText)
                        Spacer()
                        if index == project.stage.index {
                            Text("当前")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Theme.accentSoft, in: Capsule())
                        }
                    }
                }
            }
        }
    }
}

struct StageSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let project: Project
    @State private var stage: ProjectStage
    @State private var status: ProjectStatus

    init(project: Project) {
        self.project = project
        _stage = State(initialValue: project.stage)
        _status = State(initialValue: project.status)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("当前阶段") {
                    Picker("阶段", selection: $stage) {
                        ForEach(ProjectStage.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .pickerStyle(.inline)
                }
                Section("项目状态") {
                    Picker("状态", selection: $status) {
                        ForEach(ProjectStatus.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                }
            }
            .navigationTitle("推进项目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var updated = project
                        updated.stage = stage
                        updated.status = status
                        store.updateProject(updated)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - 项目编辑

struct ProjectEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let existing: Project?
    @State private var draft: Project

    init(project: Project? = nil) {
        existing = project
        _draft = State(initialValue: project ?? Project(name: ""))
    }

    var body: some View {
        Form {
            Section("项目信息") {
                TextField("项目名称 *", text: $draft.name)
                TextField("负责人", text: $draft.owner)
            }
            Section("关联客户") {
                Picker("客户", selection: $draft.companyID) {
                    Text("未关联").tag(nil as UUID?)
                    ForEach(store.data.companies) { company in
                        Text(company.name).tag(Optional(company.id))
                    }
                }
            }
            Section("计划时间") {
                Toggle("设置开始日期", isOn: Binding(
                    get: { draft.startDate != nil },
                    set: { draft.startDate = $0 ? (draft.startDate ?? Date()) : nil }
                ))
                if let start = draft.startDate {
                    DatePicker("开始", selection: Binding(
                        get: { draft.startDate ?? start },
                        set: { draft.startDate = $0 }
                    ), displayedComponents: .date)
                }
                Toggle("设置计划结束", isOn: Binding(
                    get: { draft.endDate != nil },
                    set: { draft.endDate = $0 ? (draft.endDate ?? Date().addingDays(30)) : nil }
                ))
                if let end = draft.endDate {
                    DatePicker("结束", selection: Binding(
                        get: { draft.endDate ?? end },
                        set: { draft.endDate = $0 }
                    ), displayedComponents: .date)
                }
            }
            Section("阶段与状态") {
                Picker("阶段", selection: $draft.stage) {
                    ForEach(ProjectStage.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                Picker("状态", selection: $draft.status) {
                    ForEach(ProjectStatus.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
            }
            Section("备注") {
                TextEditor(text: $draft.note).frame(minHeight: 80)
            }
        }
        .navigationTitle(existing == nil ? "新建项目" : "编辑项目")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    guard !draft.name.trimmed.isEmpty else { return }
                    if existing == nil {
                        store.addProject(draft)
                    } else {
                        store.updateProject(draft)
                    }
                    dismiss()
                }
                .fontWeight(.semibold)
                .disabled(draft.name.trimmed.isEmpty)
            }
        }
    }
}

