import CoreGraphics
import Foundation

public struct UINode: Equatable, Identifiable {
    public let id: Int
    public let depth: Int
    public let className: String
    public let resourceID: String
    public let text: String
    public let contentDescription: String
    public let package: String
    public let bounds: CGRect
    public let isClickable: Bool
    public let isEnabled: Bool

    public init(id: Int, depth: Int, className: String, resourceID: String, text: String, contentDescription: String, package: String, bounds: CGRect, isClickable: Bool, isEnabled: Bool) {
        self.id = id
        self.depth = depth
        self.className = className
        self.resourceID = resourceID
        self.text = text
        self.contentDescription = contentDescription
        self.package = package
        self.bounds = bounds
        self.isClickable = isClickable
        self.isEnabled = isEnabled
    }

    public var shortClassName: String { className.split(separator: ".").last.map(String.init) ?? className }
    public var shortResourceID: String { resourceID.split(separator: "/").last.map(String.init) ?? resourceID }
}

public struct UIHierarchy: Equatable {
    public let nodes: [UINode]

    public init(nodes: [UINode]) {
        self.nodes = nodes
    }

    public var screenSize: CGSize? { nodes.first.map { $0.bounds.size } }

    public enum Insight: Equatable {
        case drawsItself
        case webPageNotRead
    }

    private static let selfDrawingClasses: Set<String> = [
        "io.flutter.embedding.android.FlutterView", "io.flutter.embedding.android.FlutterSurfaceView",
        "io.flutter.embedding.android.FlutterTextureView", "io.flutter.embedding.android.FlutterImageView", "io.flutter.view.FlutterView",
        "com.unity3d.player.UnityPlayer", "org.cocos2dx.lib.Cocos2dxGLSurfaceView",
    ]
    private static let surfaceClasses: Set<String> = ["android.view.SurfaceView", "android.view.TextureView", "android.opengl.GLSurfaceView"]

    public var insight: Insight? {
        if nodes.indices.contains(where: { isEmptyWebView(at: $0) }) { return .webPageNotRead }
        let classes = nodes.map(\.className)
        if classes.contains(where: { Self.selfDrawingClasses.contains($0) }) { return .drawsItself }
        if classes.contains(where: { Self.surfaceClasses.contains($0) }), nodes.filter({ !$0.text.isEmpty || !$0.contentDescription.isEmpty }).count <= 3 { return .drawsItself }
        return nil
    }

    private func isEmptyWebView(at index: Int) -> Bool {
        guard nodes[index].className == "android.webkit.WebView" else { return false }
        return index + 1 >= nodes.count || nodes[index + 1].depth <= nodes[index].depth
    }

    public func filtered(by query: String) -> [UINode] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return nodes }
        return nodes.filter { node in
            let haystack = [node.className, node.resourceID, node.text, node.contentDescription].joined(separator: " ").lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    public var outline: String {
        nodes.map { node in
            var line = String(repeating: "  ", count: node.depth) + node.shortClassName
            if !node.resourceID.isEmpty { line += " #" + node.shortResourceID }
            if !node.text.isEmpty { line += " \"\(node.text)\"" }
            if !node.contentDescription.isEmpty { line += " [\(node.contentDescription)]" }
            return line
        }.joined(separator: "\n")
    }

    public func node(atRatio ratio: CGPoint) -> UINode? {
        guard let screenSize else { return nil }
        let point = CGPoint(x: ratio.x * screenSize.width, y: ratio.y * screenSize.height)
        var best: UINode?
        for node in nodes where node.bounds.width > 0 && node.bounds.height > 0 && node.bounds.contains(point) {
            if best == nil || node.depth >= best!.depth { best = node }
        }
        return best
    }
}

public enum UIHierarchyParser {
    public static let maxBytes = 8 * 1024 * 1024
    public static let command = "uiautomator dump /dev/tty"

    public static func parse(_ data: Data) -> UIHierarchy? {
        guard data.count <= maxBytes else { return nil }
        let closing = Data("</hierarchy>".utf8)
        guard let end = data.range(of: closing) else { return nil }
        let delegate = Collector()
        let parser = XMLParser(data: data[..<end.upperBound])
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), !delegate.nodes.isEmpty else { return nil }
        return UIHierarchy(nodes: delegate.nodes)
    }

    public static func bounds(from text: String) -> CGRect? {
        let numbers = text.split(whereSeparator: { !$0.isNumber && $0 != "-" }).compactMap { Double($0) }
        guard numbers.count == 4, numbers[2] >= numbers[0], numbers[3] >= numbers[1] else { return nil }
        return CGRect(x: numbers[0], y: numbers[1], width: numbers[2] - numbers[0], height: numbers[3] - numbers[1])
    }

    private final class Collector: NSObject, XMLParserDelegate {
        var nodes: [UINode] = []
        private var depth = 0

        func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?, qualifiedName: String?,
                    attributes attrs: [String: String] = [:]) {
            guard element == "node" else { return }
            if let bounds = UIHierarchyParser.bounds(from: attrs["bounds"] ?? "") {
                nodes.append(UINode(id: nodes.count, depth: depth, className: attrs["class"] ?? "",
                                    resourceID: attrs["resource-id"] ?? "", text: attrs["text"] ?? "",
                                    contentDescription: attrs["content-desc"] ?? "", package: attrs["package"] ?? "",
                                    bounds: bounds, isClickable: attrs["clickable"] == "true", isEnabled: attrs["enabled"] != "false"))
            }
            depth += 1
        }

        func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
            if element == "node" { depth -= 1 }
        }
    }
}
