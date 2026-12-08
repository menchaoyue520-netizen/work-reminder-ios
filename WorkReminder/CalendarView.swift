import SwiftUI

enum CalMode: String, CaseIterable, Identifiable {
    case month = "月"
    case week = "周"
    case day = "日"

    var id: String { rawValue }
}

struct CalendarScreen: View {
    @EnvironmentObject private var store: AppStore

    @State private var mode: CalMode = .month
    @State private var month: Date = Date().dayStart
    @State private var selected: Date = Date().dayStart
    @State private var showAdd = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    modePicker
                    if mode == .month {
                        monthCard
                        dayList(for: selected, showHeader: true)
                    } else if mode == .week {
                        weekCard
                    } else {
                        dayList(for: selected, showHeader: true)
                    }
                }
                .padding(16)
                .padding(.bottom, 20)
            }
            .background(Theme.background)
            .navigationTitle("日历")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                NavigationStack {
                    TaskEditView(presetDue: defaultDueDate)
                }
            }
        }
    }

    private var defaultDueDate: Date {
        Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: selected) ?? selected
    }

    private var modePicker: some View {
        Picker("视图", selection: $mode) {
            ForEach(CalMode.allCases) { item in
                Text(item.rawValue).tag(item)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: 月视图

    private var monthCard: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    month = Calendar.current.date(byAdding: .month, value: -1, to: month) ?? month
                    month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: month)) ?? month
                } label: {
                    Image(systemName: "chevron.left").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)

                Spacer()
                Text(DateFmt.monthTitle.string(from: month))
                    .font(.system(size: 17, weight: .semibold))
                Spacer()

                Button {
                    month = Calendar.current.date(byAdding: .month, value: 1, to: month) ?? month
                } label: {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)

            HStack(spacing: 0) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { day in
                    Text(day)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 3) {
                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func dayCell(_ day: Date) -> some View {
        let tasks = store.tasks(on: day)
        let isSelected = day.isSameDay(as: selected)
        let isToday = day.isSameDay(as: Date())
        let hasOverdue = tasks.contains { $0.isOverdue }

        return Button {
            selected = day
            month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: day)) ?? month
        } label: {
            VStack(spacing: 2) {
                Text("\(Calendar.current.component(.day, from: day))")
                    .font(.system(size: 14, weight: isSelected ? .bold : .regular, design: .rounded))
                    .foregroundStyle(isSelected ? .white : (isToday ? Theme.accent : Theme.primaryText))
                if tasks.isEmpty {
                    Color.clear.frame(height: 4)
                } else {
                    HStack(spacing: 2) {
                        ForEach(0..<min(tasks.count, 3), id: \.self) { _ in
                            Circle()
                                .fill(hasOverdue ? Theme.danger : (isSelected ? Color.white.opacity(0.9) : Theme.accent))
                                .frame(width: 4, height: 4)
                        }
                    }
                    .frame(height: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(isSelected ? Theme.accent : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var monthDays: [Date?] {
        let cal = Calendar.current
        guard let first = cal.date(from: cal.dateComponents([.year, .month], from: month)) else { return [] }
        let offset = (cal.component(.weekday, from: first) + 5) % 7
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        var days: [Date?] = Array(repeating: nil, count: offset)
        for index in 0..<count {
            days.append(first.addingDays(index))
        }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }

    // MARK: 周视图

    private var weekCard: some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    selected = selected.addingDays(-7)
                } label: {
                    Image(systemName: "chevron.left").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                Spacer()
                Text(weekTitle)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    selected = selected.addingDays(7)
                } label: {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }

            ForEach(weekDays, id: \.self) { day in
                weekRow(day)
                if day != weekDays.last { Divider() }
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var weekDays: [Date] {
        let cal = Calendar.current
        let offset = (cal.component(.weekday, from: selected) + 5) % 7
        let start = selected.addingDays(-offset)
        return (0..<7).map { start.addingDays($0) }
    }

    private var weekTitle: String {
        guard let first = weekDays.first, let last = weekDays.last else { return "" }
        return "\(first.shortDate) - \(last.shortDate)"
    }

    private func weekRow(_ day: Date) -> some View {
        let tasks = store.tasks(on: day)
        return Button {
            selected = day
            mode = .day
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 1) {
                    Text("\(Calendar.current.component(.day, from: day))")
                        .font(.system(size: 16, weight: day.isSameDay(as: Date()) ? .bold : .medium, design: .rounded))
                        .foregroundStyle(day.isSameDay(as: Date()) ? Theme.accent : Theme.primaryText)
                    Text(day.weekdayText.replacingOccurrences(of: "周", with: ""))
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(width: 34)

                VStack(alignment: .leading, spacing: 3) {
                    if tasks.isEmpty {
                        Text("无任务").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                    } else {
                        ForEach(tasks.prefix(2)) { task in
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(task.isOverdue ? Theme.danger : (task.status == .completed ? Theme.success : Theme.accent))
                                    .frame(width: 5, height: 5)
                                Text(task.title)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(task.status == .completed ? Theme.secondaryText : Theme.primaryText)
                                    .lineLimit(1)
                            }
                        }
                        if tasks.count > 2 {
                            Text("+\(tasks.count - 2) 项")
                                .font(.system(size: 9))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                    }
                }
                Spacer()
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: 日清单

    private func dayList(for day: Date, showHeader: Bool) -> some View {
        let tasks = store.tasks(on: day)
        return VStack(alignment: .leading, spacing: 10) {
            if showHeader {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(day.shortDate) \(day.weekdayText)")
                            .font(.system(size: 16, weight: .semibold))
                        Text(day.isSameDay(as: Date()) ? "今天" : "\(tasks.filter { $0.isOpen }.count) 项未完成")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    Button {
                        showAdd = true
                    } label: {
                        Label("添加", systemImage: "plus")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Theme.accentSoft, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 2)
            }

            if tasks.isEmpty {
                EmptyStateView(icon: "calendar", title: "这一天暂无任务", message: "点右上角加号，把工作安排到这一天")
            } else {
                ForEach(tasks) { task in
                    TaskRowView(task: task)
                }
            }
        }
    }
}
