import XCTest

final class ComponentCatalogUITests: XCTestCase {
    @MainActor
    func testLaunchShowsSixComponents() {
        let app = XCUIApplication()
        app.launch()
        let list = app.tables["demo.catalog"]
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        XCTAssertEqual(list.cells.count, 6)
        for module in ["shell", "table", "tabs", "slider", "toggle", "zoom"] {
            XCTAssertTrue(list.cells["demo.catalog.\(module)"].exists)
        }
    }

    @MainActor
    func testShellOpensSDKContainerPreviews() {
        let app = self.open("shell")
        let scenario = app.segmentedControls["demo.shell.scenario"]
        let navigationStyle = app.buttons["parameter.shell.navigationController.navigationBarPresentation"]
        XCTAssertFalse(app.buttons["demo.shell.tabs"].exists)
        self.tap(navigationStyle)
        self.tap(app.buttons["经典栏"])
        self.attachScreen("shell-navigation-settings")

        self.tap(app.buttons["demo.shell.navigation"])
        self.tap(app.buttons["demo.shell.navigation.push"])
        self.tap(app.buttons["demo.shell.navigation.pop"])
        self.tap(app.buttons["parameter.section.运行详情"])
        self.assertLabel(app.staticTexts["demo.shell.fixture.status"], contains: "classic → classic")
        self.tap(app.buttons["demo.shell.fixture.close"].firstMatch)
        XCTAssertEqual(navigationStyle.value as? String, "经典栏")

        self.tap(scenario.buttons["标签栏"])
        XCTAssertFalse(app.buttons["demo.shell.navigation"].exists)
        self.tap(app.buttons["demo.shell.tabs"])
        self.tap(app.buttons["demo.shell.tabs.updateItem"])
        self.assertLabel(app.staticTexts["demo.shell.fixture.events"], contains: "updateTabItem true")
        self.tap(app.buttons["demo.shell.fixture.close"].firstMatch)

        self.tap(scenario.buttons["分栏"])
        self.tap(app.buttons["demo.shell.split"])
        self.tap(app.buttons["demo.shell.split.close"].firstMatch)
        XCTAssertTrue(scenario.buttons["分栏"].isSelected)

        self.tap(scenario.buttons["导航栏"])
        XCTAssertEqual(navigationStyle.value as? String, "经典栏")
        self.tap(app.buttons["action.demo.shell.reset"])
        let reset = app.alerts["恢复默认设置？"]
        self.tap(reset.buttons["取消"])
        XCTAssertEqual(navigationStyle.value as? String, "经典栏")
        self.tap(app.buttons["action.demo.shell.reset"])
        self.tap(reset.buttons["恢复默认"])
        XCTAssertEqual(navigationStyle.value as? String, "继承默认")
    }

    @MainActor
    func testShellBackgroundExplainsTheRemoteInput() {
        let app = self.open("shell")
        self.tap(app.segmentedControls["demo.shell.scenario"].buttons["背景"])
        let status = app.staticTexts["demo.shell.backgroundStatus"]
        self.assertLabel(status, contains: "已就绪")
        let address = app.textFields["parameter.shell.background.source.httpsURL"]
        XCTAssertFalse(address.exists)
        self.tap(app.buttons["parameter.shell.background.source"])
        self.tap(app.buttons["远程图片"])
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        self.assertLabel(status, contains: "等待 HTTPS 地址")
        self.tap(address)
        address.typeText("invalid")
        self.tap(app.buttons["demo.shell.background.applyRemote"])
        self.assertLabel(app.staticTexts["demo.shell.background.remoteStatus"], contains: "需有效的 HTTPS URL")
        self.attachScreen("shell-background-remote-input")
    }

    @MainActor
    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        self.add(attachment)
    }

    @MainActor
    func testTabsSelectByIDAndReset() {
        let app = self.open("tabs")
        let status = app.staticTexts["demo.tabs.status"]
        self.assertLabel(status, contains: "ID sample.a")
        self.tap(app.buttons["parameter.section.选择与回调"])
        self.tap(app.buttons["demo.tabs.selectID"])
        self.assertLabel(status, contains: "ID sample.b · 索引 1 · 回调 0")
        self.tap(app.buttons["sample.c"])
        self.assertLabel(status, contains: "ID sample.c · 索引 2 · 回调 1")
        self.tap(app.buttons["demo.tabs.reset"])
        self.assertLabel(status, contains: "ID sample.a · 索引 0 · 回调 0")
    }

    @MainActor
    func testSliderModeChangesThePreview() throws {
        let app = self.open("slider")
        let mode = app.segmentedControls["demo.slider.mode"]
        let styles = app.segmentedControls["demo.slider.slideStyle"]
        let status = app.staticTexts["demo.slider.status"]
        let reset = app.buttons["action.demo.slider.reset"]
        let sizes = app.buttons["parameter.section.尺寸与字体"]
        let height = app.buttons["parameter.Appearance.trackHeight"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(reset.frame.midX, mode.frame.midX)
        XCTAssertLessThan(reset.frame.maxY, mode.frame.minY)
        XCTAssertTrue(mode.buttons["滑动器"].isSelected)
        XCTAssertTrue(styles.buttons["内嵌式"].isSelected)
        XCTAssertGreaterThanOrEqual(styles.frame.minY, mode.frame.maxY)
        self.assertLabel(status, contains: "值 35")

        self.tap(styles.buttons["经典"])
        let classicSlider = app.sliders["demo.slider.classic"]
        XCTAssertTrue(classicSlider.waitForExistence(timeout: 5))
        self.assertLabel(status, contains: "值 35")
        self.attachScreen("slider-preview-classic")
        let start = classicSlider.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.5))
        let destination = classicSlider.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: destination)
        let valueText = status.label.split(separator: "·").first?.split(separator: " ").last
        let previousValue = try XCTUnwrap(valueText.flatMap { Int($0) })
        XCTAssertGreaterThan(previousValue, 50)
        XCTAssertLessThan(previousValue, 75)

        self.tap(mode.buttons["步进器"])
        XCTAssertTrue(mode.buttons["步进器"].isSelected)
        XCTAssertFalse(styles.exists)
        XCTAssertFalse(classicSlider.exists)
        self.assertLabel(status, contains: "值 35 · 范围 0–100 · 回调 0")
        XCTAssertFalse(app.buttons["parameter.section.缓冲、文字与事件"].exists)
        XCTAssertTrue(app.buttons["parameter.section.文字与事件"].exists)
        self.attachScreen("slider-preview-stepper")
        let slider = app.descendants(matching: .any)["demo.slider.control"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        let frame = slider.frame
        XCTAssertGreaterThan(frame.width, 54)
        XCTAssertEqual(frame.height, 44, accuracy: 0.5)
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.maxX - 18, dy: frame.minY + 1)).tap()
        self.assertLabel(status, contains: "值 36 · 范围 0–100 · 回调 1")
        self.tap(sizes)
        XCTAssertEqual(height.label, "可见高度")
        self.tap(height)
        self.tap(app.buttons["36 点"])
        XCTAssertEqual(height.value as? String, "36 点")
        self.tap(sizes)
        self.tap(mode.buttons["滑动器"])
        XCTAssertTrue(styles.buttons["经典"].isSelected)
        XCTAssertTrue(classicSlider.exists)
        self.assertLabel(status, contains: "值 \(previousValue) ·")
        self.tap(sizes)
        XCTAssertEqual(height.label, "轨道高度")
        XCTAssertEqual(height.value as? String, "自动")
        XCTAssertTrue(app.buttons["parameter.Appearance.thumbWidth"].exists)
        self.tap(sizes)
        self.tap(reset)
        self.assertLabel(status, contains: "值 35 · 范围 0–100 · 回调 0")
        XCTAssertTrue(mode.buttons["滑动器"].isSelected)
        XCTAssertTrue(styles.buttons["内嵌式"].isSelected)

        self.tap(mode.buttons["步进器"])
        self.assertLabel(status, contains: "值 36 · 范围 0–100 · 回调 1")
        self.tap(sizes)
        XCTAssertEqual(height.value as? String, "36 点")
        XCTAssertFalse(app.buttons["parameter.Appearance.thumbWidth"].exists)
        self.tap(reset)
        self.assertLabel(status, contains: "值 35 · 范围 0–100 · 回调 0")
        XCTAssertTrue(mode.buttons["步进器"].isSelected)
        self.tap(sizes)
        XCTAssertEqual(height.value as? String, "自动")
    }

    @MainActor
    func testStepperSurfaceCanBeChangedAndReset() {
        let app = self.open("slider")
        let mode = app.segmentedControls["demo.slider.mode"]
        let group = app.buttons["parameter.section.圆角与材质"]
        let corner = app.buttons["parameter.Appearance.stepperCornerRadius"]
        let border = app.buttons["parameter.Appearance.stepperBorderWidth"]
        let material = app.buttons["parameter.Appearance.stepperMaterial"]
        let buttonMaterial = app.buttons["parameter.Appearance.stepperButtonMaterial"]
        XCTAssertFalse(group.exists)
        self.tap(mode.buttons["步进器"])
        self.tap(group)
        XCTAssertEqual(corner.value as? String, "自动")
        XCTAssertEqual(border.value as? String, "0 点")
        XCTAssertEqual(material.value as? String, "实色")
        XCTAssertEqual(buttonMaterial.value as? String, "实色")
        self.attachScreen("stepper-surface-solid")
        self.tap(corner)
        self.tap(app.buttons["10 点"])
        XCTAssertEqual(corner.value as? String, "10 点")
        self.attachScreen("stepper-surface-rounded")
        self.tap(border)
        self.tap(app.buttons["2 点"])
        XCTAssertEqual(border.value as? String, "2 点")
        self.attachScreen("stepper-border-two")
        self.tap(border)
        self.tap(app.buttons["0 点"])
        XCTAssertEqual(border.value as? String, "0 点")
        self.attachScreen("stepper-border-zero")
        if #available(iOS 26.0, *) {
            self.tap(buttonMaterial)
            self.tap(app.buttons["液态玻璃"])
            XCTAssertEqual(buttonMaterial.value as? String, "液态玻璃")
            XCTAssertEqual(material.value as? String, "实色")
            self.attachScreen("stepper-button-glass-only")
            self.tap(material)
            self.tap(app.buttons["液态玻璃"])
            XCTAssertEqual(material.value as? String, "液态玻璃")
            XCTAssertEqual(buttonMaterial.value as? String, "液态玻璃")
            self.attachScreen("stepper-surface-glass")
        }
        self.tap(border)
        self.tap(app.buttons["1 点"])
        XCTAssertEqual(border.value as? String, "1 点")

        self.tap(mode.buttons["滑动器"])
        XCTAssertFalse(group.exists)
        self.tap(mode.buttons["步进器"])
        self.tap(group)
        XCTAssertEqual(corner.value as? String, "10 点")
        XCTAssertEqual(border.value as? String, "1 点")
        if #available(iOS 26.0, *) {
            XCTAssertEqual(material.value as? String, "液态玻璃")
            XCTAssertEqual(buttonMaterial.value as? String, "液态玻璃")
        }
        self.tap(app.buttons["action.demo.slider.reset"])
        self.tap(group)
        XCTAssertEqual(corner.value as? String, "自动")
        XCTAssertEqual(border.value as? String, "0 点")
        XCTAssertEqual(material.value as? String, "实色")
        XCTAssertEqual(buttonMaterial.value as? String, "实色")
    }


    @MainActor
    func testSwitchPageSeparatesUserAndProgrammaticChanges() {
        let app = self.open("toggle")
        let status = app.staticTexts["demo.switch.status"]
        let control = app.descendants(matching: .any)["demo.switch.control"].firstMatch
        self.assertLabel(status, contains: "状态 关 · 回调 0")
        self.tap(control)
        self.assertLabel(status, contains: "状态 开 · 回调 1")
        self.attachScreen("switch-demo-on")

        self.tap(app.buttons["parameter.section.状态与事件"])
        self.tap(app.buttons["demo.switch.setOn"])
        self.assertLabel(status, contains: "状态 关 · 回调 1")
        self.tap(control)
        self.assertLabel(status, contains: "状态 开 · 回调 2")
        self.tap(app.buttons["demo.switch.resetAll"])
        self.assertLabel(status, contains: "状态 关 · 回调 0")
    }

    @MainActor
    func testSliderInlineFillStyleCanBeSelectedAndDragged() throws {
        let app = self.open("slider")
        let parameters = app.buttons["parameter.section.缓冲、文字与事件"]
        self.tap(parameters)
        let markerField = app.textFields["parameter.setMarkerRatios · 逗号分隔"]
        XCTAssertTrue(markerField.waitForExistence(timeout: 5))
        XCTAssertEqual(markerField.label, "刻度位置（0–1，用逗号分隔）")
        XCTAssertTrue(app.staticTexts["刻度位置（0–1，用逗号分隔）"].exists)
        self.attachScreen("slider-settings-chinese")
        self.tap(parameters)

        let styles = app.segmentedControls["demo.slider.slideStyle"]
        self.tap(styles.buttons["动感"])
        XCTAssertTrue(styles.buttons["动感"].isSelected)

        let status = app.staticTexts["demo.slider.status"]
        self.assertLabel(status, contains: "值 35")
        let slider = app.descendants(matching: .any)["demo.slider.control"].firstMatch
        XCTAssertTrue(slider.isHittable)
        self.attachScreen("slider-inline-fill-default-proportions")
        func point(at ratio: CGFloat) -> XCUICoordinate {
            slider.coordinate(withNormalizedOffset: CGVector(dx: ratio, dy: 0.5))
        }
        point(at: 0.35).press(forDuration: 0.05, thenDragTo: point(at: 0.88))
        self.assertLabel(status, contains: "最近事件 调整结束")
        let value = try XCTUnwrap((slider.value as? String).flatMap(Int.init))
        XCTAssertGreaterThan(value, 80)
        XCTAssertLessThan(value, 100)
        self.attachScreen("slider-inline-fill-crossing")

        point(at: 0.88).press(forDuration: 0.05, thenDragTo: point(at: 0.99))
        self.assertLabel(status, contains: "值 100")
        self.attachScreen("slider-inline-fill-maximum")
        point(at: 0.97).press(forDuration: 0.05, thenDragTo: point(at: 0.01))
        self.assertLabel(status, contains: "值 0")
        self.attachScreen("slider-inline-fill-minimum")

        self.tap(styles.buttons["内嵌式"])
        XCTAssertTrue(styles.buttons["内嵌式"].isSelected)
        self.assertLabel(status, contains: "值 0")
        point(at: 0.57).tap()
        let embeddedValue = try XCTUnwrap((slider.value as? String).flatMap(Int.init))
        XCTAssertTrue((55...65).contains(embeddedValue))
        self.attachScreen("slider-embedded-round-progress")
        if #available(iOS 26.0, *) {
            let start = status.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            let end = status.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: end)
            XCTAssertTrue(app.tables["demo.catalog"].waitForExistence(timeout: 5))
        }
    }

    @MainActor
    func testSliderInlineFillAppearanceControls() throws {
        let app = self.open("slider")
        let styles = app.segmentedControls["demo.slider.slideStyle"]
        self.tap(styles.buttons["动感"])

        let section = app.buttons["parameter.section.动感样式"]
        XCTAssertTrue(section.waitForExistence(timeout: 5))
        self.tap(section)
        let inset = app.buttons["parameter.Appearance.inlineFillProgressInset"]
        let grip = app.buttons["parameter.Appearance.inlineFillGripColor"]
        XCTAssertTrue(inset.waitForExistence(timeout: 5))
        XCTAssertEqual(inset.value as? String, "0 点")
        self.tap(inset)
        self.tap(app.buttons["2 点"])
        XCTAssertEqual(inset.value as? String, "2 点")
        self.tap(grip)
        self.tap(app.buttons["橙色"])
        XCTAssertEqual(grip.value as? String, "橙色")
        self.attachScreen("slider-inline-fill-appearance")

        self.tap(styles.buttons["内嵌式"])
        XCTAssertFalse(app.buttons["parameter.section.动感样式"].exists)
    }

    @MainActor
    func testSliderGestureModeCanBeSwitchedAndReset() throws {
        let app = self.open("slider")
        let gestures = app.segmentedControls["demo.slider.gestureMode"]
        XCTAssertTrue(gestures.buttons["点按定位"].isSelected)
        self.tap(gestures.buttons["相对拖动"])
        let status = app.staticTexts["demo.slider.status"]
        let control = app.descendants(matching: .any)["demo.slider.control"].firstMatch
        XCTAssertTrue(control.isHittable)
        func point(_ fraction: CGFloat) -> XCUICoordinate {
            control.coordinate(withNormalizedOffset: CGVector(dx: fraction, dy: 0.5))
        }
        point(0.7).tap()
        self.assertLabel(status, contains: "值 35 · 范围 0–100 · 回调 0")
        point(0.7).press(forDuration: 0.05, thenDragTo: point(0.86))
        self.assertLabel(status, contains: "最近事件 调整结束")
        let dragged = try XCTUnwrap((control.value as? String).flatMap(Int.init))
        XCTAssertTrue((50...58).contains(dragged), "实际拖到 \(dragged)")

        let styles = app.segmentedControls["demo.slider.slideStyle"]
        self.tap(styles.buttons["动感"])
        XCTAssertTrue(gestures.buttons["相对拖动"].isSelected)
        point(0.85).tap()
        self.assertLabel(status, contains: "值 \(dragged) ·")

        let events = app.buttons["parameter.section.缓冲、文字与事件"]
        let feedback = app.switches["parameter.isHapticFeedbackEnabled"]
        self.tap(events)
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertEqual(feedback.value as? String, "1")
        self.tap(feedback)
        XCTAssertEqual(feedback.value as? String, "0")

        self.tap(app.buttons["action.demo.slider.reset"])
        XCTAssertTrue(gestures.buttons["点按定位"].isSelected)
        self.assertLabel(status, contains: "值 35 · 范围 0–100 · 回调 0")
        point(0.78).tap()
        let tapped = try XCTUnwrap((control.value as? String).flatMap(Int.init))
        XCTAssertTrue((78...86).contains(tapped), "实际点按到 \(tapped)")
        self.assertLabel(status, contains: "回调 1")
        self.tap(events)
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertEqual(feedback.value as? String, "1")
    }

    @MainActor
    func testZoomOpensAndReportsCallback() {
        let app = self.open("zoom")
        self.tap(app.buttons["demo.zoom.open"])
        let close = app.buttons["关闭测试预览"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let image = app.images["几何测试图"].firstMatch
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.press(forDuration: 0.7)
        let callback = app.alerts["onLongPress"]
        XCTAssertTrue(callback.waitForExistence(timeout: 5))
        let details = callback.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "360 × 540 px")).firstMatch
        XCTAssertTrue(details.exists)
        self.tap(callback.buttons["返回预览"])
        self.tap(close)
        self.assertLabel(app.staticTexts["demo.zoom.status"], contains: "最大 3×")
    }

    @MainActor
    private func open(_ component: String) -> XCUIApplication {
        self.continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        self.tap(app.cells["demo.catalog.\(component)"])
        return app
    }

    @MainActor
    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 7), "找不到 \(element)", file: file, line: line)
        element.tap()
    }

    @MainActor
    private func assertLabel(_ element: XCUIElement, contains text: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        let label = NSPredicate { _, _ in element.exists && element.label.contains(text) }
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: label, object: nil)], timeout: 7)
        XCTAssertEqual(result, .completed, "期望 \(text)，当前 \(element.exists ? element.label : "未找到")", file: file, line: line)
    }
}
