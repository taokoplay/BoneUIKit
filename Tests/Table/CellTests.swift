import UIKit
import XCTest
@testable import BoneTableKit

/// 验证单元格配置、事件边界、自动尺寸和复用行为。
final class CellTests: XCTestCase {
    @MainActor
    func testReuseClearsCallbackAccessoryContentAndPresentationState() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        var callbackCount = 0
        cell.onAccessoryValueChanged = { _ in callbackCount += 1 }
        cell.configure(
            BoneCellContent(title: "旧标题", detail: "旧详情", image: UIImage(systemName: "photo")),
            accessory: .toggle(isOn: true)
        )
        let oldToggle = try XCTUnwrap(cell.currentAccessoryView as? UISwitch)
        cell.cardAppearance = .groupedCard(position: .first)
        cell.setSelected(true, animated: false)
        cell.setHighlighted(true, animated: false)
        cell.isHidden = true
        cell.alpha = 0.2
        cell.contentView.isHidden = true
        cell.cardContentView.isHidden = true
        cell.textContentView.isHidden = true

        cell.prepareForReuse()

        XCTAssertNil(cell.onAccessoryValueChanged)
        XCTAssertNil(cell.currentAccessoryView)
        XCTAssertNil(oldToggle.superview)
        XCTAssertNil(cell.textContentView.titleLabel.text)
        XCTAssertNil(cell.textContentView.detailLabel.text)
        XCTAssertNil(cell.textContentView.imageView.image)
        XCTAssertTrue(cell.textContentView.imageView.isHidden)
        XCTAssertFalse(cell.isSelected)
        XCTAssertFalse(cell.isHighlighted)
        XCTAssertFalse(cell.isHidden)
        XCTAssertFalse(cell.contentView.isHidden)
        XCTAssertFalse(cell.cardContentView.isHidden)
        XCTAssertFalse(cell.textContentView.isHidden)
        XCTAssertEqual(cell.alpha, 1)
        XCTAssertEqual(cell.cardAppearance.edgeInsets, .zero)
        XCTAssertEqual(cell.cardAppearance.cornerRadius, 0)
        cell.onAccessoryValueChanged = { _ in callbackCount += 1 }
        oldToggle.sendActions(for: .valueChanged)
        XCTAssertEqual(callbackCount, 0)
    }

    @MainActor
    func testRepeatedToggleConfigurationIsSilentAndBindsOnlyOneEvent() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        var values: [Bool] = []
        cell.onAccessoryValueChanged = { value in
            if case .toggle(let isOn) = value {
                values.append(isOn)
            }
        }
        for index in 0..<12 {
            cell.configure(BoneCellContent(title: "开关"), accessory: .toggle(isOn: index.isMultiple(of: 2)))
        }
        XCTAssertTrue(values.isEmpty)
        let toggle = try XCTUnwrap(cell.currentAccessoryView as? UISwitch)
        toggle.setOn(true, animated: false)
        toggle.sendActions(for: .valueChanged)
        XCTAssertEqual(values, [true])
        cell.configure(BoneCellContent(title: "更新"), accessory: .toggle(isOn: false))
        XCTAssertEqual(values, [true])
        let updatedToggle = try XCTUnwrap(cell.currentAccessoryView as? UISwitch)
        updatedToggle.sendActions(for: .valueChanged)
        XCTAssertEqual(values, [true, false])
    }

    @MainActor
    func testTextAndNumberConfigurationIsSilentAndDetachedControlsCannotEmit() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        var texts: [String] = []
        var numbers: [Double] = []
        cell.onAccessoryValueChanged = { value in
            switch value {
            case .text(let text):
                texts.append(text)
            case .number(let number):
                numbers.append(number)
            case .toggle:
                XCTFail("不应收到开关事件")
            }
        }
        for index in 0..<5 {
            cell.configure(BoneCellContent(title: "输入"), accessory: .textField(text: "\(index)", placeholder: "请输入"))
        }
        let field = try XCTUnwrap(cell.currentAccessoryView as? UITextField)
        XCTAssertEqual(field.text, "4")
        XCTAssertTrue(texts.isEmpty)
        field.text = "用户输入"
        field.sendActions(for: .editingChanged)
        XCTAssertEqual(texts, ["用户输入"])
        for _ in 0..<5 {
            cell.configure(BoneCellContent(title: "数量"), accessory: .stepper(value: 3, range: 0...10, step: 1))
        }
        XCTAssertTrue(numbers.isEmpty)
        XCTAssertNil(field.superview)
        XCTAssertEqual(field.text ?? "", "")
        field.sendActions(for: .editingChanged)
        XCTAssertEqual(texts, ["用户输入"])
        let stepper = try XCTUnwrap(cell.currentAccessoryView as? UIStepper)
        stepper.value = 4
        stepper.sendActions(for: .valueChanged)
        XCTAssertEqual(numbers, [4])
        cell.configure(BoneCellContent(title: "无附件"))
        stepper.sendActions(for: .valueChanged)
        XCTAssertEqual(numbers, [4])
    }

    @MainActor
    func testStepperClampsValueAndRepairsInvalidStepAndInfiniteBounds() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        let content = BoneCellContent(title: "步进")
        cell.configure(content, accessory: .stepper(value: 90, range: -3...7, step: -2))
        let stepper = try XCTUnwrap(cell.currentAccessoryView as? UIStepper)
        XCTAssertEqual(stepper.minimumValue, -3)
        XCTAssertEqual(stepper.maximumValue, 7)
        XCTAssertEqual(stepper.value, 7)
        XCTAssertGreaterThan(stepper.stepValue, 0)
        cell.configure(content, accessory: .stepper(value: .nan, range: -8 ... -2, step: .nan))
        XCTAssertEqual(stepper.value, -8)
        XCTAssertTrue(stepper.stepValue.isFinite)
        XCTAssertGreaterThan(stepper.stepValue, 0)
        cell.configure(content, accessory: .stepper(value: -.infinity, range: 1...4, step: 100))
        XCTAssertEqual(stepper.value, 1)
        XCTAssertLessThanOrEqual(stepper.stepValue, 3)
        cell.configure(content, accessory: .stepper(value: .infinity, range: -Double.infinity...Double.infinity, step: .infinity))
        XCTAssertTrue(stepper.minimumValue.isFinite)
        XCTAssertTrue(stepper.maximumValue.isFinite)
        XCTAssertTrue(stepper.value.isFinite)
        XCTAssertTrue(stepper.stepValue.isFinite)
        cell.configure(content, accessory: .stepper(value: 100, range: 3...3, step: 1))
        XCTAssertEqual(stepper.value, 3)
        XCTAssertFalse(stepper.isEnabled)
    }

    @MainActor
    func testConfigureReplacesCustomAccessoryAndOldContentWithoutReuse() {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        let customView = UIView()
        NSLayoutConstraint.activate([
            customView.widthAnchor.constraint(equalToConstant: 60),
            customView.heightAnchor.constraint(equalToConstant: 28)
        ])
        let originalConstraintCount = customView.constraints.count
        cell.configure(
            BoneCellContent(title: "旧", detail: "详情", image: UIImage(systemName: "photo")),
            accessory: .custom(customView)
        )
        XCTAssertTrue(cell.currentAccessoryView === customView)
        cell.configure(BoneCellContent(title: "新"))
        XCTAssertNil(cell.currentAccessoryView)
        XCTAssertNil(customView.superview)
        XCTAssertEqual(customView.constraints.count, originalConstraintCount)
        XCTAssertEqual(cell.textContentView.titleLabel.text, "新")
        XCTAssertNil(cell.textContentView.detailLabel.text)
        XCTAssertTrue(cell.textContentView.detailLabel.isHidden)
        XCTAssertNil(cell.textContentView.imageView.image)
        XCTAssertTrue(cell.textContentView.imageView.isHidden)
        cell.configure(BoneCellContent(title: "进入"), accessory: .disclosureIndicator)
        XCTAssertTrue(cell.currentAccessoryView is UIImageView)
    }

    @MainActor
    func testImageRemovalRestoresFreshLayoutWithoutPlaceholder() throws {
        let view = BoneTextContentView(frame: .zero)
        let freshView = BoneTextContentView(frame: .zero)
        let image = try XCTUnwrap(UIImage(systemName: "photo"))
        let content = BoneCellContent(title: "短标题")
        let proposal = CGSize(width: 240, height: CGFloat.greatestFiniteMagnitude)
        view.configure(BoneCellContent(title: content.title, image: image))
        let withImage = view.sizeThatFits(proposal)
        view.frame = CGRect(origin: .zero, size: withImage)
        view.layoutIfNeeded()
        XCTAssertGreaterThanOrEqual(view.titleLabel.convert(.zero, to: view).x, 51)
        view.configure(content)
        freshView.configure(content)
        let withoutImage = view.sizeThatFits(proposal)
        let freshSize = freshView.sizeThatFits(proposal)
        view.frame.size = withoutImage
        view.layoutIfNeeded()
        XCTAssertTrue(view.imageView.isHidden)
        XCTAssertNil(view.imageView.image)
        XCTAssertEqual(withoutImage.height, freshSize.height, accuracy: 0.5)
        XCTAssertEqual(view.titleLabel.convert(.zero, to: view).x, 0, accuracy: 0.5)
        view.configure(BoneCellContent(title: content.title, image: image))
        XCTAssertFalse(view.imageView.isHidden)
        XCTAssertEqual(view.sizeThatFits(proposal).height, withImage.height, accuracy: 0.5)
    }

    @MainActor
    func testTextViewMeasuresMultipleLinesAtNarrowWidths() {
        let view = BoneTextContentView(frame: .zero)
        view.configure(BoneCellContent(
            title: String(repeating: "长标题应自动换行并完整显示。", count: 12),
            detail: String(repeating: "这里还有多行详情。", count: 8)
        ))
        let wide = view.sizeThatFits(CGSize(width: 360, height: CGFloat.greatestFiniteMagnitude))
        let narrow = view.sizeThatFits(CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertEqual(narrow.width, 100, accuracy: 0.5)
        XCTAssertTrue(narrow.height.isFinite)
        XCTAssertEqual(view.titleLabel.numberOfLines, 0)
        XCTAssertEqual(view.detailLabel.numberOfLines, 0)
        XCTAssertTrue(view.titleLabel.adjustsFontForContentSizeCategory)
        XCTAssertTrue(view.detailLabel.adjustsFontForContentSizeCategory)
        let automatic = view.systemLayoutSizeFitting(
            CGSize(width: 100, height: 0),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        XCTAssertEqual(automatic.height, narrow.height, accuracy: 1)
    }

    @MainActor
    func testCardPositionsApplyCornersSeparatorsAndInsets() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        cell.configure(BoneCellContent(title: "卡片"))
        let card = try XCTUnwrap(cell.cardContentView as? BoneCellCardView)
        let positions: [(BoneCellPosition, CACornerMask, Bool)] = [
            (.single, [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner], false),
            (.first, [.layerMinXMinYCorner, .layerMaxXMinYCorner], true),
            (.middle, [], true),
            (.last, [.layerMinXMaxYCorner, .layerMaxXMaxYCorner], false)
        ]
        for (position, corners, showsSeparator) in positions {
            cell.cardAppearance = .groupedCard(position: position, inset: 13, radius: 17)
            XCTAssertEqual(card.layer.maskedCorners, corners)
            XCTAssertEqual(card.separatorView.isHidden, !showsSeparator)
            if case .middle = position {
                XCTAssertEqual(card.layer.cornerRadius, 0)
            } else {
                XCTAssertEqual(card.layer.cornerRadius, 17)
            }
        }
        let fitted = self.fittedSize(of: cell, width: 220)
        cell.frame = CGRect(origin: .zero, size: fitted)
        cell.layoutIfNeeded()
        XCTAssertEqual(card.frame.minX, 13, accuracy: 0.5)
        XCTAssertEqual(card.frame.width, cell.contentView.bounds.width - 26, accuracy: 0.5)
    }

    @MainActor
    func testSeparatorColorAndPhysicalInsetsFollowChangesAndBounds() {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        let card = BoneCellCardView(frame: .zero)
        card.install(in: host)
        var appearance = BoneCellAppearance.groupedCard(position: .middle, inset: 0)
        appearance.separatorLeftInset = 15
        appearance.separatorRightInset = 7
        appearance.separatorColor = UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.15) : UIColor.black.withAlphaComponent(0.08)
        }
        card.appearance = appearance
        let cases: [(width: CGFloat, left: CGFloat, right: CGFloat, lineWidth: CGFloat)] = [
            (240, 15, 7, 218), (20, 15, 5, 0), (8, 8, 0, 0), (0, 0, 0, 0), (240, 15, 7, 218)
        ]
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            card.semanticContentAttribute = direction
            for value in cases {
                host.frame.size.width = value.width
                host.layoutIfNeeded()
                XCTAssertEqual(card.separatorView.frame.minX, value.left, accuracy: 0.5)
                XCTAssertEqual(card.bounds.maxX - card.separatorView.frame.maxX, value.right, accuracy: 0.5)
                XCTAssertEqual(card.separatorView.frame.width, value.lineWidth, accuracy: 0.5)
                XCTAssertEqual(card.separatorView.frame.maxY, card.bounds.maxY, accuracy: 0.5)
                XCTAssertFalse(card.separatorView.isHidden)
            }
        }
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            XCTAssertEqual(card.separatorView.backgroundColor?.resolvedColor(with: traits), appearance.separatorColor.resolvedColor(with: traits))
        }
        appearance.separatorLeftInset = 23
        appearance.separatorRightInset = 11
        appearance.separatorColor = .systemBlue
        card.appearance = appearance
        host.layoutIfNeeded()
        XCTAssertEqual(card.separatorView.frame.minX, 23, accuracy: 0.5)
        XCTAssertEqual(card.bounds.maxX - card.separatorView.frame.maxX, 11, accuracy: 0.5)
        XCTAssertEqual(card.separatorView.backgroundColor, .systemBlue)
    }

    @MainActor
    func testSeparatorInsetsHandleInvalidValuesAndCellReuse() throws {
        let card = BoneCellCardView(frame: CGRect(x: 0, y: 0, width: 240, height: 80))
        var appearance = BoneCellAppearance.groupedCard(position: .middle, inset: 0)
        for insets: (CGFloat, CGFloat) in [(.nan, -10), (-20, .infinity)] {
            appearance.separatorLeftInset = insets.0
            appearance.separatorRightInset = insets.1
            card.appearance = appearance
            card.layoutIfNeeded()
            XCTAssertEqual(card.separatorView.frame.minX, 0, accuracy: 0.5)
            XCTAssertEqual(card.separatorView.frame.width, 240, accuracy: 0.5)
        }
        appearance.separatorLeftInset = .greatestFiniteMagnitude
        appearance.separatorRightInset = .greatestFiniteMagnitude
        card.appearance = appearance
        card.layoutIfNeeded()
        XCTAssertEqual(card.separatorView.frame.minX, 240, accuracy: 0.5)
        XCTAssertEqual(card.separatorView.frame.width, 0, accuracy: 0.5)

        let table = BoneTableCell(style: .default, reuseIdentifier: "separator")
        let collection = BoneCollectionCell(frame: .zero)
        table.cardAppearance = appearance
        collection.cardAppearance = appearance
        table.prepareForReuse()
        collection.prepareForReuse()
        for view in [table.cardContentView, collection.cardContentView] {
            let reusedCard = try XCTUnwrap(view as? BoneCellCardView)
            XCTAssertEqual(reusedCard.appearance.separatorLeftInset, 0)
            XCTAssertEqual(reusedCard.appearance.separatorRightInset, 0)
            XCTAssertEqual(reusedCard.appearance.separatorColor, .separator)
            XCTAssertTrue(reusedCard.separatorView.isHidden)
        }
    }

    @MainActor
    func testSelectionAndHighlightPreserveContentAndDynamicColors() async {
        let nativeCell = UITableViewCell(style: .default, reuseIdentifier: nil)
        nativeCell.selectionStyle = .none
        nativeCell.setSelected(true, animated: false)
        XCTAssertTrue(nativeCell.isSelected)
        nativeCell.setHighlighted(true, animated: false)
        XCTAssertTrue(nativeCell.isHighlighted)
        nativeCell.setSelected(false, animated: false)
        nativeCell.setHighlighted(false, animated: false)
        // iOS 26 原生单元格即使不播放动画，也可能延迟完成取消选中。
        let nativeDeselection = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "selected == NO AND highlighted == NO"), object: nativeCell
        )
        await self.fulfillment(of: [nativeDeselection], timeout: 2)
        XCTAssertFalse(nativeCell.isSelected)
        XCTAssertFalse(nativeCell.isHighlighted)

        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        var appearance = BoneCellAppearance()
        appearance.backgroundColor = .systemBackground
        appearance.selectedBackgroundColor = .secondarySystemBackground
        cell.cardAppearance = appearance
        cell.configure(BoneCellContent(title: "标题", detail: "详情"), accessory: .toggle(isOn: true))
        cell.setSelected(true, animated: false)
        XCTAssertTrue(cell.isSelected)
        XCTAssertEqual(cell.cardContentView.backgroundColor, appearance.selectedBackgroundColor)
        XCTAssertEqual(cell.textContentView.titleLabel.text, "标题")
        XCTAssertFalse(cell.textContentView.isHidden)
        XCTAssertNotNil(cell.currentAccessoryView?.superview)
        cell.configure(BoneCellContent(title: "新标题"))
        XCTAssertTrue(cell.isSelected)
        XCTAssertEqual(cell.textContentView.titleLabel.text, "新标题")
        cell.setHighlighted(true, animated: false)
        XCTAssertTrue(cell.isHighlighted)
        cell.setSelected(false, animated: false)
        XCTAssertEqual(cell.cardContentView.backgroundColor, appearance.selectedBackgroundColor)
        cell.setHighlighted(false, animated: false)
        let deselection = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "selected == NO AND highlighted == NO"), object: cell
        )
        await self.fulfillment(of: [deselection], timeout: 2)
        XCTAssertFalse(cell.isSelected)
        XCTAssertFalse(cell.isHighlighted)
        XCTAssertEqual(cell.cardContentView.backgroundColor, appearance.backgroundColor)
        cell.setHighlighted(true, animated: false)
        XCTAssertFalse(cell.isSelected)
        XCTAssertTrue(cell.isHighlighted)
        XCTAssertEqual(cell.cardContentView.backgroundColor, appearance.selectedBackgroundColor)
        XCTAssertEqual(cell.textContentView.titleLabel.text, "新标题")
        cell.setHighlighted(false, animated: false)
        XCTAssertFalse(cell.isSelected)
        XCTAssertFalse(cell.isHighlighted)
        XCTAssertEqual(cell.cardContentView.backgroundColor, appearance.backgroundColor)
        let light = UITraitCollection(userInterfaceStyle: .light)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertNotEqual(
            cell.cardContentView.backgroundColor?.resolvedColor(with: light),
            cell.cardContentView.backgroundColor?.resolvedColor(with: dark)
        )
    }

    @MainActor
    func testCardContainerSupportsCompleteSubclassConstraintChain() {
        let cell = BoneCardContainerCell(style: .default, reuseIdentifier: "container")
        let label = UILabel()
        label.numberOfLines = 0
        label.text = String(repeating: "自定义子类内容也应完整测高。", count: 16)
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.cardContentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: cell.cardContentView.topAnchor, constant: 10),
            label.leadingAnchor.constraint(equalTo: cell.cardContentView.leadingAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: cell.cardContentView.bottomAnchor, constant: -10),
            label.trailingAnchor.constraint(equalTo: cell.cardContentView.trailingAnchor, constant: -10)
        ])
        let wide = self.fittedSize(of: cell.contentView, width: 340)
        let narrow = self.fittedSize(of: cell.contentView, width: 140)
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertGreaterThan(wide.height, 20)
    }

    @MainActor
    func testNarrowTableCellWrapsTextAndPlacesAccessoryBelowContent() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "cell")
        cell.configure(
            BoneCellContent(title: String(repeating: "窄宽度长标题自动换行。", count: 12), detail: "多行详情"),
            accessory: .stepper(value: 2, range: 0...10, step: 1)
        )
        let wide = self.fittedSize(of: cell, width: 360)
        let narrow = self.fittedSize(of: cell, width: 120)
        XCTAssertGreaterThan(narrow.height, wide.height)
        XCTAssertTrue(narrow.height.isFinite)
        cell.frame = CGRect(origin: .zero, size: narrow)
        cell.layoutIfNeeded()
        let accessory = try XCTUnwrap(cell.currentAccessoryView)
        let textFrame = cell.textContentView.convert(cell.textContentView.bounds, to: cell.cardContentView)
        let accessoryFrame = accessory.convert(accessory.bounds, to: cell.cardContentView)
        XCTAssertGreaterThan(cell.textContentView.titleLabel.bounds.height, cell.textContentView.titleLabel.font.lineHeight)
        XCTAssertGreaterThan(cell.textContentView.bounds.width, 0)
        XCTAssertGreaterThanOrEqual(accessoryFrame.minY, textFrame.maxY + 11)
        XCTAssertFalse(cell.textContentView.hasAmbiguousLayout)
        cell.configure(BoneCellContent(title: "恢复普通布局"))
        let short = self.fittedSize(of: cell, width: 120)
        XCTAssertLessThan(short.height, narrow.height)
    }

    @MainActor
    func testCollectionSelfSizingCopiesAttributesAndReuseClearsState() {
        let cell = BoneCollectionCell(frame: .zero)
        cell.configure(BoneCellContent(
            title: String(repeating: "网格中的长文字需要换行。", count: 12),
            detail: "详情",
            image: UIImage(systemName: "photo")
        ))
        cell.cardAppearance = .groupedCard(position: .single)
        let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: 0, section: 0))
        attributes.size = CGSize(width: 160, height: 1)
        let narrow = cell.preferredLayoutAttributesFitting(attributes)
        XCTAssertFalse(narrow === attributes)
        XCTAssertEqual(attributes.size.height, 1)
        XCTAssertEqual(narrow.size.width, 160)
        XCTAssertGreaterThan(narrow.size.height, 1)
        attributes.size.width = 340
        let wide = cell.preferredLayoutAttributesFitting(attributes)
        XCTAssertGreaterThan(narrow.size.height, wide.size.height)
        cell.isSelected = true
        cell.isHighlighted = true
        cell.isHidden = true
        cell.contentView.isHidden = true
        cell.cardContentView.isHidden = true
        cell.prepareForReuse()
        XCTAssertFalse(cell.isSelected)
        XCTAssertFalse(cell.isHighlighted)
        XCTAssertFalse(cell.isHidden)
        XCTAssertFalse(cell.contentView.isHidden)
        XCTAssertFalse(cell.cardContentView.isHidden)
        XCTAssertNil(cell.textContentView.titleLabel.text)
        XCTAssertNil(cell.textContentView.detailLabel.text)
        XCTAssertNil(cell.textContentView.imageView.image)
        XCTAssertEqual(cell.cardAppearance.edgeInsets, .zero)
        cell.configure(BoneCellContent(title: "短内容"))
        attributes.size.width = 160
        XCTAssertLessThan(cell.preferredLayoutAttributesFitting(attributes).size.height, narrow.size.height)
    }

    @MainActor
    func testToggleVisualBoundsRemainVisibleAfterLayoutAndResize() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        let cell = BoneTableCell(style: .default, reuseIdentifier: "toggle-visibility")
        cell.cardAppearance = .groupedCard(position: .single)
        controller.view.addSubview(cell)
        for direction in [UISemanticContentAttribute.forceLeftToRight, .forceRightToLeft] {
            cell.semanticContentAttribute = direction
            for isOn in [false, true] {
                cell.configure(BoneCellContent(title: "启用选项", detail: "值由宿主管理"), accessory: .toggle(isOn: isOn))
                let toggle = try XCTUnwrap(cell.currentAccessoryView as? UISwitch)
                for width in [CGFloat(360), 280, 140, 360] {
                    let fitted = self.fittedSize(of: cell, width: width)
                    cell.frame = CGRect(origin: .zero, size: fitted)
                    controller.view.layoutIfNeeded()
                    cell.setNeedsLayout()
                    cell.layoutIfNeeded()
                    toggle.layoutIfNeeded()
                    print("Toggle geometry width=\(width) intrinsic=\(toggle.intrinsicContentSize) bounds=\(toggle.bounds) frame=\(toggle.frame) alignment=\(toggle.alignmentRectInsets) container=\(toggle.superview?.bounds ?? .zero)")
                    var ancestor = toggle.superview
                    while let view = ancestor {
                        if view.clipsToBounds {
                            let frame = toggle.convert(toggle.bounds, to: view)
                            XCTAssertGreaterThanOrEqual(frame.minX, view.bounds.minX - 0.5, "开关左侧被裁切")
                            XCTAssertLessThanOrEqual(frame.maxX, view.bounds.maxX + 0.5, "开关右侧被裁切")
                            XCTAssertGreaterThanOrEqual(frame.minY, view.bounds.minY - 0.5, "开关顶部被裁切")
                            XCTAssertLessThanOrEqual(frame.maxY, view.bounds.maxY + 0.5, "开关底部被裁切")
                        }
                        if view === cell { break }
                        ancestor = view.superview
                    }
                }
            }
        }
    }

    @MainActor
    private func fittedSize(of view: UIView, width: CGFloat) -> CGSize {
        return view.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
    }
}
