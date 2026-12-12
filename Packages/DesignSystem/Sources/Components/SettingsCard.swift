import SwiftUI
import Theme

public struct GroupedForm<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        Form { content }
            .formStyle(.grouped)
            .font(Theme.Font.body)
    }
}

public struct SettingsCard<Content: View>: View {
    private let title: LocalizedStringKey?
    private let footer: LocalizedStringKey?
    private let content: Content

    public init(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    public var body: some View {
        Section {
            content
        } header: {
            if let title { Text(title) }
        } footer: {
            if let footer { Text(footer) }
        }
    }
}

private struct SettingsHighlightKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

private struct SettingsCardStyleKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    public var settingsHighlight: String? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }

    public var settingsCardStyle: Bool {
        get { self[SettingsCardStyleKey.self] }
        set { self[SettingsCardStyleKey.self] = newValue }
    }
}

public struct SettingsRow<Trailing: View>: View {
    @Environment(\.settingsHighlight) private var highlight
    @Environment(\.settingsCardStyle) private var cardStyle
    @Environment(\.colorScheme) private var scheme

    private let title: Text
    private let detail: Text?
    private let target: String?
    private let trailing: Trailing

    public init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, target: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = Text(title)
        self.detail = detail.map { Text($0) }
        self.target = target
        self.trailing = trailing()
    }

    public init(resource title: LocalizedStringResource, detail: LocalizedStringResource? = nil, target: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = Text(title)
        self.detail = detail.map { Text($0) }
        self.target = target
        self.trailing = trailing()
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 4) {
            title.font(Theme.Font.body.weight(.medium))
            if let detail {
                detail.font(.system(size: 11)).lineSpacing(2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var isTarget: Bool { target != nil && target == highlight }

    @State private var isStacked = false

    @ViewBuilder
    private var arranged: some View {
        if cardStyle {
            Group {
                if isStacked {
                    VStack(alignment: .leading, spacing: Theme.Space.s2) {
                        label
                        trailing
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Theme.Space.s4) {
                            label.frame(maxWidth: .infinity, alignment: .leading)
                            trailing.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: Theme.Space.s2) {
                            label
                            trailing
                        }
                    }
                }
            }
            .background(GeometryReader { geometry in
                Color.clear.preference(key: SettingsRowWidthKey.self, value: geometry.size.width)
            })
            .onPreferenceChange(SettingsRowWidthKey.self) { width in
                let stacked = width > 0 && width < Self.stackBelow
                if stacked != isStacked { isStacked = stacked }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Space.s4) {
                    label
                    Spacer(minLength: Theme.Space.s4)
                    trailing
                }
                VStack(alignment: .leading, spacing: Theme.Space.s2) {
                    label
                    trailing
                }
            }
        }
    }

    private static var stackBelow: CGFloat { 440 }

    public var body: some View {
        arranged
        .modifier(SettingsRowFrame(cardStyle: cardStyle))
        .modifier(SettingsTarget(target: target, isTarget: isTarget, scheme: scheme, cardStyle: cardStyle))
    }
}

private struct SettingsRowWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct SettingsRowFrame: ViewModifier {
    let cardStyle: Bool

    func body(content: Content) -> some View {
        if cardStyle {
            content
                .padding(.horizontal, Theme.Space.s4)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        } else {
            content
                .frame(minHeight: 32, alignment: .leading)
                .padding(.vertical, 2)
        }
    }
}

private struct SettingsTarget: ViewModifier {
    let target: String?
    let isTarget: Bool
    let scheme: ColorScheme
    let cardStyle: Bool

    private var tint: Color { Color.accentColor.opacity(scheme == .dark ? 0.30 : 0.13) }

    @ViewBuilder
    func body(content: Content) -> some View {
        if cardStyle {
            content
                .background(isTarget ? tint : Color.clear)
                .settingsRowDivider()
                .id(target)
                .animation(Theme.Motion.smooth, value: isTarget)
        } else {
            content
                .id(target)
                .listRowBackground(isTarget ? tint : nil)
                .animation(Theme.Motion.smooth, value: isTarget)
        }
    }
}

extension View {
    public func settingsRowDivider() -> some View {
        overlay(alignment: .top) {
            Rectangle()
                .fill(Theme.Palette.hairline.color)
                .frame(height: 1)
                .padding(.horizontal, Theme.Space.s4)
                .offset(y: -1)
        }
    }
}

public struct PlainRow<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        content
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: Theme.Space.s3, leading: Theme.Space.s3, bottom: Theme.Space.s3, trailing: Theme.Space.s3))
    }
}
