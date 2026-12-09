import UIKit
import XCTest
@testable import BoneTabsKit

@MainActor
final class BoneTabsViewTests: XCTestCase {
    func testFourStylesMoveTheSameIndicatorAndPreserveButtons() throws {
        let tabs = BoneTabsView(titles: ["A", "Library tab", "C"])
        tabs.appearance.underlineWidth = 17
        tabs.appearance.capsuleBorderWidth = 1
        tabs.appearance.verticalInset = 3
        let host = try HostedTabs(tabs, width: 180)
        let identities = host.buttons.map(ObjectIdentifier.init)
        tabs.select(index: 1, animated: false)
        for style in BoneTabsView.Style.allCases {
            tabs.style = style
            tabs.layoutIfNeeded()
            let buttons = host.buttons
            let selected = buttons[1].frame
            XCTAssertEqual(buttons.map(ObjectIdentifier.init), identities)
            XCTAssertEqual(buttons.filter(\.isSelected), [buttons[1]])
            XCTAssertEqual(host.indicator.frame.midX, selected.midX, accuracy: 0.01)
            XCTAssertFalse(host.indicator.isHidden)
            switch style {
            case .segmented:
                XCTAssertEqual(selected.width, 60, accuracy: 0.01)
                XCTAssertEqual(host.indicator.frame, selected.insetBy(dx: 2, dy: 2))
                XCTAssertFalse(host.scroll.isScrollEnabled)
            case .underline:
                XCTAssertEqual(selected.width, 60, accuracy: 0.01)
                XCTAssertEqual(host.indicator.frame.width, 17)
                XCTAssertEqual(host.indicator.frame.maxY, selected.maxY)
            case .scrollingUnderline:
                XCTAssertGreaterThan(selected.width, buttons[0].frame.width)
                XCTAssertTrue(host.scroll.isScrollEnabled)
                XCTAssertEqual(host.indicator.frame.height, 3)
                XCTAssertEqual(host.indicator.frame.maxY, selected.maxY)
            case .capsule:
                XCTAssertEqual(host.indicator.frame, selected)
                XCTAssertEqual(selected.minY, 3)
                XCTAssertEqual(selected.height, 38)
                XCTAssertEqual(buttons[0].layer.borderWidth, 1)
                XCTAssertEqual(buttons[1].layer.borderWidth, 0)
                XCTAssertEqual(host.indicator.layer.cornerRadius, 19)
            }
        }
        XCTAssertEqual(tabs.selectedIndex, 1)
    }

    func testUserChangeFiresOnceReselectAndProgrammaticSelectionAreSilent() throws {
        let tabs = BoneTabsView(titles: ["一", "二", "三"])
        let host = try HostedTabs(tabs)
        var changes = [Int]()
        tabs.onSelectionChanged = { [weak tabs] index in
            XCTAssertEqual(tabs?.selectedIndex, index)
            changes.append(index)
        }
        XCTAssertEqual(tabs.selectedIndex, 0)
        host.tap(0)
        tabs.select(index: 1, animated: true)
        tabs.select(index: -1)
        tabs.select(index: Int.max)
        tabs.select(id: "未知")
        host.tap(1)
        XCTAssertTrue(changes.isEmpty)
        host.tap(2)
        host.tap(2)
        XCTAssertEqual(changes, [2])
        XCTAssertTrue(host.buttons[2].accessibilityTraits.contains(.selected))
        XCTAssertFalse(host.buttons[1].accessibilityTraits.contains(.selected))

        tabs.titles = ["一"]
        XCTAssertEqual(tabs.selectedIndex, 0)
        XCTAssertTrue(host.buttons[0].isSelected)
        tabs.titles = []
        tabs.select(index: 0, animated: true)
        tabs.layoutIfNeeded()
        XCTAssertNil(tabs.selectedIndex)
        XCTAssertNil(tabs.selectedID)
        XCTAssertTrue(host.installedButtons.isEmpty)
        XCTAssertTrue(host.buttons.isEmpty)
        XCTAssertTrue(host.indicator.isHidden)
        XCTAssertEqual(host.scroll.contentSize, .zero)
        XCTAssertEqual(host.scroll.contentOffset, .zero)
        tabs.titles = ["新项"]
        tabs.layoutIfNeeded()
        XCTAssertEqual(tabs.selectedIndex, 0)
        XCTAssertFalse(host.indicator.isHidden)
        XCTAssertEqual(changes, [2])
    }

    func testImmediateVisibleSelectionInterruptsAnAnimatedReveal() async throws {
        let tabs = BoneTabsView(titles: (0..<12).map { "标签 \($0)" }, style: .capsule)
        let host = try HostedTabs(tabs, width: 150)
        let initial = host.scroll.contentOffset
        tabs.select(index: 11, animated: true)
        tabs.select(index: 0, animated: false)
        try await Task.sleep(nanoseconds: 550_000_000)
        XCTAssertEqual(host.scroll.contentOffset, initial)
        XCTAssertEqual(tabs.selectedIndex, 0)
        XCTAssertTrue(host.scroll.bounds.contains(host.buttons[0].frame))
        XCTAssertEqual(host.indicator.frame, host.buttons[0].frame)

        // 外部滚动后重选同一标签，也应回到这个标签的位置。
        host.scroll.contentOffset = CGPoint(x: host.scroll.contentSize.width - host.scroll.bounds.width, y: 0)
        tabs.select(index: 0)
        XCTAssertEqual(host.scroll.contentOffset, initial)
    }

    func testDiffReusesMovedAndRenamedIDsAndRejectsDetachedTaps() throws {
        typealias Item = BoneTabsView.Item
        let a = Item(id: "a", title: "A")
        let b = Item(id: "b", title: "B")
        let c = Item(id: "c", title: "C")
        let tabs = BoneTabsView(items: [a, b, c])
        let host = try HostedTabs(tabs)
        let initial = host.buttons
        var changes = [Int]()
        tabs.onSelectionChanged = { changes.append($0) }
        tabs.select(id: b.id)
        tabs.items = [c, a, Item(id: "b", title: "改名"), b]
        XCTAssertEqual(tabs.titles, ["C", "A", "改名"])
        XCTAssertEqual(tabs.selectedID, "b")
        XCTAssertEqual(tabs.selectedIndex, 2)
        XCTAssertTrue(host.buttons[2] === initial[1])
        XCTAssertTrue(host.buttons[1] === initial[0])
        XCTAssertEqual(host.buttons[2].accessibilityLabel, "改名")
        XCTAssertEqual(tabs.buttonCreationCount, 3)
        tabs.items = [a, c]
        XCTAssertNil(initial[1].superview)
        initial[1].sendActions(for: .touchUpInside)
        XCTAssertEqual(tabs.selectedID, "a")
        XCTAssertTrue(changes.isEmpty)
        host.tap(1)
        XCTAssertEqual(changes, [1])
        XCTAssertEqual(tabs.selectedID, "c")
    }

    func testRepeatedPlainTitlesRemainIndividuallySelectableAfterReorder() throws {
        let tabs = BoneTabsView(titles: ["同名", "其他", "同名"])
        let host = try HostedTabs(tabs)
        host.tap(2)
        let selected = host.buttons[2]
        let id = tabs.selectedID
        tabs.titles = ["同名", "同名", "其他"]
        XCTAssertEqual(Set(tabs.items.map(\.id)).count, 3)
        XCTAssertEqual(tabs.selectedID, id)
        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertTrue(host.buttons[1] === selected)
    }

    func testIndependentEdgeSpacingFallbackAndFiniteTransitionFrames() throws {
        let tabs = BoneTabsView(titles: ["本地文件", "工作网盘", "个人网盘"], style: .capsule)
        let host = try HostedTabs(tabs, width: 100, height: 30)
        tabs.itemSpacing = 8
        for edge: CGFloat? in [nil, 0, 13] {
            tabs.edgeSpacing = edge
            tabs.layoutIfNeeded()
            let buttons = host.buttons
            XCTAssertEqual(buttons[0].frame.minX, edge ?? 8, accuracy: 0.01)
            XCTAssertEqual(buttons[1].frame.minX - buttons[0].frame.maxX, 8, accuracy: 0.01)
            XCTAssertEqual(host.scroll.contentSize.width - buttons[2].frame.maxX, edge ?? 8, accuracy: 0.01)
        }
        tabs.itemSpacing = -.infinity
        tabs.edgeSpacing = .nan
        tabs.appearance.horizontalInset = -20
        tabs.appearance.verticalInset = .greatestFiniteMagnitude
        tabs.appearance.cornerRadius = .infinity
        tabs.layoutIfNeeded()
        XCTAssertEqual(host.buttons[0].frame.minX, 0)
        XCTAssertEqual(host.buttons[0].frame.maxX, host.buttons[1].frame.minX)
        XCTAssertEqual(host.indicator.frame.height, 0)
        XCTAssertTrue(host.scroll.contentSize.width.isFinite)
        tabs.frame.size = .zero
        tabs.select(index: 2)
        tabs.layoutIfNeeded()
        XCTAssertTrue(host.indicator.isHidden)
        XCTAssertEqual(host.scroll.contentSize, .zero)
        tabs.frame.size = CGSize(width: 120, height: 42)
        tabs.appearance.verticalInset = 0
        tabs.layoutIfNeeded()
        XCTAssertFalse(host.indicator.isHidden)
        XCTAssertEqual(host.indicator.frame, host.buttons[2].frame)
        XCTAssertTrue(host.scroll.bounds.contains(host.buttons[2].frame))
    }

    func testRTLUsesLogicalOrderForFocusTapAndScrollRevealInAllStyles() throws {
        let image = try XCTUnwrap(UIImage(systemName: "bookmark"))
        let tabs = BoneTabsView(items: (0..<8).map { .init(id: "id\($0)", title: "项\($0)", image: image) })
        tabs.semanticContentAttribute = .forceRightToLeft
        let host = try HostedTabs(tabs, width: 180)
        var changes = [Int]()
        tabs.onSelectionChanged = { changes.append($0) }
        for style in BoneTabsView.Style.allCases {
            tabs.style = style
            tabs.select(index: 0)
            let first = host.buttons[0]
            XCTAssertTrue(host.scroll.bounds.contains(first.frame))
            XCTAssertGreaterThan(first.frame.midX, host.buttons[1].frame.midX)
            XCTAssertEqual(host.buttons.map(\.accessibilityIdentifier), tabs.items.map(\.id))
            host.tap(7)
            let last = host.buttons[7]
            XCTAssertEqual(tabs.selectedID, "id7")
            XCTAssertTrue(host.scroll.bounds.contains(last.frame))
            XCTAssertEqual(host.indicator.frame.midX, last.frame.midX, accuracy: 0.01)
            if style == .capsule || style == .scrollingUnderline {
                last.layoutIfNeeded()
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(last.imageView).frame.minX, try XCTUnwrap(last.titleLabel).frame.maxX)
                host.scroll.contentOffset.x = host.scroll.contentSize.width - host.scroll.bounds.width
                host.tap(7)
                XCTAssertTrue(host.scroll.bounds.contains(last.frame))
            }
        }
        XCTAssertEqual(changes, [7, 7, 7, 7])
        tabs.semanticContentAttribute = .forceLeftToRight
        tabs.setNeedsLayout()
        tabs.layoutIfNeeded()
        XCTAssertLessThan(host.buttons[0].frame.midX, host.buttons[1].frame.midX)
        XCTAssertTrue(host.scroll.bounds.contains(host.buttons[7].frame))
    }

    func testRichTitleIconAndAccessiblePlainLabelSurviveContentUpdates() throws {
        let icon = try XCTUnwrap(UIImage(systemName: "book"))
        let badge = NSTextAttachment()
        badge.image = icon
        badge.bounds = CGRect(x: 0, y: -2, width: 14, height: 14)
        let rich = NSMutableAttributedString(string: "规则 ")
        rich.append(NSAttributedString(attachment: badge))
        let tabs = BoneTabsView(items: [.init(id: "rule", title: "规则", attributedTitle: rich, image: icon)], style: .capsule)
        let host = try HostedTabs(tabs)
        let button = try XCTUnwrap(host.buttons.first as? TabButton)
        let originalWidth = button.frame.width
        let measurements = button.measurementCount
        XCTAssertEqual(button.title(for: .normal), "规则")
        XCTAssertEqual(button.accessibilityLabel, "规则")
        XCTAssertEqual(button.accessibilityIdentifier, "rule")
        XCTAssertTrue(button.isAccessibilityElement)
        XCTAssertNotNil(button.image(for: .normal))
        XCTAssertNotNil(button.currentAttributedTitle?.attribute(.attachment, at: 3, effectiveRange: nil))
        rich.append(NSAttributedString(string: "外部修改"))
        XCTAssertFalse(try XCTUnwrap(tabs.items[0].attributedTitle).string.contains("外部修改"))
        tabs.items = [.init(id: "rule", title: "规则", selectedAttributedTitle: NSAttributedString(string: "长标题和补充信息"),
                            accessibilityLabel: "规则，带补充信息")]
        tabs.layoutIfNeeded()
        XCTAssertTrue(host.buttons[0] === button)
        XCTAssertEqual(button.accessibilityLabel, "规则，带补充信息")
        XCTAssertNil(button.image(for: .normal))
        XCTAssertGreaterThan(button.frame.width, originalWidth)
        XCTAssertGreaterThan(button.measurementCount, measurements)
        XCTAssertEqual(button.currentAttributedTitle?.string, "长标题和补充信息")
    }

    func testFontCacheInvalidationAndPerInstanceAppearance() throws {
        let tabs = BoneTabsView(titles: ["相同标题", "其他"], style: .capsule)
        let other = BoneTabsView(titles: tabs.titles, style: .capsule)
        let host = try HostedTabs(tabs)
        let otherHost = try HostedTabs(other)
        let first = try XCTUnwrap(host.buttons.first as? TabButton)
        let originalWidth = first.frame.width
        let initialMeasurements = first.measurementCount
        tabs.appearance.textColor = .systemRed
        tabs.layoutIfNeeded()
        XCTAssertEqual(first.measurementCount, initialMeasurements)
        tabs.appearance.font = .boldSystemFont(ofSize: 28)
        tabs.layoutIfNeeded()
        XCTAssertGreaterThan(first.frame.width, originalWidth)
        XCTAssertGreaterThan(first.measurementCount, initialMeasurements)
        XCTAssertEqual(otherHost.buttons[0].frame.width, originalWidth, accuracy: 0.01)
        XCTAssertNotEqual(otherHost.buttons[1].titleColor(for: .normal), .systemRed)
    }

    func testDynamicTypeAndSemanticBorderRespondToTraitChanges() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("直接覆盖视图特征需要 iOS 17") }
        let tabs = BoneTabsView(titles: ["一", "动态字体"], style: .capsule)
        tabs.traitOverrides.preferredContentSizeCategory = .large
        tabs.traitOverrides.userInterfaceStyle = .light
        tabs.appearance.capsuleBorderWidth = 1
        tabs.appearance.capsuleBorderColor = UIColor { $0.userInterfaceStyle == .dark ? .white : .black }
        let host = try HostedTabs(tabs)
        let button = try XCTUnwrap(host.buttons[1] as? TabButton)
        let width = button.frame.width
        let height = tabs.intrinsicContentSize.height
        let light = try XCTUnwrap(button.layer.borderColor)
        tabs.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        tabs.traitOverrides.userInterfaceStyle = .dark
        tabs.updateTraitsIfNeeded()
        tabs.layoutIfNeeded()
        XCTAssertGreaterThan(button.frame.width, width)
        XCTAssertGreaterThan(tabs.intrinsicContentSize.height, height)
        XCTAssertNotEqual(button.layer.borderColor, light)
        XCTAssertEqual(button.layer.borderColor, UIColor.white.cgColor)
    }

    func testFiftyWarmedItemsAndOneThousandUserSwitchesKeepAllButtonsAndMeasurements() throws {
        let tabs = BoneTabsView(titles: (0..<50).map { "标签 \($0)" }, style: .scrollingUnderline)
        let host = try HostedTabs(tabs, width: 260)
        let originals = host.buttons.compactMap { $0 as? TabButton }
        let identities = originals.map(ObjectIdentifier.init)
        let measurements = originals.map(\.measurementCount)
        XCTAssertEqual(originals.count, 50)
        XCTAssertEqual(tabs.buttonCreationCount, 50)
        XCTAssertTrue(measurements.allSatisfy { $0 > 0 })
        var changes = [Int]()
        tabs.onSelectionChanged = { changes.append($0) }
        UIView.performWithoutAnimation {
            for step in 1...1_000 {
                originals[step % 50].sendActions(for: .touchUpInside)
                if step.isMultiple(of: 20) { tabs.frame.size.width = step.isMultiple(of: 40) ? 260 : 280 }
                tabs.setNeedsLayout()
                tabs.layoutIfNeeded()
            }
        }
        XCTAssertEqual(changes, (1...1_000).map { $0 % 50 })
        XCTAssertEqual(tabs.selectedIndex, 0)
        XCTAssertEqual(host.installedButtons.count, 50)
        XCTAssertEqual(host.buttons.map(ObjectIdentifier.init), identities)
        XCTAssertEqual(tabs.buttonCreationCount, 50)
        XCTAssertEqual(originals.map(\.measurementCount), measurements)
    }
}
