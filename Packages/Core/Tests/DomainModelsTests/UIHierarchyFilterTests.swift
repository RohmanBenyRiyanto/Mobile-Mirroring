import XCTest
@testable import DomainModels

final class UIHierarchyFilterTests: XCTestCase {
    private func node(_ id: Int, _ depth: Int, _ cls: String, rid: String = "", text: String = "", desc: String = "") -> UINode {
        UINode(id: id, depth: depth, className: cls, resourceID: rid, text: text, contentDescription: desc, package: "p",
               bounds: CGRect(x: 0, y: 0, width: 10, height: 10), isClickable: false, isEnabled: true)
    }

    private var tree: UIHierarchy {
        UIHierarchy(nodes: [node(0, 0, "android.widget.FrameLayout"), node(1, 1, "android.widget.Button", rid: "p:id/login", text: "Log in"),
                            node(2, 1, "android.widget.TextView", desc: "Welcome back")])
    }

    func testFilterNeedsEveryWord() {
        XCTAssertEqual(tree.filtered(by: "").count, 3)
        XCTAssertEqual(tree.filtered(by: "BUTTON").map(\.id), [1])
        XCTAssertEqual(tree.filtered(by: "log button").map(\.id), [1])
        XCTAssertEqual(tree.filtered(by: "welcome").map(\.id), [2])
        XCTAssertTrue(tree.filtered(by: "nothing").isEmpty)
    }

    func testOutlineIndentsByDepth() {
        XCTAssertEqual(tree.outline, "FrameLayout\n  Button #login \"Log in\"\n  TextView [Welcome back]")
    }
}

final class UIHierarchyInsightTests: XCTestCase {
    private func node(_ id: Int, _ depth: Int, _ className: String, text: String = "", desc: String = "") -> UINode {
        UINode(id: id, depth: depth, className: className, resourceID: "", text: text, contentDescription: desc, package: "p",
               bounds: CGRect(x: 0, y: 0, width: 10, height: 10), isClickable: false, isEnabled: true)
    }

    func testPlainNativeScreenHasNoInsight() {
        let tree = UIHierarchy(nodes: [node(0, 0, "android.widget.FrameLayout"), node(1, 1, "android.widget.TextView", text: "a"), node(2, 1, "android.widget.TextView", text: "b"),
                                       node(3, 1, "android.widget.Button", text: "c"), node(4, 1, "android.widget.Button", text: "d")])
        XCTAssertNil(tree.insight)
    }

    func testBareSurfaceWithFewLabelsDrawsItself() {
        let tree = UIHierarchy(nodes: [node(0, 0, "android.widget.FrameLayout"), node(1, 1, "android.widget.TextView", text: "Canvas"), node(2, 1, "android.view.SurfaceView")])
        XCTAssertEqual(tree.insight, .drawsItself)
    }

    func testVideoScreenWithManyControlsIsNotSelfDrawn() {
        var nodes = [node(0, 0, "android.view.SurfaceView")]
        for i in 1...6 { nodes.append(node(i, 1, "android.widget.TextView", text: "label \\(i)")) }
        XCTAssertNil(UIHierarchy(nodes: nodes).insight)
    }

    func testFlutterAndUnityHostsAlwaysCount() {
        var nodes = [node(0, 0, "io.flutter.embedding.android.FlutterView")]
        for i in 1...6 { nodes.append(node(i, 1, "android.view.View", desc: "item \\(i)")) }
        XCTAssertEqual(UIHierarchy(nodes: nodes).insight, .drawsItself)
        XCTAssertEqual(UIHierarchy(nodes: [node(0, 0, "com.unity3d.player.UnityPlayer")]).insight, .drawsItself)
    }

    func testWebViewWithoutChildrenAsksForAnotherRead() {
        let closed = UIHierarchy(nodes: [node(0, 0, "android.widget.FrameLayout"), node(1, 1, "android.webkit.WebView"), node(2, 1, "android.view.View")])
        XCTAssertEqual(closed.insight, .webPageNotRead)
        let last = UIHierarchy(nodes: [node(0, 0, "android.widget.FrameLayout"), node(1, 1, "android.webkit.WebView")])
        XCTAssertEqual(last.insight, .webPageNotRead)
    }

    func testWebViewWithItsPageIsFine() {
        let open = UIHierarchy(nodes: [node(0, 0, "android.webkit.WebView"), node(1, 1, "android.view.View", text: "Heading"), node(2, 1, "android.widget.Button", text: "Go"),
                                       node(3, 1, "android.widget.TextView", text: "x"), node(4, 1, "android.widget.TextView", text: "y")])
        XCTAssertNil(open.insight)
    }
}
