import SwiftUI
import AppKit
import BestDisplayCore

/// SwiftUI DynamicProperty wrapper backed by `SwiftUI.State<Value>` that compiles cleanly on macOS 27+ CommandLineTools without requiring Xcode's external `SwiftUIMacros` plugin.
@propertyWrapper
public struct UIState<Value>: DynamicProperty {
    private var storage: SwiftUI.State<Value>

    public init(wrappedValue: Value) {
        self.storage = SwiftUI.State(initialValue: wrappedValue)
    }

    public var wrappedValue: Value {
        get { storage.wrappedValue }
        nonmutating set { storage.wrappedValue = newValue }
    }

    public var projectedValue: Binding<Value> {
        storage.projectedValue
    }
}

// MARK: - Modern Liquid-Glass Bento Design System for BestDisplay

public enum BDTheme {
    public static let accent = Color(red: 0.22, green: 0.58, blue: 1.0)
    public static let accentCyan = Color(red: 0.28, green: 0.82, blue: 0.98)
    public static let xdrGold = Color(red: 1.0, green: 0.76, blue: 0.22)
    public static let cardFill = Color.primary.opacity(0.055)
    public static let cardStroke = Color.primary.opacity(0.10)
}

public struct GlassCard<Content: View>: View {
    public var padding: CGFloat
    public var cornerRadius: CGFloat
    @ViewBuilder public var content: () -> Content

    public init(padding: CGFloat = 12, cornerRadius: CGFloat = 14, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(BDTheme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(BDTheme.cardStroke, lineWidth: 1)
            )
    }
}

public struct BadgePill: View {
    public let text: String
    public var color: Color = .secondary
    public var prominent: Bool = false

    public init(_ text: String, color: Color = .secondary, prominent: Bool = false) {
        self.text = text
        self.color = color
        self.prominent = prominent
    }

    public var body: some View {
        Text(verbatim: BDLoc.tr(text))
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(prominent ? Color.white : color)
            .background(
                Capsule()
                    .fill(prominent ? color : color.opacity(0.15))
            )
    }
}

public struct InlineHelpText: View {
    public let text: String
    public let show: Bool

    public init(_ text: String, show: Bool) {
        self.text = text
        self.show = show
    }

    public var body: some View {
        if show {
            Text(verbatim: BDLoc.tr(text))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 1)
        }
    }
}

/// Modern magnetic slider with label, dual value/Nits badge, triple-click to reset neutral, and optional LUT SF Symbol marker.
public struct SmartSliderRow: View {
    public let title: String
    public let icon: String
    @Binding public var value: Double
    public let range: ClosedRange<Double>
    public var neutralValue: Double = 0.0
    public var valueLabel: String
    public var isLUTBacked: Bool = false
    public var accentColor: Color = BDTheme.accent
    public var showLabelAndValue: Bool = true
    public var tripleClickResets: Bool = true
    public var onChanged: ((Double) -> Void)? = nil

    public init(
        title: String,
        icon: String,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        neutralValue: Double = 0.0,
        valueLabel: String,
        isLUTBacked: Bool = false,
        accentColor: Color = BDTheme.accent,
        showLabelAndValue: Bool = true,
        tripleClickResets: Bool = true,
        onChanged: ((Double) -> Void)? = nil
    ) {
        self.title = title
        self.icon = icon
        self._value = value
        self.range = range
        self.neutralValue = neutralValue
        self.valueLabel = valueLabel
        self.isLUTBacked = isLUTBacked
        self.accentColor = accentColor
        self.showLabelAndValue = showLabelAndValue
        self.tripleClickResets = tripleClickResets
        self.onChanged = onChanged
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showLabelAndValue {
                HStack(spacing: 6) {
                    Text(verbatim: BDLoc.tr(title))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.9))
                    if isLUTBacked {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(BDTheme.accentCyan)
                            .help(BDLoc.tr("Hardware-Farbpalettenanpassung (LUT – extrem effizient)"))
                    }
                    Spacer()
                    Text(verbatim: BDLoc.tr(valueLabel))
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(abs(value - neutralValue) > 0.005 ? accentColor : .secondary)
                    .frame(width: 16)

                Slider(
                    value: Binding(
                        get: { value },
                        set: { newVal in
                            value = newVal
                            onChanged?(newVal)
                        }
                    ),
                    in: range
                )
                .tint(accentColor)
                .onTapGesture(count: 3) {
                    guard tripleClickResets else { return }
                    value = neutralValue
                    onChanged?(neutralValue)
                }

                if abs(value - neutralValue) > 0.01 {
                    Button {
                        value = neutralValue
                        onChanged?(neutralValue)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Auf Neutralwert zurücksetzen")
                }
            }
        }
    }
}

/// Compact quick-toggle tile with optional SF-Symbol bounce micro-animation on click.
public struct QuickTogglePill: View {
    public let title: String
    public let icon: String
    public let isActive: Bool
    public var activeColor: Color = BDTheme.accent
    public var bounceOnClick: Bool = true
    public let action: () -> Void

    @UIState private var bounceTrigger = false

    public init(
        title: String,
        icon: String,
        isActive: Bool,
        activeColor: Color = BDTheme.accent,
        bounceOnClick: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.isActive = isActive
        self.activeColor = activeColor
        self.bounceOnClick = bounceOnClick
        self.action = action
    }

    public var body: some View {
        Button {
            if bounceOnClick && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) {
                    bounceTrigger.toggle()
                }
            }
            action()
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(isActive ? activeColor : Color.primary.opacity(0.10))
                        .frame(width: 26, height: 26)
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isActive ? Color.white : Color.primary.opacity(0.75))
                        .scaleEffect(bounceTrigger ? 1.18 : 1.0)
                }
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? activeColor.opacity(0.14) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isActive ? activeColor.opacity(0.35) : Color.primary.opacity(0.07), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
