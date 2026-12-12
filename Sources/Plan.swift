import Combine
import Darwin
import Foundation

enum PlanSlot: Hashable {
    case goal(String)
    case day(String)
}

enum PlanTaskStatus: Equatable {
    case pending
    case completed
    case incomplete

    var label: String {
        switch self {
        case .pending: "待办"
        case .completed: "已完成"
        case .incomplete: "未完成"
        }
    }

    var next: Self {
        switch self {
        case .pending: .completed
        case .completed: .incomplete
        case .incomplete: .pending
        }
    }
}

struct PlanTask: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var isDone = false
    var markedIncomplete: Bool?

    var status: PlanTaskStatus {
        get { isDone ? .completed : markedIncomplete == true ? .incomplete : .pending }
        set {
            isDone = newValue == .completed
            markedIncomplete = newValue == .incomplete ? true : nil
        }
    }
}

struct PlanDeadline: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var dueAt: Date
    var isDone = false
    var countdownEnabled: Bool?
    var link: URL?

    // Deadlines saved before this setting was introduced still count down.
    var showsCountdown: Bool { countdownEnabled ?? true }

    var dateLabel: String {
        dueAt.formatted(.dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN")))
    }

    static func webLink(_ text: String) -> URL? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: value),
              let scheme = parts.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = parts.host, !host.isEmpty else { return nil }
        return parts.url
    }
}

enum IdeaStatus: String, Codable, CaseIterable {
    case pending
    case testing
    case verified

    var label: String {
        switch self {
        case .pending: "待验证"
        case .testing: "验证中"
        case .verified: "已验证"
        }
    }
}

struct PlanIdea: Codable, Equatable, Identifiable {
    let id: UUID
    let createdAt: Date
    var title: String
    var status: IdeaStatus = .pending
    var verificationPlan = ""
    var verificationResult = ""

    init(title: String) {
        id = UUID()
        createdAt = .now
        self.title = title
    }

    func matches(status filter: IdeaStatus?, query: String) -> Bool {
        guard filter == nil || status == filter else { return false }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty || title.localizedStandardContains(term)
            || verificationPlan.localizedStandardContains(term)
            || verificationResult.localizedStandardContains(term)
    }
}

// Keep the match visible, even when it falls near the end of a long paragraph.
func matchingExcerpt(in text: String, term: String) -> String? {
    guard !term.isEmpty, let match = text.localizedStandardRange(of: term) else { return nil }
    let start = text[..<match.lowerBound].suffix(12).startIndex
    let excerpt = text[start...].prefix(140).replacingOccurrences(of: "\n", with: " ")
    return start == text.startIndex ? excerpt : "…" + excerpt
}

struct PlanMemo: Codable, Equatable, Identifiable {
    let id: UUID
    let createdAt: Date
    var text: String

    init(text: String) {
        id = UUID()
        createdAt = .now
        self.text = text
    }
}

struct DeadlineCountdown {
    let dueAt: Date
    let now: Date

    var isOverdue: Bool { now >= dueAt }
    var statusLabel: String { isOverdue ? "已超时" : "还剩" }
    var label: String { "\(statusLabel) \(durationLabel)" }

    var durationLabel: String {
        let remaining = dueAt.timeIntervalSince(now)
        let seconds = Int(isOverdue ? floor(-remaining) : ceil(remaining))
        let days = seconds / 86_400
        let clock = String(format: "%02d:%02d:%02d", seconds / 3_600 % 24, seconds / 60 % 60, seconds % 60)
        return days > 0 ? "\(days)天 \(clock)" : clock
    }
}

struct Plan: Codable, Equatable {
    private var goals: [String: [PlanTask]] = [:]
    private var days: [String: [PlanTask]] = [:]
    // Keep notes from older versions when saving the plan.
    private var notes: [String: String]?
    private var deadlines: [PlanDeadline]?
    private var ideas: [PlanIdea]?
    private var memos: [PlanMemo]?

    var deadlineItems: [PlanDeadline] {
        get { deadlines ?? [] }
        set { deadlines = newValue.isEmpty ? nil : newValue }
    }

    var orderedDeadlines: [PlanDeadline] {
        deadlineItems.sorted {
            if $0.isDone != $1.isDone { return !$0.isDone }
            return $0.dueAt < $1.dueAt
        }
    }

    var ideaItems: [PlanIdea] {
        get { ideas ?? [] }
        set { ideas = newValue.isEmpty ? nil : newValue }
    }

    var memoItems: [PlanMemo] {
        get { memos ?? [] }
        set { memos = newValue.isEmpty ? nil : newValue }
    }

    subscript(slot: PlanSlot) -> [PlanTask] {
        get {
            switch slot {
            case .goal(let key): goals[key, default: []]
            case .day(let key): days[key, default: []]
            }
        }
        set {
            switch slot {
            case .goal(let key): goals[key] = newValue.isEmpty ? nil : newValue
            case .day(let key): days[key] = newValue.isEmpty ? nil : newValue
            }
        }
    }
}

struct PlanDisk {
    let file: URL
    private static let planPath = "local.woxi.weekplan/计划.json"

    static func local() throws -> PlanDisk {
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: false
        )
        return PlanDisk(file: directory.appending(path: planPath))
    }

    func read() throws -> Plan {
        do {
            let bytes = try Data(contentsOf: file)
            return try JSONDecoder().decode(Plan.self, from: bytes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Plan()
        }
    }

    func write(_ plan: Plan) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let bytes = try encoder.encode(plan)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try bytes.write(to: file, options: .atomic)
    }

    func withWriteLock<T>(_ action: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        // Lock a sibling file so atomic replacements leave the lock in place.
        let lock = file.appendingPathExtension("lock")
        let descriptor = open(lock.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            guard errno == EINTR else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        return try action()
    }
}

@MainActor
final class PlanStore: ObservableObject {
    @Published private(set) var plan = Plan()
    @Published private(set) var isReady = false
    @Published private(set) var errorMessage: String?
    private let disk: () throws -> PlanDisk

    init(disk: @escaping () throws -> PlanDisk = PlanDisk.local) {
        self.disk = disk
        load()
    }

    func load() {
        do {
            plan = try disk().read()
            isReady = true
            errorMessage = nil
        } catch {
            isReady = false
            errorMessage = "无法读取本机计划。检查文件后可以重试。"
        }
    }

    func dismissSaveError() {
        if isReady { errorMessage = nil }
    }

    func save(_ text: String, in slot: PlanSlot, editing id: UUID?) -> Bool {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        guard let id else {
            return update(slot) { $0.append(PlanTask(title: title)) }
        }
        guard let task = plan[slot].first(where: { $0.id == id }) else {
            errorMessage = "这条任务已被删除。"
            return false
        }
        var edited = task
        edited.title = title
        return replace(task, with: edited, in: \.[slot], label: "任务")
    }

    func toggle(_ id: UUID, in slot: PlanSlot) {
        guard let isDone = plan[slot].first(where: { $0.id == id })?.isDone else { return }
        updateStatus(id, in: slot) { _ in isDone ? .pending : .completed }
    }

    func cycleStatus(_ id: UUID, in slot: PlanSlot) {
        updateStatus(id, in: slot) { $0.next }
    }

    private func updateStatus(_ id: UUID, in slot: PlanSlot, next: (PlanTaskStatus) -> PlanTaskStatus) {
        update(slot) { tasks in
            guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
            tasks[index].status = next(tasks[index].status)
        }
    }

    @discardableResult
    func remove(_ id: UUID, in slot: PlanSlot) -> Bool {
        guard let task = plan[slot].first(where: { $0.id == id }) else { return false }
        return replace(task, with: nil, in: \.[slot], label: "任务")
    }

    func saveDeadline(
        _ text: String, dueAt: Date, showsCountdown: Bool, link: URL? = nil, editing id: UUID?
    ) -> Bool {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        if let link, PlanDeadline.webLink(link.absoluteString) == nil { return false }
        let minute = Calendar.current.dateInterval(of: .minute, for: dueAt)?.start ?? dueAt
        guard let id else {
            let deadline = PlanDeadline(
                title: title, dueAt: minute, countdownEnabled: showsCountdown, link: link
            )
            return updateDeadlines { $0.append(deadline) }
        }
        guard let deadline = plan.deadlineItems.first(where: { $0.id == id }) else {
            errorMessage = "这条截止事项已被删除。"
            return false
        }
        var edited = deadline
        edited.title = title
        edited.dueAt = minute
        edited.countdownEnabled = showsCountdown
        edited.link = link
        return replace(deadline, with: edited, in: \.deadlineItems, label: "截止事项")
    }

    func toggleDeadline(_ id: UUID) {
        guard let isDone = plan.deadlineItems.first(where: { $0.id == id })?.isDone else { return }
        _ = updateDeadlines { deadlines in
            guard let index = deadlines.firstIndex(where: { $0.id == id }) else { return }
            deadlines[index].isDone = !isDone
        }
    }

    func removeDeadline(_ id: UUID) -> Bool {
        guard let original = plan.deadlineItems.first(where: { $0.id == id }) else { return false }
        return replace(original, with: nil, in: \.deadlineItems, label: "截止事项")
    }

    func addIdea(_ text: String, details: PlanIdea? = nil) -> Bool {
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        var idea = PlanIdea(title: title)
        if let details {
            idea.status = details.status
            idea.verificationPlan = details.verificationPlan
            idea.verificationResult = details.verificationResult
        }
        return save { $0.ideaItems.append(idea) }
    }

    func moveIdea(_ id: UUID, to targetID: UUID, matching status: IdeaStatus? = nil, query: String = "") -> Bool {
        guard id != targetID else { return false }

        var moved = false
        let saved = save { plan in
            var items = plan.ideaItems
            let slots = items.indices.filter { items[$0].matches(status: status, query: query) }
            var matchingIdeas = slots.map { items[$0] }
            guard let source = matchingIdeas.firstIndex(where: { $0.id == id }),
                  let target = matchingIdeas.firstIndex(where: { $0.id == targetID }) else { return }

            // The board displays this array in reverse, so the original target index
            // puts the dragged idea in the target row's visible position in either direction.
            let idea = matchingIdeas.remove(at: source)
            matchingIdeas.insert(idea, at: target)
            for (slot, item) in zip(slots, matchingIdeas) {
                items[slot] = item
            }
            plan.ideaItems = items
            moved = true
        }
        return saved && moved
    }

    func saveIdea(_ idea: PlanIdea, replacing original: PlanIdea) -> Bool {
        var updated = idea
        updated.title = idea.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !updated.title.isEmpty, updated.id == original.id else { return false }

        return replace(original, with: updated, in: \.ideaItems, label: " Idea ")
    }

    func removeIdea(_ id: UUID) -> Bool {
        guard let original = plan.ideaItems.first(where: { $0.id == id }) else { return false }
        return removeIdea(original)
    }

    func removeIdea(_ original: PlanIdea) -> Bool {
        replace(original, with: nil, in: \.ideaItems, label: " Idea ")
    }

    func addMemo(_ text: String) -> PlanMemo? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let memo = PlanMemo(text: text)
        return save { $0.memoItems.append(memo) } ? memo : nil
    }

    func saveMemo(_ text: String, replacing original: PlanMemo) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        var edited = original
        edited.text = text
        return replace(original, with: edited, in: \.memoItems, label: "随记")
    }

    func removeMemo(_ original: PlanMemo) -> Bool {
        replace(original, with: nil, in: \.memoItems, label: "随记")
    }

    // Compare against the copy read under the disk lock, including edits made in other windows.
    private func replace<Item: Identifiable & Equatable>(
        _ original: Item, with replacement: Item?,
        in items: WritableKeyPath<Plan, [Item]>, label: String
    ) -> Bool {
        var conflict = false
        let saved = save { plan in
            guard let index = plan[keyPath: items].firstIndex(where: { $0.id == original.id }),
                  plan[keyPath: items][index] == original else {
                conflict = true
                return
            }
            if let replacement {
                plan[keyPath: items][index] = replacement
            } else {
                plan[keyPath: items].remove(at: index)
            }
        }
        if conflict { errorMessage = "这条\(label)已在别处修改或删除，请重新打开。" }
        return saved && !conflict
    }

    private func updateDeadlines(_ change: (inout [PlanDeadline]) -> Void) -> Bool {
        save { change(&$0.deadlineItems) }
    }

    @discardableResult
    private func update(_ slot: PlanSlot, _ change: (inout [PlanTask]) -> Void) -> Bool {
        save { change(&$0[slot]) }
    }

    private func save(_ change: (inout Plan) -> Void) -> Bool {
        guard isReady else { return false }
        do {
            let disk = try disk()
            try disk.withWriteLock {
                let latest = try disk.read()
                var updated = latest
                change(&updated)
                if updated != latest { try disk.write(updated) }
                if plan != updated { plan = updated }
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = "保存失败。请检查本机计划文件和磁盘空间后重试。"
            return false
        }
    }
}
