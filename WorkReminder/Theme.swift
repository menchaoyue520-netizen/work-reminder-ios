import SwiftUI

enum Theme {
    static let accent = Color(red: 0.11, green: 0.42, blue: 0.93)
    static let accentSoft = Color(red: 0.91, green: 0.95, blue: 1.00)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let primaryText = Color(uiColor: .label)
    static let secondaryText = Color(uiColor: .secondaryLabel)
    static let tertiaryText = Color(uiColor: .tertiaryLabel)
    static let separator = Color(uiColor: .separator)
    static let danger = Color(red: 0.83, green: 0.20, blue: 0.18)
    static let warning = Color(red: 0.94, green: 0.55, blue: 0.08)
    static let success = Color(red: 0.11, green: 0.60, blue: 0.34)
    static let purple = Color(red: 0.48, green: 0.34, blue: 0.86)
}

extension Priority {
    var color: Color {
        switch self {
        case .low: return Theme.tertiaryText
        case .normal: return Theme.accent
        case .high: return Theme.warning
        case .urgent: return Theme.danger
        }
    }

    var icon: String {
        switch self {
        case .low: return "arrow.down"
        case .normal: return "equal"
        case .high: return "arrow.up"
        case .urgent: return "exclamationmark.2"
        }
    }
}

extension TaskStatus {
    var color: Color {
        switch self {
        case .pending: return Theme.accent
        case .inProgress: return Theme.purple
        case .postponed: return Theme.warning
        case .completed: return Theme.success
        case .archived: return Theme.secondaryText
        case .cancelled: return Theme.danger
        }
    }
}

extension DeviceStatus {
    var color: Color {
        switch self {
        case .normal: return Theme.success
        case .warning: return Theme.warning
        case .fault: return Theme.danger
        case .repairing: return Theme.accent
        case .disabled: return Theme.secondaryText
        }
    }
}

extension ProjectStatus {
    var color: Color {
        switch self {
        case .active: return Theme.accent
        case .paused: return Theme.warning
        case .completed: return Theme.success
        case .archived: return Theme.secondaryText
        }
    }
}

// MARK: - 通用组件

struct CardContainer<Content: View>: View {
    var title: String? = nil
    var icon: String? = nil
    var accessory: AnyView? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 6) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    if let accessory { accessory }
                }
            }
            content()
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.separator.opacity(0.35), lineWidth: 0.5)
        )
    }
}

struct StatusChip: View {
    var text: String
    var color: Color
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let icon {
                Image(systemName: icon).font(.system(size: 9, weight: .semibold))
            }
            Text(text).font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: Capsule())
    }
}

struct EmptyStateView: View {
    var icon: String = "tray"
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.tertiaryText)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.secondaryText)
            Text(message)
                .font(.caption)
                .foregroundStyle(Theme.tertiaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

struct FormSectionHeader: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.secondaryText)
            .textCase(nil)
    }
}

struct ProgressBar: View {
    var progress: Double
    var color: Color = Theme.accent

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.separator.opacity(0.4))
                Capsule()
                    .fill(color)
                    .frame(width: max(0, min(1, progress)) * geo.size.width)
            }
        }
        .frame(height: 6)
    }
}

struct LabelValueRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 74, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.caption)
                .foregroundStyle(Theme.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct BigActionButton: View {
    var title: String
    var icon: String
    var color: Color = Theme.accent
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.footnote.weight(.semibold))
                Text(title).font(.footnote.weight(.semibold))
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct IconBadge: View {
    var icon: String
    var color: Color
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

extension View {
    func screenBackground() -> some View {
        background(Theme.background)
    }
}
