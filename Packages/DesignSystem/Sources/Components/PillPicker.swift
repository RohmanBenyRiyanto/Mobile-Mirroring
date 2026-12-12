import SwiftUI
import Theme

public struct PillPicker<Value: Hashable, Content: View>: View {
    @Binding private var selection: Value
    private let current: Text
    private let content: Content
    @Environment(\.isEnabled) private var isEnabled

    public init(selection: Binding<Value>, current: Text, @ViewBuilder content: () -> Content) {
        _selection = selection
        self.current = current
        self.content = content()
    }

    public var body: some View {
        Menu {
            Picker(selection: $selection) { content } label: { current }
                .pickerStyle(.inline)
                .labelsHidden()
        } label: {
            HStack(spacing: Theme.Space.s2) {
                current.font(Theme.Font.body).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Theme.Space.s3)
            .frame(minHeight: 28)
            .background(Theme.Palette.control.color, in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(isEnabled ? 1 : 0.5)
    }
}
