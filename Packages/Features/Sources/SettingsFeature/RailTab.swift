import Components
import SwiftUI
import Theme
import WorkspaceFeature

struct RailTab: View {
    @ObservedObject var model: AppModel
    @State private var mode: WorkspaceMode
    @State private var dropTarget: RailItemID?

    init(model: AppModel) {
        self.model = model
        _mode = State(initialValue: model.mode)
    }

    private var items: [RailItemID] { model.railLayout.items(for: mode) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            SegmentedChoice(selection: $mode, options: [WorkspaceMode.normal, .gaming, .developer].map { ($0, $0.title) }, fillsWidth: true)
            Text("Each mode keeps its own list. Disconnect and the hide button are always on the rail.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.horizontal, Theme.Space.s4)
                .fixedSize(horizontal: false, vertical: true)
        }

        SettingsGroup("Shown") {
            if items.isEmpty {
                CardRow { Text("Nothing is shown. Add tools below.").foregroundStyle(.secondary) }
            }
            ForEach(items) { item in
                CardRow {
                HStack(spacing: Theme.Space.s3) {
                    Image(systemName: item.symbol).frame(width: 22).foregroundStyle(Theme.Palette.accentText.color)
                    Text(item.title)
                    Spacer()
                    Button { withAnimation(Theme.Motion.snappy) { model.railLayout.move(item, by: -1, in: mode) } } label: { Image(systemName: "chevron.up").frame(width: 24, height: 24) }
                        .disabled(item == items.first)
                        .help("Move Up").accessibilityLabel("Move Up")
                    Button { withAnimation(Theme.Motion.snappy) { model.railLayout.move(item, by: 1, in: mode) } } label: { Image(systemName: "chevron.down").frame(width: 24, height: 24) }
                        .disabled(item == items.last)
                        .help("Move Down").accessibilityLabel("Move Down")
                    Button { withAnimation(Theme.Motion.snappy) { model.railLayout.remove(item, from: mode) } } label: { Image(systemName: "minus").frame(width: 24, height: 24) }
                        .help("Remove").accessibilityLabel("Remove")
                }
                .buttonStyle(.borderless)
                }
                .background(dropTarget == item ? Color.accentColor.opacity(0.13) : Color.clear)
                .contentShape(Rectangle())
                .draggable(item.rawValue)
                .dropDestination(for: String.self) { dropped, _ in
                    guard let raw = dropped.first, let source = RailItemID(rawValue: raw),
                          let from = items.firstIndex(of: source), let to = items.firstIndex(of: item), from != to else { return false }
                    withAnimation(Theme.Motion.snappy) {
                        model.railLayout.move(fromOffsets: IndexSet(integer: from), toOffset: from < to ? to + 1 : to, in: mode)
                    }
                    return true
                } isTargeted: { dropTarget = $0 ? item : (dropTarget == item ? nil : dropTarget) }
            }
        }

        let hidden = model.railLayout.hidden(in: mode)
        if !hidden.isEmpty {
            SettingsGroup("Available") {
                ForEach(hidden) { item in
                    CardRow {
                    HStack(spacing: Theme.Space.s3) {
                        Image(systemName: item.symbol).frame(width: 22).foregroundStyle(.secondary)
                        Text(item.title)
                        Spacer()
                        Button { withAnimation(Theme.Motion.snappy) { model.railLayout.add(item, to: mode) } } label: { Image(systemName: "plus").frame(width: 24, height: 24) }
                            .buttonStyle(.borderless)
                            .help("Add").accessibilityLabel("Add")
                    }
                    }
                }
            }
        }

        SettingsGroup {
            SettingsRow(.railResetMode) {
                Button("Reset") { withAnimation(Theme.Motion.snappy) { model.railLayout.reset(mode) } }
                    .buttonStyle(PillButtonStyle()).disabled(items == RailLayout.defaultItems(for: mode))
            }
            SettingsRow(.railResetAll) {
                Button("Reset") { withAnimation(Theme.Motion.snappy) { model.railLayout = .standard } }
                    .buttonStyle(PillButtonStyle()).disabled(model.railLayout.isStandard)
            }
        }
    }
}
