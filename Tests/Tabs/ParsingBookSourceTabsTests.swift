import UIKit
import XCTest
import BoneTabsKit

@MainActor
final class ParsingBookSourceTabsTests: XCTestCase {
    /// 对照 ParsingBook 的 FileSearchController.sourceTabs、loadSources、updateSourceTabs 和 selectSource。
    /// 使用相同的初始化、来源更新和选中恢复顺序，连接名称与主题色由本地测试数据提供。
    func testFileSearchSourcesRestoreEntryConnectionThenSwitchOnceByTap() throws {
        struct Source { let connectionID: UUID?; let title: String }
        let local = Source(connectionID: nil, title: "本地文件")
        let entry = Source(connectionID: UUID(), title: "工作网盘")
        let other = Source(connectionID: UUID(), title: "个人网盘")
        var sources = [local, entry]
        var selectedSourceIndex = 1
        var restarts = [Int]()

        let tabs = BoneTabsView(titles: [], style: .capsule)
        tabs.accessibilityIdentifier = "fileSearch.sources"
        tabs.itemSpacing = 8
        tabs.edgeSpacing = 0
        var palette = tabs.appearance
        palette.font = .boldSystemFont(ofSize: 14)
        palette.horizontalInset = 12
        palette.cornerRadius = 8
        palette.textColor = .label
        palette.selectedTextColor = .systemBlue
        palette.selectedBackgroundColor = UIColor.systemBlue.withAlphaComponent(0.15)
        palette.capsuleBackgroundColor = .secondarySystemBackground
        tabs.appearance = palette
        tabs.onSelectionChanged = { index in
            guard sources.indices.contains(index), selectedSourceIndex != index else { return }
            selectedSourceIndex = index
            restarts.append(index)
        }
        func updateSourceTabs() {
            tabs.titles = sources.map(\.title)
            tabs.select(index: selectedSourceIndex, animated: false)
        }
        updateSourceTabs()
        let host = try HostedTabs(tabs, width: 144, height: 30)
        tabs.select(index: selectedSourceIndex, animated: false)
        XCTAssertEqual(host.buttons[0].frame.minX, 0)
        XCTAssertEqual(host.buttons[1].frame.minX - host.buttons[0].frame.maxX, 8)
        XCTAssertEqual(host.scroll.contentSize.width, host.buttons[1].frame.maxX)
        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertTrue(host.scroll.bounds.contains(host.buttons[1].frame))

        let selectedConnection = sources[selectedSourceIndex].connectionID
        sources = [local, other, Source(connectionID: entry.connectionID, title: "工作网盘（已改名）")]
        selectedSourceIndex = sources.firstIndex { $0.connectionID == selectedConnection } ?? 0
        updateSourceTabs()
        XCTAssertEqual(tabs.selectedIndex, 2)
        XCTAssertEqual(host.buttons[2].accessibilityLabel, "工作网盘（已改名）")
        XCTAssertTrue(restarts.isEmpty)
        host.tap(0)
        host.tap(0)
        XCTAssertEqual(sources[selectedSourceIndex].title, "本地文件")
        XCTAssertEqual(restarts, [0])
        XCTAssertEqual(host.scroll.contentOffset, .zero)
    }
}
