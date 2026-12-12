import SwiftUI

enum ReadingStyle: Int, CaseIterable {
    case compact = 14, standard = 15, spacious = 16

    static let key = "RecordReadingStyle"

    var label: String {
        switch self {
        case .compact: "紧凑"
        case .standard: "标准"
        case .spacious: "宽松"
        }
    }

    var size: CGFloat { CGFloat(rawValue) }
    var lineGap: CGFloat { 4 + (size - 15) * 2 }
    var rowInset: CGFloat { 6 + (size - 15) }
    var itemInset: CGFloat { 13 + (size - 15) * 2 }
    var markSize: CGFloat { size + 2 }
    var caption: Font { .system(size: max(12, size - 3)) }
    var heading: Font { .system(size: size + 3, weight: .semibold) }
    var body: Font { .system(size: size) }
    var title: Font { .system(size: size, weight: .medium) }
}

extension EnvironmentValues {
    @Entry var readingStyle: ReadingStyle = .standard
}

struct ReadingPreferences: ViewModifier {
    @AppStorage(ReadingStyle.key) private var style = ReadingStyle.standard

    func body(content: Content) -> some View {
        content.environment(\.readingStyle, style)
    }
}

struct ReadingStyleMenu: View {
    @AppStorage(ReadingStyle.key) private var style = ReadingStyle.standard
    let palette: BoardPalette

    var body: some View {
        Menu {
            Picker("字号与间距", selection: $style) {
                ForEach(ReadingStyle.allCases, id: \.self) { option in
                    Text("\(option.label) · \(option.rawValue) 磅").tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Text(verbatim: "Aa")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(palette.muted)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("字号与间距")
        .accessibilityValue(style.label)
        .help("字号与间距（\(style.label)）")
    }
}

struct BoardCard: ViewModifier {
    let palette: BoardPalette

    func body(content: Content) -> some View {
        let border = RoundedRectangle(cornerRadius: 10)
        content
            .background(palette.surface)
            .clipShape(border)
            .overlay { border.strokeBorder(palette.line, lineWidth: 1) }
    }
}

struct BoardPalette {
    let dark: Bool
    var canvas: Color { color(0xF5F7FB, 0x191B20) }
    var surface: Color { color(0xFFFFFF, 0x202329) }
    var subtle: Color { color(0xF9FBFE, 0x252830) }
    var ink: Color { color(0x202936, 0xE8EBF0) }
    var muted: Color { color(0x637083, 0xACB6C6) }
    var line: Color { color(0xE2E7EF, 0x393E48) }
    var blueWash: Color { color(0xEAF1FF, 0x263454) }
    var accent: Color { color(0x255FDD, 0x96B8FF) }
    var checkBorder: Color { color(0x79818D, 0xA0A7B4) }
    var success: Color { color(0x15803D, 0x86EFAC) }
    var warning: Color { color(0xBC3538, 0xFF9FA5) }

    private func color(_ light: UInt32, _ darkValue: UInt32) -> Color {
        let hex = dark ? darkValue : light
        return Color(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }
}

struct BoardAddButton: View {
    let label: String
    let palette: BoardPalette
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: compact ? 12 : 15, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(width: compact ? 23 : 34, height: compact ? 23 : 34)
                .background(palette.blueWash, in: RoundedRectangle(cornerRadius: compact ? 6 : 9))
                .frame(minWidth: 28, minHeight: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

struct BoardError: View {
    @ObservedObject var store: PlanStore
    let palette: BoardPalette

    var body: some View {
        if let message = store.errorMessage {
            HStack {
                Label(message, systemImage: "exclamationmark.circle")
                Spacer(minLength: 0)
                if !store.isReady {
                    Button("重试", action: store.load)
                        .buttonStyle(.plain)
                        .fontWeight(.semibold)
                } else {
                    Button(action: store.dismissSaveError) {
                        Image(systemName: "xmark")
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭提示")
                }
            }
            .font(.system(size: 13))
            .foregroundStyle(palette.warning)
            .padding(9)
            .background(palette.warning.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

struct BoardEmptyState: View {
    let icon: String
    let message: String
    let palette: BoardPalette

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 25, weight: .regular))
                .foregroundStyle(palette.checkBorder)
                .accessibilityHidden(true)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(palette.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 42)
    }
}

struct PeriodNavigator: View {
    let palette: BoardPalette
    let label: String
    let previous: String
    let next: String
    let move: (Int) -> Void
    let reset: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", label: previous, offset: -1)
            Button(action: reset) {
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .padding(.horizontal, 7)
                    .frame(height: 28)
                    .contentShape(Rectangle())
            }
            arrow("chevron.right", label: next, offset: 1)
        }
        .buttonStyle(.plain)
        .padding(2)
        .modifier(BoardCard(palette: palette))
    }

    private func arrow(_ icon: String, label: String, offset: Int) -> some View {
        Button { move(offset) } label: {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.muted)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .help(label)
    }
}

struct BoardFilterButton: View {
    let label: String
    let selected: Bool
    let palette: BoardPalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? palette.accent : palette.muted)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(selected ? palette.blueWash : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct BoardSearchField: View {
    @Environment(\.readingStyle) private var reading
    let label: String
    let palette: BoardPalette
    @Binding var query: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 7) {
            Button { focus.wrappedValue = true } label: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(palette.muted)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("f", modifiers: .command)
            .accessibilityLabel(label)
            .help("搜索（⌘F）")
            TextField(label, text: $query)
                .textFieldStyle(.plain)
                .focused(focus)
                .accessibilityLabel(label)
                .onExitCommand {
                    query = ""
                    focus.wrappedValue = false
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    focus.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(palette.muted)
                .accessibilityLabel("清除搜索")
            }
        }
        .font(.system(size: reading.size - 1))
        .padding(.horizontal, 10)
        .frame(height: 34)
        .modifier(BoardCard(palette: palette))
        .overlay {
            if focus.wrappedValue {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(palette.accent.opacity(0.68), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct TaskMark: View {
    @Environment(\.readingStyle) private var reading
    let status: PlanTaskStatus
    let palette: BoardPalette
    var isGoal = false

    var body: some View {
        let color = switch status {
        case .completed: isGoal ? palette.accent : palette.success
        case .incomplete: palette.warning
        case .pending: palette.checkBorder
        }
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(color, lineWidth: 1.2)
            if status != .pending {
                Image(systemName: status == .completed ? "checkmark" : "xmark")
                    .font(.system(size: reading.markSize - 7, weight: .bold))
                    .foregroundStyle(color)
            }
        }
        .frame(width: reading.markSize, height: reading.markSize)
        .accessibilityLabel(status.label)
    }
}
