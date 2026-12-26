import SwiftUI
import AppKit
import BestDisplayCore

// MARK: - Bespoke Dark Obsidian Design System for BestDisplay Settings Studio

public enum SettingsPalette {
    public static let windowBg = Color(red: 0.055, green: 0.062, blue: 0.084)
    public static let sidebarBg = Color(red: 0.043, green: 0.048, blue: 0.066)
    public static let cardBg = Color.white.opacity(0.044)
    public static let cardBgElevated = Color.white.opacity(0.068)
    public static let recessedBg = Color.black.opacity(0.32)
    public static let cardBorder = Color.white.opacity(0.088)
    public static let hairline = Color.white.opacity(0.068)
}

// MARK: - External Section Header (Always Outside & Above Card Surfaces)

public struct SettingsSectionHeader: View {
    public let title: String
    public var subtitle: String?
    public var accent: Color
    public var badge: String?

    public init(
        title: String,
        subtitle: String? = nil,
        accent: Color = BDTheme.accent,
        badge: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.badge = badge
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: BDLoc.tr(subtitle))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.46))
                }
            }
            Spacer(minLength: 8)
            if let badge, !badge.isEmpty {
                Text(verbatim: BDLoc.tr(badge))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(accent.opacity(0.14)))
                    .overlay(Capsule().strokeBorder(accent.opacity(0.30), lineWidth: 1))
            }
        }
        .padding(.horizontal, 2)
    }
}

// MARK: - Grouped Form Card (Zero Inner Padding — Edge-to-Edge Aligned Table Rows)

public struct SettingsGroupCard<Content: View>: View {
    public var title: String?
    public var subtitle: String?
    public var accent: Color
    public var badge: String?
    @ViewBuilder public var content: () -> Content

    public init(
        title: String? = nil,
        subtitle: String? = nil,
        accent: Color = BDTheme.accent,
        badge: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.badge = badge
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SettingsSectionHeader(title: title, subtitle: subtitle, accent: accent, badge: badge)
            }

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsPalette.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(SettingsPalette.cardBorder, lineWidth: 1)
            )
        }
    }
}

// MARK: - Custom Padded Widget / Studio Card (External Section Header + Padded Surface)

public struct SettingsBentoCard<Content: View>: View {
    public var title: String?
    public var subtitle: String?
    public var icon: String?
    public var accent: Color
    public var badge: String?
    public var padding: CGFloat
    @ViewBuilder public var content: () -> Content

    public init(
        title: String? = nil,
        subtitle: String? = nil,
        icon: String? = nil,
        accent: Color = BDTheme.accent,
        badge: String? = nil,
        padding: CGFloat = 16,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.accent = accent
        self.badge = badge
        self.padding = padding
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                SettingsSectionHeader(title: title, subtitle: subtitle, accent: accent, badge: badge)
            }

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SettingsPalette.cardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(SettingsPalette.cardBorder, lineWidth: 1)
            )
        }
    }
}

// MARK: - Page Hero Header

public struct SettingsHeroHeader<Trailing: View>: View {
    public let title: String
    public let subtitle: String
    public let icon: String
    public let accent: Color
    @ViewBuilder public var trailing: () -> Trailing

    public init(
        title: String,
        subtitle: String,
        icon: String,
        accent: Color = BDTheme.accent,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.accent = accent
        self.trailing = trailing
    }

    public var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.28), accent.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 42, height: 42)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(accent.opacity(0.45), lineWidth: 1)
                    )
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                Text(verbatim: BDLoc.tr(subtitle))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer(minLength: 12)
            trailing()
        }
        .padding(.bottom, 2)
    }
}

// MARK: - Crisp Capsule Switch & Unified Grouped Form Rows (16pt Alignment Rail)

public struct LiquidSwitch: View {
    @Binding public var isOn: Bool
    public var accent: Color = BDTheme.accent

    public init(isOn: Binding<Bool>, accent: Color = BDTheme.accent) {
        self._isOn = isOn
        self.accent = accent
    }

    public var body: some View {
        Button {
            withAnimation(.spring(response: 0.20, dampingFraction: 0.82)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? accent : Color.white.opacity(0.12))
                    .frame(width: 36, height: 20)
                    .overlay(
                        Capsule()
                            .strokeBorder(isOn ? Color.white.opacity(0.18) : Color.white.opacity(0.14), lineWidth: 1)
                    )

                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .padding(.horizontal, 2)
                    .shadow(color: .black.opacity(0.28), radius: 1.5, y: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

public struct BespokeToggleRow: View {
    public let title: String
    public var subtitle: String?
    public var icon: String
    @Binding public var isOn: Bool
    public var accent: Color = BDTheme.accent
    public var showSubtitle: Bool = true

    @UIState private var isHovered: Bool = false

    public init(
        _ title: String,
        subtitle: String? = nil,
        icon: String = "",
        isOn: Binding<Bool>,
        accent: Color = BDTheme.accent,
        showSubtitle: Bool = true
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self._isOn = isOn
        self.accent = accent
        self.showSubtitle = showSubtitle
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.93))
                if showSubtitle, let subtitle, !subtitle.isEmpty {
                    Text(verbatim: BDLoc.tr(subtitle))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.46))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 16)

            LiquidSwitch(isOn: $isOn, accent: accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isHovered ? Color.white.opacity(0.024) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.20, dampingFraction: 0.82)) {
                isOn.toggle()
            }
        }
        .onHover { isHovered = $0 }
    }
}

public struct SettingsLabeledRow<Trailing: View>: View {
    public let title: String
    public var subtitle: String?
    public var showSubtitle: Bool
    @ViewBuilder public var trailing: () -> Trailing

    public init(
        _ title: String,
        subtitle: String? = nil,
        showSubtitle: Bool = true,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.showSubtitle = showSubtitle
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.93))
                    .lineLimit(1)
                if showSubtitle, let subtitle, !subtitle.isEmpty {
                    Text(verbatim: BDLoc.tr(subtitle))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.46))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 16)

            HStack(spacing: 8) {
                trailing()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }
}

// MARK: - Bespoke Action Button

public struct BespokeButton: View {
    public enum Style {
        case primary
        case glass
        case danger
    }

    public let title: String
    public var icon: String?
    public var style: Style
    public var accent: Color
    public var compact: Bool
    public let action: () -> Void

    @UIState private var isHovered: Bool = false

    public init(
        _ title: String,
        icon: String? = nil,
        style: Style = .glass,
        accent: Color = BDTheme.accent,
        compact: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.style = style
        self.accent = accent
        self.compact = compact
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: compact ? 11 : 12, weight: .semibold))
                }
                if !title.isEmpty {
                    Text(verbatim: BDLoc.tr(title))
                        .font(.system(size: compact ? 11.5 : 12.5, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, title.isEmpty ? (compact ? 8 : 10) : (compact ? 11 : 14))
            .padding(.vertical, compact ? 5 : 7)
            .background(backgroundShape)
            .overlay(borderOverlay)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary: return .white
        case .glass: return .white.opacity(isHovered ? 1.0 : 0.88)
        case .danger: return Color(red: 1.0, green: 0.45, blue: 0.45)
        }
    }

    @ViewBuilder
    private var backgroundShape: some View {
        switch style {
        case .primary:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(isHovered ? 1.0 : 0.92), accent.opacity(0.76)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        case .glass:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(isHovered ? 0.11 : 0.06))
        case .danger:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.red.opacity(isHovered ? 0.22 : 0.12))
        }
    }

    @ViewBuilder
    private var borderOverlay: some View {
        switch style {
        case .primary:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
        case .glass:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(isHovered ? 0.20 : 0.11), lineWidth: 1)
        case .danger:
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.red.opacity(0.35), lineWidth: 1)
        }
    }
}

// MARK: - Non-Truncating Segmented Pill Bar

public struct BespokeSegmentedPills<Option: Hashable>: View {
    public let options: [(value: Option, label: String, icon: String?)]
    @Binding public var selection: Option
    public var accent: Color = BDTheme.accent
    public var compact: Bool = false

    public init(
        options: [(value: Option, label: String, icon: String?)],
        selection: Binding<Option>,
        accent: Color = BDTheme.accent,
        compact: Bool = false
    ) {
        self.options = options
        self._selection = selection
        self.accent = accent
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                let active = (selection == opt.value)
                Button {
                    withAnimation(.spring(response: 0.20, dampingFraction: 0.84)) {
                        selection = opt.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let icon = opt.icon {
                            Image(systemName: icon)
                                .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
                        }
                        Text(verbatim: BDLoc.tr(opt.label))
                            .font(.system(size: compact ? 11 : 12, weight: active ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(active ? .white : .white.opacity(0.60))
                    .padding(.horizontal, compact ? 9 : 11)
                    .padding(.vertical, compact ? 4.5 : 6)
                    .frame(maxWidth: compact ? nil : .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(active ? Color.white.opacity(0.11) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(active ? Color.white.opacity(0.18) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(SettingsPalette.recessedBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Recessed Glass Text, Number & Stepper Inputs

public struct BespokeTextInput: View {
    public let placeholder: String
    @Binding public var text: String
    public var icon: String? = nil
    public var suffix: String? = nil
    public var width: CGFloat? = nil

    public init(_ placeholder: String, text: Binding<String>, icon: String? = nil, suffix: String? = nil, width: CGFloat? = nil) {
        self.placeholder = placeholder
        self._text = text
        self.icon = icon
        self.suffix = suffix
        self.width = width
    }

    public var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.42))
            }
            TextField(BDLoc.tr(placeholder), text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: suffix != nil ? .monospaced : .default))
                .foregroundStyle(.white)
            if let suffix {
                Text(verbatim: BDLoc.tr(suffix))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: width)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(SettingsPalette.recessedBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.11), lineWidth: 1)
        )
    }
}

public struct BespokeNumberInput: View {
    @Binding public var value: Double
    public var suffix: String
    public var width: CGFloat = 105

    public init(value: Binding<Double>, suffix: String, width: CGFloat = 105) {
        self._value = value
        self.suffix = suffix
        self.width = width
    }

    public var body: some View {
        HStack(spacing: 5) {
            TextField("0", value: $value, format: .number.grouping(.never).precision(.fractionLength(0...1)))
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
            Text(verbatim: BDLoc.tr(suffix))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.45))
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: width)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(SettingsPalette.recessedBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.11), lineWidth: 1)
        )
    }
}

public struct BespokeStepperPill: View {
    public let label: String
    @Binding public var value: Int
    public let range: ClosedRange<Int>
    public var step: Int = 1
    public var unit: String = ""
    public var accent: Color = BDTheme.accent

    public init(
        _ label: String,
        value: Binding<Int>,
        in range: ClosedRange<Int>,
        step: Int = 1,
        unit: String = "",
        accent: Color = BDTheme.accent
    ) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
        self.unit = unit
        self.accent = accent
    }

    public var body: some View {
        HStack(spacing: 7) {
            if !label.isEmpty {
                Text(verbatim: BDLoc.tr(label))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            HStack(spacing: 0) {
                Button {
                    value = max(range.lowerBound, value - step)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(value > range.lowerBound ? 0.85 : 0.25))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                Text(verbatim: unit.isEmpty ? "\(value)" : "\(value) \(BDLoc.tr(unit))")
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .padding(.horizontal, 7)

                Button {
                    value = min(range.upperBound, value + step)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(value < range.upperBound ? 0.85 : 0.25))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            .fixedSize()
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(SettingsPalette.recessedBg))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.11), lineWidth: 1))
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Sculpted MacBook Keycap Component & Full-Bleed Divider

public struct KeycapView: View {
    public let keys: String
    public var accent: Color? = nil

    public init(_ keys: String, accent: Color? = nil) {
        self.keys = keys
        self.accent = accent
    }

    public var body: some View {
        Text(keys)
            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
            .foregroundStyle(accent ?? .white.opacity(0.92))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill((accent ?? Color.white).opacity(accent != nil ? 0.16 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder((accent ?? Color.white).opacity(accent != nil ? 0.40 : 0.18), lineWidth: 1)
            )
    }
}

public struct HairlineDivider: View {
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(SettingsPalette.hairline)
            .frame(height: 1)
    }
}
