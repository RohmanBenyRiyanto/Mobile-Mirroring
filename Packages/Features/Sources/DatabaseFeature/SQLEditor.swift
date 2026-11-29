import AppKit
import DomainModels
import SwiftUI

struct SQLSchema: Equatable {
    var tables: [String] = []
    var columns: [String] = []
}

struct SQLEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var selection: NSRange
    var schema: SQLSchema

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        let view = NSTextView(frame: .zero, textContainer: container)
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.isRichText = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 4, height: 6)
        view.font = Coordinator.font
        view.delegate = context.coordinator
        view.string = text

        let scroll = NSScrollView()
        scroll.documentView = view
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        let ruler = LineNumberRuler(scrollView: scroll, textView: view)
        scroll.verticalRulerView = ruler
        scroll.wantsLayer = true
        scroll.layer?.masksToBounds = true
        ruler.wantsLayer = true
        ruler.layer?.masksToBounds = true
        context.coordinator.highlight(view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? NSTextView else { return }
        if view.string != text {
            let range = view.selectedRange()
            view.string = text
            view.setSelectedRange(NSRange(location: min(range.location, (text as NSString).length), length: 0))
            context.coordinator.highlight(view)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        static let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        var parent: SQLEditor
        private var typedLetter = false
        private var completing = false

        init(_ parent: SQLEditor) { self.parent = parent }

        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
            typedLetter = replacementString.map { $0.count == 1 && ($0.first?.isLetter == true || $0 == "_") } ?? false
            return true
        }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            highlight(view)
            if typedLetter, !completing { autocomplete(view) }
            typedLetter = false
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            let range = view.selectedRange()
            DispatchQueue.main.async { [weak self] in
                if self?.parent.selection != range { self?.parent.selection = range }
            }
        }

        func textView(_ view: NSTextView, completions words: [String], forPartialWordRange range: NSRange, indexOfSelectedItem index: UnsafeMutablePointer<Int>?) -> [String] {
            let prefix = (view.string as NSString).substring(with: range).lowercased()
            var seen = Set<String>()
            return (parent.schema.tables + parent.schema.columns + SQLEditing.keywords).filter {
                $0.lowercased().hasPrefix(prefix) && $0.lowercased() != prefix && seen.insert($0.lowercased()).inserted
            }
        }

        private func autocomplete(_ view: NSTextView) {
            let caret = view.selectedRange().location
            let inQuiet = SQLEditing.tokens(in: view.string).contains { ($0.kind == .string || $0.kind == .comment) && caret > $0.location && caret <= $0.location + $0.length }
            guard !inQuiet, view.rangeForUserCompletion.length >= 2 else { return }
            DispatchQueue.main.async { [weak self, weak view] in
                guard let self, let view else { return }
                self.completing = true
                view.complete(nil)
                self.completing = false
            }
        }

        func highlight(_ view: NSTextView) {
            guard let storage = view.textStorage else { return }
            let full = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.setAttributes([.font: Self.font, .foregroundColor: NSColor.labelColor], range: full)
            for token in SQLEditing.tokens(in: storage.string) {
                let color: NSColor
                switch token.kind {
                case .keyword: color = .systemPink
                case .string: color = .systemOrange
                case .identifier: color = .systemTeal
                case .number: color = .systemBlue
                case .comment: color = .secondaryLabelColor
                case .plain: continue
                }
                storage.addAttribute(.foregroundColor, value: color, range: NSRange(location: token.location, length: token.length))
            }
            storage.endEditing()
        }
    }
}

final class LineNumberRuler: NSRulerView {
    private weak var textView: NSTextView?

    init(scrollView: NSScrollView, textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 34
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: NSText.didChangeNotification, object: textView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func refresh() { needsDisplay = true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let view = textView, let layout = view.layoutManager else { return }
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular), .foregroundColor: NSColor.tertiaryLabelColor]
        let text = view.string as NSString
        func draw(_ number: Int, at lineRect: NSRect) {
            let y = convert(NSPoint(x: 0, y: lineRect.minY + view.textContainerInset.height), from: view).y
            guard y + lineRect.height >= rect.minY - 4, y <= rect.maxY + 4 else { return }
            let label = "\(number)" as NSString
            let size = label.size(withAttributes: attributes)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 6, y: y + (lineRect.height - size.height) / 2), withAttributes: attributes)
        }
        var line = 1
        var index = 0
        while index < text.length {
            let lineRange = text.lineRange(for: NSRange(location: index, length: 0))
            let glyph = layout.glyphIndexForCharacter(at: lineRange.location)
            draw(line, at: layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil))
            index = NSMaxRange(lineRange)
            line += 1
        }
        if text.length == 0 || text.hasSuffix("\n") { draw(line, at: layout.extraLineFragmentRect) }
    }
}
