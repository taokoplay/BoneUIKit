import BoneUIKit

final class SliderDemoInfoController: ComponentDemoInfoController, BoneSliderDelegate {
    private typealias Appearance = BoneSlider.Appearance
    private enum PreviewStyle: Int { case classic, embedded, motion }

    private struct Settings {
        var appearance = Appearance()
        var minimum: CGFloat = 0
        var maximum: CGFloat = 100
        var step: CGFloat = 1
        var defaultValue: CGFloat = 35
        var value: CGFloat = 35
        var programValue: CGFloat = 60
        var fixedText = ""
        var format = 0
        var showValue = true
        var enabled = true
        var haptics = false
        var delegateEnabled = true
        var animated = true
        var events = 0
        var lastEvent = "—"
    }

    private struct SlideSettings {
        var style: PreviewStyle = .embedded
        var buffer: CGFloat = 0.7
        var marks = "0.25, 0.5, 0.75"
        var gestureEnabled = true
        var gestureMode: BoneSlider.SlideGestureMode = .tapToSeek
    }

    private var control = BoneSlider(mode: .slide, defaultValue: 35)
    private var currentMode: BoneSlider.Mode = .slide
    private var stepperSettings = Settings()
    private var sliderSettings = Settings(haptics: true)
    private var slideSettings = SlideSettings()
    private var settings: Settings {
        get { self.currentMode == .stepper ? self.stepperSettings : self.sliderSettings }
        set {
            if self.currentMode == .stepper {
                self.stepperSettings = newValue
            } else {
                self.sliderSettings = newValue
            }
        }
    }
    private var showsClassic: Bool { self.currentMode == .slide && self.slideSettings.style == .classic }
    private let host = UIStackView()
    private lazy var status = self.label("", id: "demo.slider.status")
    private static let inlineFillTint = UIColor { traits in
        let tint: UIColor = traits.userInterfaceStyle == .dark ? .systemCyan : .systemIndigo
        return tint.resolvedColor(with: traits)
    }
    private lazy var modePicker = self.selector(["步进器", "滑动器"], id: "demo.slider.mode", selected: 1) { [weak self] index in
        self?.selectMode(index == 0 ? .stepper : .slide)
    }
    private lazy var stylePicker = self.selector(["经典", "内嵌式", "动感"], id: "demo.slider.slideStyle",
                                                 selected: PreviewStyle.embedded.rawValue) { [weak self] index in
        guard let self, let style = PreviewStyle(rawValue: index) else { return }
        let wasMotion = self.slideSettings.style == .motion
        self.slideSettings.style = style
        self.applyAppearance()
        self.updatePreview()
        if wasMotion != (style == .motion) { self.rebuildParameters() }
    }
    private lazy var styleOptions: UIStackView = {
        self.stylePicker.accessibilityLabel = "滑动样式"
        let stack = UIStackView(arrangedSubviews: [self.label("滑动样式", style: .footnote), self.stylePicker])
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }()
    private lazy var gestureOptions: UIStackView = {
        self.gesturePicker.accessibilityLabel = "滑动手势"
        let stack = UIStackView(arrangedSubviews: [self.label("滑动手势", style: .footnote), self.gesturePicker])
        stack.axis = .vertical
        stack.spacing = 6
        return stack
    }()
    private lazy var gesturePicker = self.selector(["点按定位", "相对拖动"], id: "demo.slider.gestureMode", selected: 0) { [weak self] index in
        guard let self else { return }
        let mode: BoneSlider.SlideGestureMode = index == 0 ? .tapToSeek : .relativeDrag
        self.slideSettings.gestureMode = mode
        self.control.slideGestureMode = mode
    }
    private lazy var previewOptions: UIStackView = {
        self.modePicker.accessibilityLabel = "交互模式"
        let stack = UIStackView(arrangedSubviews: [self.modePicker])
        stack.axis = .vertical
        stack.spacing = 12
        return stack
    }()
    private lazy var classicSlider: UISlider = {
        let slider = UISlider()
        slider.accessibilityIdentifier = "demo.slider.classic"
        slider.accessibilityLabel = "经典滑块预览"
        slider.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        slider.addAction(UIAction { [weak self, weak slider] _ in
            guard let self, let slider, self.showsClassic else { return }
            self.classicValueChanged(slider)
        }, for: .valueChanged)
        let events: [(UIControl.Event, String)] = [
            (.touchDown, "开始拖动"), ([.touchUpInside, .touchUpOutside], "调整结束"), (.touchCancel, "拖动取消")
        ]
        for (event, label) in events {
            slider.addAction(UIAction { [weak self] _ in
                guard let self, self.showsClassic, self.settings.delegateEnabled else { return }
                self.record(label)
            }, for: event)
        }
        return slider
    }()

    init() { super.init(title: "Slider") }
    required init?(coder: NSCoder) { nil }

    override func configureScreen(_ screen: inout ScreenConfiguration) {
        super.configureScreen(&screen)
        screen.navigation.trailingModules = [.button(NavigationAction(id: "demo.slider.reset", title: "重置", visibility: .always) { [weak self] in
            self?.resetCurrentMode()
        })]
    }

    override func makePreview() -> UIView? {
        self.host.axis = .vertical
        self.installControl()
        return self.section("交互模式", [self.previewOptions, self.host, self.status])
    }

    override func installSamples(in stack: UIStackView) {
        stack.addArrangedSubview(DemoParameters.section("数值设置", self.valueControls()))
        let eventSection = self.currentMode == .slide ? "缓冲、文字与事件" : "文字与事件"
        stack.addArrangedSubview(DemoParameters.section(eventSection, self.eventControls()))
        stack.addArrangedSubview(DemoParameters.section("外观颜色", self.colorControls()))
        if self.currentMode == .stepper {
            stack.addArrangedSubview(DemoParameters.section("圆角与材质", self.stepperSurfaceControls()))
        }
        stack.addArrangedSubview(DemoParameters.section("尺寸与字体", self.sizeControls()))
        if self.currentMode == .slide, self.slideSettings.style == .motion {
            stack.addArrangedSubview(DemoParameters.section("动感样式", self.inlineFillControls()))
        }
    }

    private func valueControls() -> [UIView] {
        [
            DemoParameters.number("minimumValue", self.settings.minimum, range: -100...100, title: "最小值") { [weak self] value in
                guard let self else { return }
                self.settings.minimum = value
                self.applyRange()
            },
            DemoParameters.number("maximumValue", self.settings.maximum, range: 0...200, title: "最大值") { [weak self] value in
                guard let self else { return }
                self.settings.maximum = value
                self.applyRange()
            },
            DemoParameters.number("stepValue", self.settings.step, range: 0.25...20, step: 0.25, title: "调整步长") { [weak self] value in
                self?.settings.step = value
                self?.control.stepValue = value
            },
            DemoParameters.number("defaultValue", self.settings.defaultValue, range: -100...200, title: "默认值") { [weak self] value in
                self?.settings.defaultValue = value
                self?.control.defaultValue = value
                self?.updateStatus()
            },
            DemoParameters.number("setValue(_:)", self.settings.programValue, range: -100...200, step: 0.5, title: "目标数值") { [weak self] in
                self?.settings.programValue = $0
            },
            DemoParameters.toggle("animated", self.settings.animated, title: "设值时播放动画") { [weak self] in
                self?.settings.animated = $0
            },
            DemoParameters.action("应用目标数值", id: "demo.slider.set") { [weak self] in
                guard let self else { return }
                self.control.setValue(self.settings.programValue, animated: self.settings.animated)
                self.updateStatus(animated: self.settings.animated)
            },
            DemoParameters.action("静默恢复默认值", id: "demo.slider.reset") { [weak self] in
                guard let self else { return }
                self.control.reset(animated: self.settings.animated)
                self.updateStatus(animated: self.settings.animated)
            },
            DemoParameters.action("恢复默认值并通知", id: "demo.slider.userReset") { [weak self] in
                self?.control.resetButtonTapped()
            }
        ]
    }

    private func eventControls() -> [UIView] {
        let common = [
            DemoParameters.toggle("showsValue", self.settings.showValue, title: "显示数值") { [weak self] value in
                self?.settings.showValue = value
                self?.control.showsValue = value
            },
            DemoParameters.text("setText · 留空显示数值", self.settings.fixedText, title: "固定显示文字（选填）") { [weak self] text in
                self?.settings.fixedText = text
                self?.applyText()
            },
            DemoParameters.choice("valueFormatter", [("系统默认", 0), ("显示百分号", 1), ("像素", 2)],
                                  selected: self.settings.format, title: "数值格式") { [weak self] value in
                self?.settings.format = value
                self?.applyText()
            },
            DemoParameters.toggle("isEnabled", self.settings.enabled, title: "启用控件") { [weak self] value in
                self?.settings.enabled = value
                self?.control.isEnabled = value
                self?.updateStatus()
            },
            DemoParameters.toggle("isHapticFeedbackEnabled", self.settings.haptics, title: "触感反馈") { [weak self] value in
                self?.settings.haptics = value
                self?.control.isHapticFeedbackEnabled = value
            },
            DemoParameters.toggle("delegate", self.settings.delegateEnabled, title: "记录交互事件") { [weak self] value in
                guard let self else { return }
                self.settings.delegateEnabled = value
                self.control.delegate = value ? self : nil
            }
        ]
        return self.currentMode == .slide ? self.slidingControls() + common : common
    }

    private func slidingControls() -> [UIView] {
        [
            DemoParameters.number("bufferProgress", self.slideSettings.buffer, range: 0...1, step: 0.01, title: "缓冲进度（0–1）") { [weak self] value in
                self?.slideSettings.buffer = value
                self?.control.bufferProgress = value
            },
            DemoParameters.text("setMarkerRatios · 逗号分隔", self.slideSettings.marks, title: "刻度位置（0–1，用逗号分隔）") { [weak self] text in
                self?.slideSettings.marks = text
                self?.applyMarkers()
            },
            DemoParameters.toggle("isSlideGestureEnabled", self.slideSettings.gestureEnabled, title: "启用滑动手势") { [weak self] value in
                self?.slideSettings.gestureEnabled = value
                self?.control.isSlideGestureEnabled = value
                self?.updateStatus()
            }
        ]
    }

    private func colorControls() -> [UIView] {
        let isStepper = self.currentMode == .stepper
        var fields: [(key: String, title: String, path: WritableKeyPath<Appearance, UIColor>)] = [
            ("Appearance.trackColor", "轨道颜色", \.trackColor),
            ("Appearance.thumbColor", isStepper ? "按钮底色" : "滑块底色", \.thumbColor),
            ("Appearance.textColor", "文字颜色", \.textColor)
        ]
        if !isStepper {
            fields.insert(("Appearance.bufferColor", "缓冲层颜色", \.bufferColor), at: 1)
            fields.insert(("Appearance.markerColor", "刻度颜色", \.markerColor), at: 2)
        }
        let defaults = Appearance()
        let appearance = self.settings.appearance
        let rows = fields.map { key, title, path in
            DemoParameters.color(key, defaults[keyPath: path], title: title, currentColor: appearance[keyPath: path]) { [weak self] in
                self?.settings.appearance[keyPath: path] = $0
                self?.applyAppearance()
            }
        }
        let progress: [(String, UIColor?)] = [("跟随强调色", nil), ("蓝色", .systemBlue), ("青色", .systemTeal), ("粉色", .systemPink)]
        let selected = progress.firstIndex { $0.1 == appearance.progressColor } ?? 0
        return rows + [DemoParameters.choice("Appearance.progressColor", progress, selected: selected,
                                             title: isStepper ? "加减符号颜色" : "进度颜色") { [weak self] in
            self?.settings.appearance.progressColor = $0
            self?.applyAppearance()
        }]
    }

    private func stepperSurfaceControls() -> [UIView] {
        let appearance = self.settings.appearance
        let corners: [(String, CGFloat?)] = [("自动", nil), ("直角", 0), ("6 点", 6), ("10 点", 10), ("14 点", 14), ("18 点", 18)]
        let borders: [(String, CGFloat)] = [("0 点", 0), ("0.5 点", 0.5), ("1 点", 1), ("2 点", 2)]
        var materials: [(String, BoneSlider.StepperMaterial)] = [("实色", .solid)]
        if #available(iOS 26.0, *) { materials.append(("液态玻璃", .liquidGlass)) }
        return [
            DemoParameters.choice("Appearance.stepperCornerRadius", corners,
                                  selected: corners.firstIndex { $0.1 == appearance.stepperCornerRadius } ?? 0,
                                  title: "圆角") { [weak self] in
                self?.settings.appearance.stepperCornerRadius = $0
                self?.applyAppearance()
            },
            DemoParameters.choice("Appearance.stepperBorderWidth", borders,
                                  selected: borders.firstIndex { $0.1 == appearance.stepperBorderWidth } ?? 0,
                                  title: "边框宽度") { [weak self] in
                self?.settings.appearance.stepperBorderWidth = $0
                self?.applyAppearance()
            },
            DemoParameters.choice("Appearance.stepperMaterial", materials,
                                  selected: materials.firstIndex { $0.1 == appearance.stepperMaterial } ?? 0,
                                  title: "底板材质") { [weak self] in
                self?.settings.appearance.stepperMaterial = $0
                self?.applyAppearance()
            },
            DemoParameters.choice("Appearance.stepperButtonMaterial", materials,
                                  selected: materials.firstIndex { $0.1 == appearance.stepperButtonMaterial } ?? 0,
                                  title: "按钮材质") { [weak self] in
                self?.settings.appearance.stepperButtonMaterial = $0
                self?.applyAppearance()
            }
        ]
    }

    private func inlineFillControls() -> [UIView] {
        let appearance = self.settings.appearance
        let insets: [(String, CGFloat)] = [("0 点", 0), ("1 点", 1), ("2 点", 2), ("4 点", 4), ("6 点", 6)]
        let grips: [(String, UIColor?)] = [
            ("跟随反色", nil), ("橙色", .systemOrange), ("蓝色", .systemBlue), ("粉色", .systemPink)
        ]
        return [
            DemoParameters.choice("Appearance.inlineFillProgressInset", insets,
                                  selected: insets.firstIndex { $0.1 == appearance.inlineFillProgressInset } ?? 0,
                                  title: "填充内缩") { [weak self] in
                self?.settings.appearance.inlineFillProgressInset = $0
                self?.applyAppearance()
            },
            DemoParameters.choice("Appearance.inlineFillGripColor", grips,
                                  selected: grips.firstIndex { $0.1 == appearance.inlineFillGripColor } ?? 0,
                                  title: "握把颜色") { [weak self] in
                self?.settings.appearance.inlineFillGripColor = $0
                self?.applyAppearance()
            }
        ]
    }

    private func sizeControls() -> [UIView] {
        let sizes: [(String, CGFloat?)] = [("自动", nil), ("12 点", 12), ("24 点", 24), ("36 点", 36), ("48 点", 48)]
        let fonts: [(String, UIFont?)] = [("系统默认", nil), ("12 点", .systemFont(ofSize: 12)), ("22 点粗体", .boldSystemFont(ofSize: 22))]
        let isStepper = self.currentMode == .stepper
        let appearance = self.settings.appearance
        let heightChoice = sizes.firstIndex { $0.1 == appearance.trackHeight } ?? 0
        let widthChoice = sizes.firstIndex { $0.1 == appearance.thumbWidth } ?? 0
        let fontChoice = fonts.firstIndex { $0.1 == appearance.valueFont } ?? 0
        var rows = [DemoParameters.choice("Appearance.trackHeight", sizes, selected: heightChoice,
                                         title: isStepper ? "可见高度" : "轨道高度") { [weak self] in
            self?.settings.appearance.trackHeight = $0
            self?.applyAppearance()
        }]
        if !isStepper {
            rows.append(DemoParameters.choice("Appearance.thumbWidth", sizes, selected: widthChoice, title: "滑块宽度") { [weak self] in
                self?.settings.appearance.thumbWidth = $0
                self?.applyAppearance()
            })
        }
        rows.append(DemoParameters.number("Appearance.padding", appearance.padding, range: 0...18,
                                          title: isStepper ? "按钮留白" : "边缘留白") { [weak self] in
            self?.settings.appearance.padding = $0
            self?.applyAppearance()
        })
        rows.append(DemoParameters.choice("Appearance.valueFont", fonts, selected: fontChoice, title: "显示字体") { [weak self] in
            self?.settings.appearance.valueFont = $0
            self?.applyAppearance()
        })
        return rows
    }

    private func selectMode(_ mode: BoneSlider.Mode) {
        guard mode != self.currentMode else { return }
        self.view.endEditing(true)
        self.settings.value = self.control.value
        self.currentMode = mode
        self.installControl()
        self.rebuildParameters()
    }

    private func installControl() {
        let mode = self.currentMode
        let settings = self.settings
        self.control.delegate = nil
        let next = BoneSlider(mode: mode)
        self.control = next
        if mode == .slide {
            next.slideTitle = "模糊"
            next.isSlideGestureEnabled = self.slideSettings.gestureEnabled
            next.slideGestureMode = self.slideSettings.gestureMode
            next.bufferProgress = self.slideSettings.buffer
        }
        next.accessibilityIdentifier = "demo.slider.control"
        next.accessibilityLabel = "滑块预览"
        let minimumHeight = mode == .stepper ? next.intrinsicContentSize.height : 52
        next.heightAnchor.constraint(greaterThanOrEqualToConstant: minimumHeight).isActive = true
        next.delegate = settings.delegateEnabled ? self : nil
        next.isEnabled = settings.enabled
        next.isHapticFeedbackEnabled = settings.haptics
        next.stepValue = settings.step
        self.applyAppearance()
        next.setRange(minimum: settings.minimum, maximum: settings.maximum)
        next.defaultValue = settings.defaultValue
        next.setValue(settings.value)
        self.applyText()
        if mode == .slide { self.applyMarkers() }
        next.addAction(UIAction { [weak self] action in
            guard let self, (action.sender as? BoneSlider) === self.control else { return }
            self.settings.events += 1
            self.updateStatus(animated: self.showsClassic)
        }, for: .valueChanged)
        self.updatePreview()
    }

    private func updatePreview() {
        if self.currentMode == .slide {
            if self.styleOptions.superview == nil { self.previewOptions.addArrangedSubview(self.styleOptions) }
        } else {
            self.styleOptions.removeFromSuperview()
        }
        if self.currentMode == .slide, !self.showsClassic {
            if self.gestureOptions.superview == nil { self.previewOptions.addArrangedSubview(self.gestureOptions) }
        } else {
            self.gestureOptions.removeFromSuperview()
        }
        let preview: UIView = self.showsClassic ? self.classicSlider : self.control
        if self.host.arrangedSubviews.first !== preview {
            self.host.arrangedSubviews.first?.removeFromSuperview()
            self.host.addArrangedSubview(preview)
        }
        self.updateStatus()
    }

    private func applyRange() {
        self.control.setRange(minimum: self.settings.minimum, maximum: self.settings.maximum)
        self.updateStatus()
    }

    private func applyAppearance() {
        let usesMotion = self.currentMode == .slide && self.slideSettings.style == .motion
        var style = self.settings.appearance
        style.slideStyle = usesMotion ? .inlineFill : .standard
        self.control.tintColor = usesMotion ? Self.inlineFillTint : nil
        self.control.appearance = style
    }

    private func applyText() {
        let settings = self.settings
        switch settings.format {
        case 1: self.control.valueFormatter = { String(format: "%.1f%%", Double($0)) }
        case 2: self.control.valueFormatter = { String(format: "%.1f 像素", Double($0)) }
        default: self.control.valueFormatter = nil
        }
        self.control.setText(settings.fixedText.isEmpty ? nil : settings.fixedText)
        self.control.showsValue = settings.showValue || !settings.fixedText.isEmpty
        if self.showsClassic { self.classicSlider.accessibilityValue = self.control.accessibilityValue }
    }

    private func applyMarkers() {
        let ratios = self.slideSettings.marks.split(whereSeparator: { $0 == "," || $0 == "，" })
            .compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        self.control.setMarkerRatios(ratios.map { CGFloat($0) })
    }

    private func classicValueChanged(_ slider: UISlider) {
        let raw = CGFloat(slider.value)
        let minimum = self.control.minimumValue
        let maximum = self.control.maximumValue
        let step = self.settings.step
        let index = (raw - minimum) / step
        let lower = minimum + index.rounded(.down) * step
        let upper = min(maximum, minimum + index.rounded(.up) * step)
        let previous = self.control.value
        self.control.setValue(raw - lower < upper - raw ? lower : upper)
        if self.control.value != previous {
            self.settings.events += 1
            if self.settings.delegateEnabled { self.settings.lastEvent = "数值变化" }
        }
        self.updateStatus()
    }

    private func updateStatus(animated: Bool = false) {
        if self.showsClassic {
            let slider = self.classicSlider
            let minimum = Float(self.control.minimumValue)
            let maximum = Float(self.control.maximumValue)
            if minimum > slider.maximumValue { slider.maximumValue = maximum }
            if slider.minimumValue != minimum { slider.minimumValue = minimum }
            if slider.maximumValue != maximum { slider.maximumValue = maximum }
            slider.isEnabled = self.control.isEnabled && self.control.isSlideGestureEnabled && maximum > minimum
            let value = Float(self.control.value)
            if slider.value != value {
                slider.setValue(value, animated: animated && !UIAccessibility.isReduceMotionEnabled)
            }
            slider.accessibilityValue = self.control.accessibilityValue
        }
        let settings = self.settings
        self.status.text = "值 \(self.control.currentValue.formatted()) · 范围 \(self.control.minimumValue.formatted())–\(self.control.maximumValue.formatted()) · 回调 \(settings.events)\n最近事件 \(settings.lastEvent)"
    }

    private func record(_ event: String) {
        self.settings.lastEvent = event
        self.updateStatus()
    }
    func sliderDidBeginSliding(_ slider: BoneSlider, value: CGFloat) { self.record("开始拖动") }
    func sliderDidSlide(_ slider: BoneSlider, value: CGFloat) { self.record("数值变化") }
    func sliderDidEndSliding(_ slider: BoneSlider, value: CGFloat) { self.record("调整结束") }
    func sliderDidCancelSliding(_ slider: BoneSlider, value: CGFloat) { self.record("拖动取消") }
    func sliderDidReset(_ slider: BoneSlider, value: CGFloat) { self.record("恢复默认值") }

    private func resetCurrentMode() {
        self.view.endEditing(true)
        self.settings = Settings(haptics: self.currentMode == .slide)
        if self.currentMode == .slide {
            self.slideSettings = SlideSettings()
            self.stylePicker.selectedSegmentIndex = self.slideSettings.style.rawValue
            self.gesturePicker.selectedSegmentIndex = 0
        }
        self.installControl()
        self.rebuildParameters()
    }
}
