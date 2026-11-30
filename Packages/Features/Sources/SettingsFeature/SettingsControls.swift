import Components
import AppKit
import SwiftUI
import Theme

extension SettingsRow {
    init(_ entry: SettingsEntry, @ViewBuilder trailing: () -> Trailing) {
        self.init(resource: entry.title, detail: entry.help, target: entry.id, trailing: trailing)
    }
}

struct ToggleRow: View {
    let entry: SettingsEntry
    @Binding var isOn: Bool

    init(_ entry: SettingsEntry, isOn: Binding<Bool>) {
        self.entry = entry
        _isOn = isOn
    }

    var body: some View {
        SettingsRow(entry) {
            Toggle(isOn: $isOn) { Text(entry.title) }.labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
    }
}

struct SliderRow: View {
    let entry: SettingsEntry
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    let format: (Double) -> String

    var body: some View {
        SettingsRow(entry) {
            HStack(spacing: Theme.Space.s2) {
                if let step {
                    Slider(value: $value, in: range, step: step) { Text(entry.title) }.labelsHidden().controlSize(.small).frame(width: 168)
                } else {
                    Slider(value: $value, in: range) { Text(entry.title) }.labelsHidden().controlSize(.small).frame(width: 168)
                }
                Text(verbatim: format(value)).font(Theme.Font.body.monospacedDigit()).foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
        }
    }
}

struct LinkRow: View {
    @EnvironmentObject private var navigator: SettingsNavigator
    let entry: SettingsEntry
    let value: LocalizedStringKey
    let destination: SettingsPage

    var body: some View {
        Button { navigator.select(destination, highlighting: entry.id) } label: {
            SettingsRow(resource: entry.title, detail: "Set in Gaming", target: entry.id) {
                HStack(spacing: Theme.Space.s2) {
                    Text(value).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens the Gaming settings"))
    }
}

struct FolderRow: View {
    let entry: SettingsEntry
    @Binding var path: String?
    let fallback: FileManager.SearchPathDirectory

    var body: some View {
        let shown = FolderChoice.displayPath(path, fallback: fallback)
        SettingsRow(entry) {
            HStack(spacing: Theme.Space.s2) {
                Text(verbatim: shown)
                    .font(Theme.Font.monoCaption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.head).frame(maxWidth: 260, alignment: .trailing)
                    .help(shown)
                Button("Choose") { if let chosen = FolderChoice.choose(startingAt: path) { path = chosen } }.buttonStyle(PillButtonStyle())
            }
        }
    }
}

struct SettingsGroup<Content: View>: View {
    private let title: LocalizedStringKey?
    private let footer: LocalizedStringKey?
    private let content: Content

    init(_ title: LocalizedStringKey? = nil, footer: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title).font(Theme.Font.body.weight(.medium)).padding(.horizontal, Theme.Space.s4)
            }
            VStack(spacing: 0) { content }
                .environment(\.settingsCardStyle, true)
                .frame(maxWidth: .infinity)
                .background(Theme.Palette.card.color)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            if let footer {
                Text(footer).font(Theme.Font.caption).foregroundStyle(.secondary).padding(.horizontal, Theme.Space.s4).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct CardRow<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(.horizontal, Theme.Space.s4)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .settingsRowDivider()
    }
}

struct SegmentedChoice<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: LocalizedStringKey)]
    var fillsWidth = false
    @Namespace private var thumb
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: Theme.Space.inset) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(Theme.Motion.snappy) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(Theme.Font.body.weight(isSelected ? .medium : .regular))
                        .lineLimit(1)
                        .padding(.horizontal, Theme.Space.s3)
                        .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 24)
                        .frame(minWidth: fillsWidth ? nil : 56)
                        .background {
                            if isSelected {
                                Capsule().fill(SegmentedColors.thumb).shadow(color: .black.opacity(0.2), radius: 1.5, y: 1).matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(Theme.Space.inset)
        .background(Theme.Palette.control.color, in: Capsule())
        .fixedSize(horizontal: !fillsWidth, vertical: true)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

enum SegmentedColors {
    static let thumb = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0x56 / 255, green: 0x58 / 255, blue: 0x61 / 255, alpha: 1) : .white
    })
}

struct PillButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Font.body.weight(.medium))
            .padding(.horizontal, Theme.Space.s3)
            .frame(minHeight: 28)
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.6))
            .background(Theme.Palette.control.color.opacity(configuration.isPressed ? 0.6 : 1), in: Capsule())
            .contentShape(Capsule())
    }
}
