import UIKit
import XCTest
@testable import BoneTableKit

final class MaterialTests: XCTestCase {
    @MainActor
    func testDefaultMaterialRemainsPlainInBothCellBranches() throws {
        let table = BoneTableCell(style: .default, reuseIdentifier: "plain")
        let collection = BoneCollectionCell(frame: .zero)
        for view in [table.cardContentView, collection.cardContentView] {
            let card = try XCTUnwrap(view as? BoneCellCardView)
            XCTAssertEqual(card.appearance.material, .plain)
            XCTAssertEqual(card.effectiveMaterial, .plain)
            XCTAssertNil(card.materialView)
            XCTAssertTrue(card.materialHighlightView.isHidden)
            XCTAssertEqual(card.backgroundColor, card.appearance.backgroundColor)
        }
    }

    @MainActor
    func testGlassBackgroundStaysBehindContentAndTracksResizing() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "glass")
        cell.configure(BoneCellContent(title: "玻璃", detail: "内容保持原有层级"), accessory: .toggle(isOn: true))
        let card = try XCTUnwrap(cell.cardContentView as? BoneCellCardView)
        card.reduceTransparencyOverride = false
        var appearance = BoneCellAppearance.groupedCard(position: .first, inset: 12, radius: 26)
        appearance.material = .glass
        cell.cardAppearance = appearance
        for width in [CGFloat(320), 600, 320] {
            cell.frame = CGRect(x: 0, y: 0, width: width, height: 120)
            cell.setNeedsLayout()
            cell.layoutIfNeeded()
            let material = try XCTUnwrap(card.materialView)
            XCTAssertTrue(material.effect is UIBlurEffect)
            XCTAssertFalse(material.isUserInteractionEnabled)
            XCTAssertTrue(material.accessibilityElementsHidden)
            XCTAssertTrue(card.subviews.first === material)
            XCTAssertTrue(cell.textContentView.isDescendant(of: card))
            XCTAssertEqual(material.frame, card.bounds)
            XCTAssertEqual(material.alpha, 1)
            XCTAssertEqual(card.alpha, 1)
            XCTAssertEqual(card.backgroundColor, .clear)
            XCTAssertEqual(card.layer.maskedCorners, [.layerMinXMinYCorner, .layerMaxXMinYCorner])
            XCTAssertEqual(card.layer.cornerRadius, 26)
        }
    }

    @MainActor
    func testLiquidGlassUsesNativeEffectOrOlderSystemFallbackAndKeepsViewForHighlight() throws {
        let card = BoneCellCardView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
        card.reduceTransparencyOverride = false
        var appearance = BoneCellAppearance.groupedCard(position: .single)
        appearance.material = .liquidGlass
        card.appearance = appearance
        let view = try XCTUnwrap(card.materialView)
        let effect = try XCTUnwrap(view.effect)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(card.effectiveMaterial, .liquidGlass)
            XCTAssertTrue(effect is UIGlassEffect)
        } else {
            XCTAssertEqual(card.effectiveMaterial, .glass)
            XCTAssertTrue(effect is UIBlurEffect)
        }
        for emphasized in [true, false, true, false] {
            card.isEmphasized = emphasized
            XCTAssertTrue(card.materialView === view)
            if #available(iOS 26.0, *) {
                XCTAssertTrue(card.materialView?.effect is UIGlassEffect)
            } else {
                XCTAssertTrue(card.materialView?.effect is UIBlurEffect)
            }
            XCTAssertEqual(card.materialHighlightView.isHidden, !emphasized)
            XCTAssertEqual(card.materialHighlightView.backgroundColor, appearance.selectedBackgroundColor)
        }
        XCTAssertEqual(card.appearance.material, .liquidGlass)
    }

    @MainActor
    func testMaterialRoundTripsRemoveEffectsAndReuseResetsBothCellBranches() throws {
        let table = BoneTableCell(style: .default, reuseIdentifier: "reuse")
        let collection = BoneCollectionCell(frame: .zero)
        let tableCard = try XCTUnwrap(table.cardContentView as? BoneCellCardView)
        let collectionCard = try XCTUnwrap(collection.cardContentView as? BoneCellCardView)
        tableCard.reduceTransparencyOverride = false
        collectionCard.reduceTransparencyOverride = false
        for material in [BoneCellMaterial.glass, .liquidGlass, .glass, .plain, .liquidGlass] {
            table.cardAppearance.material = material
            collection.cardAppearance.material = material
            for card in [tableCard, collectionCard] {
                XCTAssertEqual(card.materialView == nil, material == .plain)
                XCTAssertLessThanOrEqual(card.subviews.filter { $0 is UIVisualEffectView }.count, 1)
            }
        }
        table.prepareForReuse()
        collection.prepareForReuse()
        XCTAssertEqual(table.cardAppearance.material, .plain)
        XCTAssertEqual(collection.cardAppearance.material, .plain)
        for card in [tableCard, collectionCard] {
            XCTAssertNil(card.materialView)
            XCTAssertFalse(card.subviews.contains { $0 is UIVisualEffectView })
            XCTAssertTrue(card.materialHighlightView.isHidden)
            XCTAssertEqual(card.backgroundColor, card.appearance.backgroundColor)
        }
    }

    @MainActor
    func testReducedTransparencyUsesOpaqueFallbackAndRecoversRequestedMaterial() {
        let card = BoneCellCardView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
        card.reduceTransparencyOverride = false
        var appearance = BoneCellAppearance()
        appearance.material = .glass
        appearance.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.3)
        appearance.selectedBackgroundColor = UIColor.systemRed.withAlphaComponent(0.2)
        card.appearance = appearance
        XCTAssertNotNil(card.materialView)
        card.reduceTransparencyOverride = true
        XCTAssertEqual(card.effectiveMaterial, .plain)
        XCTAssertNil(card.materialView)
        XCTAssertEqual(card.backgroundColor?.resolvedColor(with: card.traitCollection).cgColor.alpha, 1)
        card.isEmphasized = true
        XCTAssertFalse(card.materialHighlightView.isHidden)
        XCTAssertEqual(card.backgroundColor?.resolvedColor(with: card.traitCollection).cgColor.alpha, 1)
        XCTAssertEqual(card.appearance.material, .glass)
        card.reduceTransparencyOverride = false
        XCTAssertEqual(card.effectiveMaterial, .glass)
        XCTAssertNotNil(card.materialView)
    }

    @MainActor
    func testHighContrastUsesSolidBackground() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("此回归使用 iOS 17 的局部 trait 覆盖，不修改系统设置") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        let card = BoneCellCardView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
        controller.view.addSubview(card)
        card.reduceTransparencyOverride = false
        var appearance = BoneCellAppearance()
        appearance.material = .glass
        card.appearance = appearance
        card.traitOverrides.accessibilityContrast = .high
        card.updateTraitsIfNeeded()
        XCTAssertEqual(card.traitCollection.accessibilityContrast, .high)
        XCTAssertEqual(card.effectiveMaterial, .plain)
        XCTAssertNil(card.materialView)
        card.traitOverrides.accessibilityContrast = .normal
        card.updateTraitsIfNeeded()
        XCTAssertEqual(card.effectiveMaterial, .glass)
        XCTAssertNotNil(card.materialView)
    }

    @MainActor
    func testMaterialsDoNotChangeTableOrCollectionSelfSizing() {
        let table = BoneTableCell(style: .default, reuseIdentifier: "size")
        table.configure(BoneCellContent(title: "多行内容", detail: String(repeating: "材质切换保持内容测量。", count: 10)))
        let collection = BoneCollectionCell(frame: .zero)
        collection.configure(BoneCellContent(title: "网格内容", detail: String(repeating: "实际宽度决定高度。", count: 10)))
        for width in [CGFloat(320), 160, 320] {
            table.cardAppearance.material = .plain
            collection.cardAppearance.material = .plain
            let tableSize = self.fittedSize(of: table, width: width)
            let collectionSize = self.fittedSize(of: collection, width: width)
            for material in [BoneCellMaterial.glass, .liquidGlass] {
                table.cardAppearance.material = material
                collection.cardAppearance.material = material
                let newTableSize = self.fittedSize(of: table, width: width)
                let newCollectionSize = self.fittedSize(of: collection, width: width)
                XCTAssertEqual(newTableSize.height, tableSize.height, accuracy: 1)
                XCTAssertEqual(newCollectionSize.height, collectionSize.height, accuracy: 1)
                table.frame = CGRect(origin: .zero, size: newTableSize)
                collection.frame = CGRect(origin: .zero, size: newCollectionSize)
                table.layoutIfNeeded()
                collection.layoutIfNeeded()
            }
        }
    }

    @MainActor
    func testMaterialChangesKeepFormAccessoryAndDoNotEmitEditingEvents() throws {
        let cell = BoneTableCell(style: .default, reuseIdentifier: "form")
        cell.configure(BoneCellContent(title: "名称"), accessory: .textField(text: "draft", placeholder: nil))
        let field = try XCTUnwrap(cell.currentAccessoryView as? UITextField)
        var values: [String] = []
        cell.onAccessoryValueChanged = { value in if case .text(let text) = value { values.append(text) } }
        for material in BoneCellMaterial.allCases + BoneCellMaterial.allCases.reversed() {
            cell.cardAppearance.material = material
            XCTAssertTrue(cell.currentAccessoryView === field)
            XCTAssertEqual(field.text, "draft")
            XCTAssertTrue(values.isEmpty)
        }
        field.text = "draft-kept"
        field.sendActions(for: .editingChanged)
        XCTAssertEqual(values, ["draft-kept"])
    }

    @MainActor
    func testGroupedLiquidGlassKeepsNativeEdgesOutsideInternalSeamsAndResetsLayout() throws {
        let table = BoneTableCell(style: .default, reuseIdentifier: "joined-glass")
        let collection = BoneCollectionCell(frame: .zero)
        for cell in [table as UIView, collection as UIView] {
            let content = (cell as? BoneTableCell)?.cardContentView ?? collection.cardContentView
            let card = try XCTUnwrap(content as? BoneCellCardView)
            card.reduceTransparencyOverride = false
            for size in [CGSize(width: 320, height: 100), CGSize(width: 160, height: 44), CGSize(width: 600, height: 180)] {
                cell.frame = CGRect(origin: .zero, size: size)
                for position in [BoneCellPosition.single, .first, .middle, .last, .single] {
                    var appearance = BoneCellAppearance.groupedCard(position: position, radius: 26)
                    appearance.material = .liquidGlass
                    appearance.separatorColor = .systemRed
                    appearance.separatorLeftInset = 15
                    card.appearance = appearance
                    cell.setNeedsLayout()
                    cell.layoutIfNeeded()
                    let material = try XCTUnwrap(card.materialView)
                    XCTAssertTrue(card.clipsToBounds)
                    XCTAssertEqual(material.frame.minX, card.bounds.minX)
                    XCTAssertEqual(material.frame.width, card.bounds.width)
                    if #available(iOS 26.0, *) {
                        if position == .middle || position == .last {
                            XCTAssertLessThan(material.frame.minY, card.bounds.minY, "组内上沿的玻璃高光应位于裁切区域外")
                        } else {
                            XCTAssertEqual(material.frame.minY, card.bounds.minY)
                        }
                        if position == .first || position == .middle {
                            XCTAssertGreaterThan(material.frame.maxY, card.bounds.maxY, "组内下沿的玻璃高光应位于裁切区域外")
                        } else {
                            XCTAssertEqual(material.frame.maxY, card.bounds.maxY)
                        }
                    } else {
                        XCTAssertEqual(material.frame, card.bounds, "旧系统模糊回退不应延伸")
                    }
                    XCTAssertEqual(card.separatorView.backgroundColor, .systemRed)
                    XCTAssertEqual(card.separatorView.frame.minX, 15)
                    XCTAssertEqual(card.separatorView.isHidden, !appearance.showsSeparator)
                    card.appearance.material = .glass
                    XCTAssertEqual(material.frame, card.bounds, "切回玻璃应立即恢复背景尺寸")
                    card.appearance.material = .plain
                    XCTAssertNil(card.materialView)
                }
            }
        }
    }

    @MainActor
    private func fittedSize(of view: UIView, width: CGFloat) -> CGSize {
        view.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        )
    }
}
