import AppKit
import Combine
import SwiftUI

struct BoardView: View {
    @ObservedObject var store: PlanStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.readingStyle) private var reading
    @State private var now: Date
    @State private var selectedWeek: Date?
    @State private var weekPosition = WeekPosition(date: nil)
    @State private var calendarDate: Date?
    @State private var section = BoardSection.week
    @State private var openedSections: Set<BoardSection> = []
    @State private var goalsCollapsed = false
    @State private var draft: Draft?
    @State private var pendingDeletion: TaskDeletion?
    @State private var dailyWidth: CGFloat = 522
    @GestureState private var dateColumnDrag: CGFloat?
    @AppStorage("WeekPlanDateColumnShare") private var dateColumnShare = 0.07

    private let calendar = PlanCalendar()
    private let midnight = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
    private let timeZoneChange = NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
    private let activation = NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)

    init(store: PlanStore, now: Date = .now) {
        self.store = store
        _now = State(initialValue: now)
    }

    private var palette: BoardPalette { BoardPalette(dark: scheme == .dark) }
    private var dates: [Date] { calendar.dates(inWeekOf: selectedWeek ?? now) }
    private var weekStart: Date { calendar.weekStart(for: selectedWeek ?? now) }
    private var weekKey: String { calendar.dayKey(weekStart) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                ForEach(Array(BoardSection.allCases.enumerated()), id: \.element) { index, item in
                    BoardTab(item: item, selected: section == item, palette: palette) {
                        selectSection(item)
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    .help("\(item.rawValue)（⌘\(index + 1)）")
                }
                Rectangle().fill(palette.line)
                    .frame(width: 1, height: 18)
                    .padding(.horizontal, 4)
                ReadingStyleMenu(palette: palette)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(palette.surface)
            .overlay(alignment: .bottom) { rule }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("计划栏目")

            ZStack {
                // Keep opened sections mounted to preserve position and drafts.
                sectionContent(weekBoard, in: .week)
                if let calendarDate {
                    sectionContent(
                        MonthCalendarView(store: store, initialDate: calendarDate, openWeek: jumpToDay),
                        in: .month
                    )
                }
                if openedSections.contains(.deadlines) {
                    sectionContent(
                        DeadlineBoard(store: store, palette: palette, isActive: section == .deadlines),
                        in: .deadlines
                    )
                }
                if openedSections.contains(.ideas) {
                    sectionContent(IdeaBoard(store: store, isActive: section == .ideas), in: .ideas)
                }
                if openedSections.contains(.memos) {
                    sectionContent(MemoBoard(store: store, palette: palette, isActive: section == .memos), in: .memos)
                }
            }
        }
        .background(palette.canvas)
        .onReceive(midnight) { _ in refreshDate() }
        .onReceive(timeZoneChange) { _ in refreshDate() }
        .onReceive(activation) { _ in refreshDate() }
    }

    private func sectionContent<Content: View>(_ content: Content, in item: BoardSection) -> some View {
        let visible = section == item
        return content
            .opacity(visible ? 1 : 0)
            .disabled(!visible)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }

    private func refreshDate() {
        let current = Date.now
        if selectedWeek == nil, weekStart != calendar.weekStart(for: current) {
            if draft != nil {
                // Keep the original week visible until the in-progress edit is finished.
                selectedWeek = weekStart
            } else {
                weekPosition = WeekPosition(date: nil)
            }
        }
        now = current
    }

    private func selectSection(_ item: BoardSection) {
        guard item != section else { return }
        if section == .week, !finishEditing() { return }
        if item == .month, calendarDate == nil {
            calendarDate = weekPosition.date ?? selectedWeek ?? now
        }
        openedSections.insert(item)
        section = item
    }

    private var weekBoard: some View {
        VStack(spacing: 0) {
            header
            if store.errorMessage != nil {
                BoardError(store: store, palette: palette)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        goals
                            .id("goals")
                        daily
                    }
                    .disabled(!store.isReady)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
                }
                .defaultScrollAnchor(.top)
                .onChange(of: weekPosition.id) { _, _ in
                    let anchor = weekPosition.date.map(calendar.dayKey) ?? "goals"
                    proxy.scrollTo(anchor, anchor: .top)
                }
                .onChange(of: draft?.id) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
        .alert("删除这条任务？", isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        ), presenting: pendingDeletion) { selection in
            Button(selection.label, role: .destructive) {
                guard store.remove(selection.task, in: selection.slot) else { return }
                // Leave other drafts, including a conflicting copy of this task, intact.
                if draft?.slot == selection.slot, draft?.taskID == selection.task.id,
                   draft?.original?.title == selection.task.title {
                    draft = nil
                }
            }
            Button("取消", role: .cancel) {}
        } message: { selection in
            Text(verbatim: selection.preview)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(calendar.weekTitle(from: weekStart, to: dates[6]))
                .font(reading.heading)
                .monospacedDigit()
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 6)

            Button {
                jumpToDay(.now)
            } label: {
                Label("今天", systemImage: "scope")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .frame(height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("定位到今天的待办")

            PeriodNavigator(palette: palette, label: "本周", previous: "上一周", next: "下一周", move: moveWeek) {
                guard finishEditing() else { return }
                selectedWeek = nil
                weekPosition = WeekPosition(date: nil)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var goals: some View {
        let slot = PlanSlot.goal(weekKey)
        let tasks = store.plan[slot]
        let expanded = !goalsCollapsed || draft?.slot == slot
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    if draft?.slot == slot, !finishEditing() { return }
                    goalsCollapsed = expanded
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "flag")
                            .foregroundStyle(palette.accent)
                        Text("本周目标")
                        if !tasks.isEmpty {
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.muted)
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.ink)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(tasks.isEmpty)
                .accessibilityLabel(tasks.isEmpty ? "本周目标" : expanded ? "收起本周目标" : "展开本周目标")
                Spacer(minLength: 4)
                progress(tasks)
                addTaskButton(in: slot, label: "添加周目标")
            }
            .padding(.leading, 13)
            .padding(.trailing, 8)
            .padding(.vertical, 5)
            .background(palette.subtle)

            if expanded, !tasks.isEmpty || draft?.slot == slot {
                rule
                taskList(in: slot)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
            }
        }
        .modifier(BoardCard(palette: palette))
    }

    private var daily: some View {
        let tasks = dates.flatMap { store.plan[.day(calendar.dayKey($0))] }
        let savedWidth = DateColumnWidth(available: dailyWidth, share: dateColumnShare)
        let dateWidth = savedWidth.adjusting(by: dateColumnDrag ?? 0).width
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("日期")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .padding(.leading, 12)
                    .frame(width: dateWidth, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet").foregroundStyle(palette.accent)
                        Text("每日安排")
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.ink)
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    progress(tasks)
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 38)
            .background(palette.subtle)

            ForEach(dates, id: \.self) { date in
                rule
                dayRow(date, dateWidth: dateWidth).id(calendar.dayKey(date))
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(BoardCard(palette: palette))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { dailyWidth = $0 }
        .overlay(alignment: .leading) {
            dateDivider(savedWidth: savedWidth, dateWidth: dateWidth)
                .offset(x: dateWidth - ColumnResizeHandle.hitWidth / 2)
        }
    }

    private func dateDivider(savedWidth: DateColumnWidth, dateWidth: CGFloat) -> some View {
        ColumnResizeHandle(palette: palette, dragging: dateColumnDrag != nil)
        .gesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .updating($dateColumnDrag) { value, distance, _ in
                    distance = value.translation.width
                }
                .onEnded { value in
                    dateColumnShare = savedWidth.adjusting(by: value.translation.width).share
                }
        )
        .help("拖动调整列宽")
        .accessibilityLabel("日期列宽")
        .accessibilityValue("\(Int(dateWidth.rounded())) 点")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                dateColumnShare = savedWidth.adjusting(by: 12).share
            case .decrement:
                dateColumnShare = savedWidth.adjusting(by: -12).share
            @unknown default:
                break
            }
        }
    }

    @ViewBuilder
    private func progress(_ tasks: [PlanTask]) -> some View {
        if !tasks.isEmpty {
            let completed = tasks.filter(\.isDone).count
            HStack(spacing: 7) {
                Capsule()
                    .fill(palette.line)
                    .overlay(alignment: .leading) {
                        GeometryReader { bar in
                            Capsule()
                                .fill(completed == tasks.count ? palette.success : palette.accent)
                                .frame(width: bar.size.width * CGFloat(completed) / CGFloat(tasks.count))
                        }
                    }
                    .frame(minWidth: 14, idealWidth: 48, maxWidth: 48)
                    .frame(height: 5)
                Text("\(completed)/\(tasks.count)")
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(palette.muted)
                    .fixedSize()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("已完成 \(completed)/\(tasks.count)")
        }
    }

    private func dayRow(_ date: Date, dateWidth: CGFloat) -> some View {
        let key = calendar.dayKey(date)
        let slot = PlanSlot.day(key)
        let isToday = key == calendar.dayKey(now)
        return HStack(alignment: .top, spacing: 0) {
            dayLabel(date, isToday: isToday)
                .frame(width: dateWidth, alignment: .leading)
            taskList(in: slot)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            if draft?.slot != slot || draft?.mode == .inline {
                addTaskButton(in: slot, label: "为\(calendar.weekday(date))添加待办")
                    .padding(.trailing, 8)
                    .padding(.top, store.plan[slot].isEmpty ? 13 : reading.rowInset + 2)
            }
        }
        .frame(minHeight: 54, alignment: .topLeading)
        .background(alignment: .leading) {
            (isToday ? palette.blueWash : palette.subtle).frame(width: dateWidth)
        }
        .background(isToday ? palette.blueWash.opacity(0.24) : palette.surface)
        .overlay(alignment: .leading) {
            if isToday {
                Rectangle().fill(palette.accent).frame(width: 3)
            }
        }
    }

    private func dayLabel(_ date: Date, isToday: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(calendar.weekday(date))
                    .font(.system(size: 12, weight: .medium))
                if isToday {
                    Text("今天")
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(palette.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                }
            }
            .foregroundStyle(isToday ? palette.accent : palette.muted)
            Text(calendar.shortDate(date))
                .font(.system(size: reading.size + 1, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isToday ? palette.accent : palette.ink)
        }
        .padding(.leading, 10)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func taskList(in slot: PlanSlot) -> some View {
        let tasks = store.plan[slot]
        let active = draft?.slot == slot ? draft : nil
        let conflict = active?.hasConflict(in: tasks) == true
        return VStack(alignment: .leading, spacing: 1) {
            ForEach(tasks) { task in
                if let draft = active, draft.taskID == task.id, !conflict {
                    if draft.mode == .inline {
                        inlineEditor(draft, task: task)
                    } else {
                        editor(draft, task: task)
                    }
                } else {
                    taskRow(task, slot: slot)
                }
            }

            if let active, active.taskID == nil || conflict {
                editor(active, saveCopy: conflict)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addTaskButton(in slot: PlanSlot, label: String) -> some View {
        BoardAddButton(label: label, palette: palette, compact: true) {
            if case .goal = slot { goalsCollapsed = false }
            beginEditing(slot: slot, task: nil)
        }
        .disabled(draft?.slot == slot && draft?.taskID == nil)
    }

    private func taskRow(_ task: PlanTask, slot: PlanSlot) -> some View {
        let write = { beginEditing(slot: slot, task: task, mode: .inline) }
        let editDetails = { beginEditing(slot: slot, task: task) }
        let clicks = TapGesture(count: 2).exclusively(before: TapGesture())
        return HStack(alignment: .top, spacing: 6) {
            taskStatusControl(task, slot: slot)

            Text(task.title)
                .font(reading.body)
                .foregroundStyle(task.isDone ? palette.muted : palette.ink)
                .strikethrough(task.isDone)
                .lineSpacing(reading.lineGap)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .padding(.vertical, reading.rowInset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(clicks.onEnded { click in
                    switch click {
                    case .first: editDetails()
                    case .second: write()
                    }
                })
                .focusable(interactions: .activate)
                .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                    write()
                    return .handled
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { write() }
                .accessibilityAction(named: Text("详细编辑"), editDetails)
                .help("单击续写，双击详细编辑")

            deleteButton(for: task, in: slot)
        }
        .buttonStyle(.plain)
    }

    private func deleteButton(for task: PlanTask, in slot: PlanSlot) -> some View {
        let selection = TaskDeletion(task: task, slot: slot)
        return TaskDeleteButton(selection: selection, palette: palette) {
            pendingDeletion = selection
        }
    }

    @ViewBuilder
    private func taskStatusControl(_ task: PlanTask, slot: PlanSlot) -> some View {
        switch slot {
        case .day:
            Button {
                store.cycleStatus(task.id, in: slot)
            } label: {
                TaskMark(status: task.status, palette: palette)
                    .frame(width: 28, height: reading.size * 1.3 + reading.rowInset * 2)
                    .contentShape(Rectangle())
            }
            .help("点按切换待办状态")
            .accessibilityLabel("切换待办状态：\(task.title)")
            .accessibilityValue(task.status.label)
        case .goal:
            Button {
                store.toggle(task.id, in: slot)
            } label: {
                TaskMark(status: task.isDone ? .completed : .pending, palette: palette, isGoal: true)
                    .frame(width: 28, height: reading.size * 1.3 + reading.rowInset * 2)
                    .contentShape(Rectangle())
            }
            .help(task.isDone ? "取消完成" : "标记完成")
            .accessibilityLabel(task.isDone ? "取消完成：\(task.title)" : "标记完成：\(task.title)")
        }
    }

    private func inlineEditor(_ active: Draft, task: PlanTask) -> some View {
        HStack(alignment: .top, spacing: 3) {
            taskStatusControl(task, slot: active.slot)
            InlineTaskEditor(
                text: draftText(for: active),
                onSave: {
                    // Opening the alert can move focus out of the inline editor.
                    guard pendingDeletion == nil else { return }
                    if draft?.id == active.id, draft?.mode == .inline { _ = finishEditing() }
                },
                onCancel: {
                    if draft?.id == active.id { draft = nil }
                },
                onDetails: {
                    if draft?.id == active.id { draft?.mode = .details }
                }
            )
            .padding(.vertical, reading.rowInset)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.surface)
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(palette.accent.opacity(0.65), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .help("回车保存，双击详细编辑")

            deleteButton(for: task, in: active.slot)
                .padding(.leading, 3)
        }
        .buttonStyle(.plain)
        .id(active.id)
    }

    private func draftText(for active: Draft) -> Binding<String> {
        Binding(
            get: { draft?.id == active.id ? draft?.text ?? active.text : active.text },
            set: { if draft?.id == active.id { draft?.text = $0 } }
        )
    }

    private func editor(_ active: Draft, task: PlanTask? = nil, saveCopy: Bool = false) -> some View {
        DraftEditor(
            text: draftText(for: active),
            palette: palette,
            placeholder: "输入任务内容",
            fieldLabel: active.taskID == nil ? "新增任务" : "编辑任务",
            saveLabel: saveCopy ? "另存为新任务" : active.taskID == nil ? "添加" : "保存",
            onSave: { _ = finishEditing(saveCopy: saveCopy) },
            onCancel: { draft = nil },
            onDelete: task.map { task in
                { pendingDeletion = TaskDeletion(task: task, slot: active.slot) }
            }
        )
        .id(active.id)
    }

    private func moveWeek(_ offset: Int) {
        guard finishEditing() else { return }
        let target = calendar.week(from: weekStart, offset: offset)
        weekPosition = WeekPosition(date: nil)
        selectedWeek = target == calendar.weekStart(for: now) ? nil : target
    }

    private func jumpToDay(_ date: Date) {
        guard finishEditing() else { return }
        let target = calendar.weekStart(for: date)
        selectedWeek = target == calendar.weekStart(for: now) ? nil : target
        weekPosition = WeekPosition(date: date)
        section = .week
    }

    private func beginEditing(slot: PlanSlot, task: PlanTask?, mode: Draft.Mode = .details) {
        guard store.isReady, finishEditing() else { return }
        draft = Draft(slot: slot, original: task, text: task?.title ?? "", mode: mode)
    }

    @discardableResult
    private func finishEditing(saveCopy: Bool = false) -> Bool {
        guard let draft else { return true }
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty && (saveCopy || text != draft.original?.title) {
            guard saveCopy || !draft.hasConflict(in: store.plan[draft.slot]) else { return false }
            guard store.save(text, in: draft.slot, editing: saveCopy ? nil : draft.taskID) else { return false }
        }
        self.draft = nil
        return true
    }

    private var rule: some View {
        Rectangle().fill(palette.line).frame(height: 1)
    }
}

private struct WeekPosition: Identifiable {
    let id = UUID()
    let date: Date?
}

private enum BoardSection: String, CaseIterable {
    case week = "周计划"
    case month = "月计划"
    case deadlines = "DDL"
    case ideas = "Idea"
    case memos = "随记"

    var symbol: String {
        switch self {
        case .week: "checklist"
        case .month: "calendar"
        case .deadlines: "clock"
        case .ideas: "lightbulb"
        case .memos: "square.and.pencil"
        }
    }
}

private struct BoardTab: View {
    let item: BoardSection
    let selected: Bool
    let palette: BoardPalette
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .medium))
                Text(item.rawValue)
                    .font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }
            .foregroundStyle(selected ? palette.accent : palette.muted)
            .frame(maxWidth: .infinity, minHeight: 33)
            .background(selected ? palette.blueWash : hovering ? palette.canvas : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(item.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct Draft: Identifiable {
    enum Mode {
        case inline
        case details
    }

    let id = UUID()
    let slot: PlanSlot
    let original: PlanTask?
    var taskID: UUID? { original?.id }
    var text: String
    var mode: Mode

    func hasConflict(in tasks: [PlanTask]) -> Bool {
        guard let original else { return false }
        return tasks.first { $0.id == original.id }?.title != original.title
    }
}

private struct TaskDeletion {
    let task: PlanTask
    let slot: PlanSlot

    var label: String {
        switch slot {
        case .goal: "删除周目标"
        case .day: "删除待办"
        }
    }

    var preview: String {
        let title = task.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return title.count > 80 ? String(title.prefix(80)) + "…" : title
    }
}

private struct TaskDeleteButton: View {
    @Environment(\.readingStyle) private var reading
    @State private var hovering = false
    let selection: TaskDeletion
    let palette: BoardPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "trash")
                .font(.system(size: 13))
                .foregroundStyle(hovering ? palette.warning : palette.muted)
                .frame(width: 23, height: 23)
                .background(hovering ? palette.warning.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 6))
                .frame(width: 28, height: max(28, reading.size * 1.3 + reading.rowInset * 2))
                .contentShape(Rectangle())
        }
        .onHover { hovering = $0 }
        .help(selection.label)
        .accessibilityLabel("\(selection.label)：\(selection.task.title)")
    }
}

private struct DateColumnWidth {
    private static let dateMinimum: CGFloat = 82
    private static let tasksMinimum: CGFloat = 210
    private let extra: CGFloat
    private(set) var share: Double

    init(available: CGFloat, share: Double) {
        extra = max(0, available - Self.dateMinimum - Self.tasksMinimum)
        self.share = min(max(0, share), 1)
    }

    var width: CGFloat { Self.dateMinimum + extra * CGFloat(share) }

    func adjusting(by distance: CGFloat) -> Self {
        guard extra > 0 else { return self }
        var result = self
        result.share = min(max(0, share + Double(distance / extra)), 1)
        return result
    }
}

private struct ColumnResizeHandle: View {
    static let hitWidth: CGFloat = 12
    let palette: BoardPalette
    let dragging: Bool
    @State private var hovering = false

    var body: some View {
        Rectangle()
            .fill(hovering || dragging ? palette.accent : palette.line)
            .frame(width: hovering || dragging ? 2 : 1)
            .frame(width: Self.hitWidth)
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if !inside {
                    NSCursor.arrow.set()
                } else if #available(macOS 15.0, *) {
                    NSCursor.columnResize.set()
                } else {
                    NSCursor.resizeLeftRight.set()
                }
            }
    }
}

private struct DraftEditor: View {
    @Environment(\.readingStyle) private var reading
    @Binding var text: String
    @FocusState private var focused: Bool
    let palette: BoardPalette
    let placeholder: String
    let fieldLabel: String
    let saveLabel: String
    let onSave: () -> Void
    let onCancel: () -> Void
    var onDelete: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            TextField(placeholder, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(reading.body)
                .lineSpacing(reading.lineGap)
                .lineLimit(2...6)
                .focused($focused)
                .foregroundStyle(palette.ink)
                .accessibilityLabel(fieldLabel)

            HStack(spacing: 10) {
                if let onDelete {
                    Button("删除", role: .destructive, action: onDelete)
                        .buttonStyle(.plain)
                        .foregroundStyle(palette.warning)
                }
                Spacer()
                Button("取消", action: onCancel)
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.muted)
                Button(saveLabel, action: onSave)
                    .buttonStyle(.borderedProminent)
                    .tint(palette.accent)
                    .keyboardShortcut(.return, modifiers: [.command])
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .help("⌘↩ 保存")
            }
            .controlSize(.small)
            .font(.system(size: 13))
        }
        .padding(8)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6).strokeBorder(palette.accent.opacity(0.65), lineWidth: 1)
        }
        .padding(.vertical, 3)
        .task {
            await Task.yield()
            if !Task.isCancelled { focused = true }
        }
        .onExitCommand(perform: onCancel)
    }
}
