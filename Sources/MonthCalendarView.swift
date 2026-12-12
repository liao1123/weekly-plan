import SwiftUI

struct MonthCalendarView: View {
    @ObservedObject var store: PlanStore
    let openWeek: (Date) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.readingStyle) private var reading
    @State private var selected: Date
    @State private var today = Date.now

    private let calendar = PlanCalendar()
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 1), count: 7)
    private let weekdays = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    init(store: PlanStore, initialDate: Date, openWeek: @escaping (Date) -> Void) {
        self.store = store
        self.openWeek = openWeek
        _selected = State(initialValue: initialDate)
    }

    private var palette: BoardPalette { BoardPalette(dark: scheme == .dark) }
    private var selectedKey: String { calendar.dayKey(selected) }
    private var monthTitle: String {
        let month = calendar.calendar.dateComponents([.year, .month], from: selected)
        return "\(month.year!)年\(month.month!)月"
    }

    var body: some View {
        let deadlinesByDay = Dictionary(grouping: store.plan.deadlineItems) { calendar.dayKey($0.dueAt) }
        let grid = monthGrid(deadlinesByDay: deadlinesByDay)
        let dayDetails = details(deadlines: deadlinesByDay[selectedKey, default: []])

        VStack(alignment: .leading, spacing: 12) {
            header
                .padding(.horizontal, 18)
            if store.errorMessage != nil {
                BoardError(store: store, palette: palette)
                    .padding(.horizontal, 18)
            }
            ScrollView {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        grid.frame(minWidth: 420)
                        dayDetails.frame(width: 270)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        grid
                        dayDetails
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvas)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in today = .now }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(monthTitle)
                .font(reading.heading)
                .foregroundStyle(palette.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)

            DatePicker("跳到日期", selection: $selected, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .controlSize(.small)
                .environment(\.locale, Locale(identifier: "zh_CN"))

            PeriodNavigator(palette: palette, label: "今天", previous: "上个月", next: "下个月") { offset in
                if let date = calendar.calendar.date(byAdding: .month, value: offset, to: selected) {
                    selected = date
                }
            } reset: {
                selected = .now
                today = selected
            }
        }
    }

    private func monthGrid(deadlinesByDay: [String: [PlanDeadline]]) -> some View {
        let days = calendar.monthGridDates(for: selected)
        return VStack(spacing: 1) {
            HStack(spacing: 1) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(palette.subtle)
                }
            }
            LazyVGrid(columns: columns, spacing: 1) {
                ForEach(days, id: \.self) { date in
                    let key = calendar.dayKey(date)
                    dayCell(date, key: key, deadlines: deadlinesByDay[key, default: []].count)
                }
            }
        }
        .background(palette.line)
        .modifier(BoardCard(palette: palette))
    }

    private func dayCell(_ date: Date, key: String, deadlines: Int) -> some View {
        let tasks = store.plan[.day(key)].count
        let inMonth = calendar.calendar.isDate(date, equalTo: selected, toGranularity: .month)
        let isSelected = key == selectedKey
        let isToday = key == calendar.dayKey(today)

        return Button { selected = date } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text("\(calendar.calendar.component(.day, from: date))")
                        .font(.system(size: reading.size, weight: isSelected || isToday ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isToday || isSelected ? palette.accent : inMonth ? palette.ink : palette.muted)
                    if isToday {
                        Circle().fill(palette.accent).frame(width: 5, height: 5)
                    }
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    if tasks > 0 {
                        dayCount(tasks, symbol: "checklist", color: palette.accent)
                    }
                    if deadlines > 0 {
                        dayCount(deadlines, symbol: "clock", color: palette.warning)
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity)
            .frame(height: 50 + (reading.size - 15) * 3, alignment: .topLeading)
            .background(isSelected ? palette.blueWash : inMonth ? palette.surface : palette.subtle)
            .overlay {
                if isSelected {
                    Rectangle().strokeBorder(palette.accent.opacity(0.72), lineWidth: 1.5)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(calendar.shortDate(date)) \(calendar.weekday(date))")
        .accessibilityValue("\(tasks) 项待办，\(deadlines) 项 DDL")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func dayCount(_ count: Int, symbol: String, color: Color) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
            Text("\(count)").monospacedDigit()
        }
        .foregroundStyle(color)
    }

    private func details(deadlines: [PlanDeadline]) -> some View {
        let tasks = store.plan[.day(selectedKey)]
        let goals = store.plan[.goal(calendar.dayKey(calendar.weekStart(for: selected)))]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(calendar.shortDate(selected))
                .font(.system(size: reading.size + 6, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(calendar.weekday(selected))
                    .font(.system(size: 13))
                    .foregroundStyle(palette.muted)

                Spacer(minLength: 8)
                Button { openWeek(selected) } label: {
                    Label("打开所在周", systemImage: "arrow.right")
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.accent)
            }
            Divider()
            VStack(alignment: .leading, spacing: 15) {
                if !deadlines.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        section("DDL", icon: "clock")
                        ForEach(deadlines.sorted { $0.dueAt < $1.dueAt }) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .lineSpacing(reading.lineGap)
                                    .strikethrough(item.isDone)
                                    .foregroundStyle(item.isDone ? palette.muted : palette.ink)
                                Text(item.dueAt.formatted(.dateTime.hour().minute().locale(Locale(identifier: "zh_CN"))))
                                    .font(.system(size: 12))
                                    .foregroundStyle(palette.muted)
                            }
                        }
                    }
                }
                taskSection("当天待办", icon: "checklist", tasks: tasks)
                if !goals.isEmpty {
                    taskSection("所在周目标", icon: "flag", tasks: goals, isGoal: true)
                }
            }
            .font(reading.body)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .modifier(BoardCard(palette: palette))
    }

    private func taskSection(_ title: String, icon: String, tasks: [PlanTask], isGoal: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: reading.rowInset + 4) {
            section(title, icon: icon)
            if tasks.isEmpty {
                Text("暂无待办").foregroundStyle(palette.muted)
            }
            ForEach(tasks) { task in
                HStack(alignment: .top, spacing: 7) {
                    TaskMark(status: task.status, palette: palette, isGoal: isGoal)
                        .padding(.top, 1)
                    Text(task.title)
                        .strikethrough(task.isDone)
                        .lineSpacing(reading.lineGap)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(task.isDone ? palette.muted : palette.ink)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func section(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(palette.accent)
            .accessibilityAddTraits(.isHeader)
    }
}
