import UIKit

@main
final class ProbeApp: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Probe", sessionRole: session.role)
        config.delegateClass = ProbeScene.self
        return config
    }
}

final class ProbeScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let window = UIWindow(windowScene: scene as! UIWindowScene)
        self.window = window
        window.rootViewController = ProbeHost()
        window.overrideUserInterfaceStyle = .light
        window.makeKeyAndVisible()
    }
}

@MainActor
final class ProbeHost: UIViewController {
    private var started = false
    private var images: (UIImage, UIImage)?
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        view.backgroundColor = .systemBackground
        UIApplication.shared.isIdleTimerDisabled = true
        Task { await run() }
    }

    private func run() async {
        let args = ProcessInfo.processInfo.arguments
        guard let k = args.firstIndex(where: { $0 == "series" || $0 == "bench" }), args.count > k + 4,
              let implementation = Implementation(rawValue: args[k + 1]),
              let scenario = Scenario(rawValue: args[k + 2]), let round = Int(args[k + 3]),
              let token = UUID(uuidString: args[k + 4]) else { return }
        let doc = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let rounds = args[k] == "series" ? Array(0...5) : [round]
        if scenario == .zoom {
            let pair = await Task.detached { (bitmap(width: 400, height: 300), bitmap(width: 4000, height: 3000)) }.value
            images = (UIImage(cgImage: pair.0), UIImage(cgImage: pair.1))
        }
        for index in rounds {
            let sample = await collect(implementation, scenario, index)
            let data = try! JSONEncoder().encode(sample)
            let file = doc.appendingPathComponent("\(token.uuidString)-\(index).json")
            try! data.write(to: file, options: .atomic)
            view.subviews.forEach { $0.removeFromSuperview() }
        }
        print("PROBE_FINISHED " + token.uuidString)
        fflush(stdout)
        exit(0)
    }

    private func collect(_ implementation: Implementation, _ scenario: Scenario, _ round: Int) async -> Sample {
        #if targetEnvironment(simulator)
        let simulator = true
        #else
        let simulator = false
        #endif
        let deadline = CACurrentMediaTime() + 8
        while view.window?.windowScene?.activationState != .foregroundActive && CACurrentMediaTime() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        guard view.window?.windowScene?.activationState == .foregroundActive else { unavailable() }
        let sample = Sample(implementation: implementation.rawValue, scenario: scenario.rawValue, round: round,
            simulator: simulator, os: UIDevice.current.systemVersion, thermalStart: ProcessInfo.processInfo.thermalState.rawValue)
        let clock = Clock(sample)
        await clock.settle(0.25)
        if scenario == .zoom {
            let (thumb, hd) = images!
            let clip = UIView(frame: CGRect(x: 16, y: 120, width: 96, height: 54))
            clip.clipsToBounds = true
            let source = UIImageView(image: thumb)
            source.frame = CGRect(x: 0, y: -9, width: 96, height: 72)
            view.addSubview(clip)
            clip.addSubview(source)
            clock.sample.width = hd.cgImage!.width
            clock.sample.height = hd.cgImage!.height
            await zoom(implementation, thumb, hd, source, clip, clock) // process-local warmup
            await clock.settle(0.15)
            clock.begin()
            for _ in 0..<20 {
                await zoom(implementation, thumb, hd, source, clip, clock)
                clock.sample.verifiedOperations += 1
            }
        } else {
            let control = makeControl(scenario, implementation, frame: CGRect(x: 12, y: 120, width: min(340, view.bounds.width - 24), height: 44))
            view.addSubview(control.view)
            view.layoutIfNeeded()
            for i in 0..<50 { control.update(value(i, scenario)); control.view.layoutIfNeeded() }
            await clock.settle(0.2)
            clock.begin()
            for i in 0..<1000 {
                if i.isMultiple(of: 7) { await clock.frame() }
                let input = value(i, scenario)
                clock.measure("update") { control.update(input); control.view.layoutIfNeeded() }
                if i % 7 == 6 || i == 999 { precondition(control.verify(input), "Update did not reach the control") }
                clock.sample.verifiedOperations += 1
            }
            await clock.settle(scenario == .toggle ? 0.25 : 0.04)
        }
        guard view.window?.windowScene?.activationState == .foregroundActive && clock.sample.inactiveFrames == 0 else { unavailable() }
        clock.end()
        return clock.sample
    }

    private func unavailable() -> Never {
        print("PROBE_UNAVAILABLE foreground-active scene required")
        fflush(stdout)
        exit(3)
    }

    private func value(_ i: Int, _ scenario: Scenario) -> Int {
        if scenario == .tabs { return ((i + 1) * 17 + 3) % 50 }
        if scenario == .toggle { return (i + 1) % 2 }
        return 1 + (i * 7 + 1) % 20
    }

    private func zoom(_ impl: Implementation, _ thumb: UIImage, _ hd: UIImage, _ source: UIImageView,
                      _ clip: UIView, _ clock: Clock) async {
        let full = source.convert(source.bounds, to: view)
        let visible = full.intersection(clip.convert(clip.bounds, to: view))
        let preview = clock.measure("present") {
            let p = presentPreview(impl, image: thumb, host: self, source: source, full: full, visible: visible)
            p.view.layoutIfNeeded()
            return p
        }
        precondition(preview.view.window != nil && source.isHidden)
        let scroll = descendant(preview.view, UIScrollView.self)!
        let canvas = scroll.delegate!.viewForZooming!(in: scroll) as! UIImageView
        let entryDeadline = CACurrentMediaTime() + 5
        repeat { await clock.frame() } while (scroll.isHidden || canvas.isHidden || scroll.alpha < 0.99) && CACurrentMediaTime() < entryDeadline
        precondition(!scroll.isHidden && !canvas.isHidden && scroll.maximumZoomScale >= 2, "Preview entry did not complete")
        clock.measure("replace") { preview.replace(hd); preview.view.layoutIfNeeded() }
        precondition(canvas.image?.cgImage === hd.cgImage)
        await clock.frame()
        clock.measure("zoomIn") { scroll.setZoomScale(2, animated: false); scroll.layoutIfNeeded() }
        precondition(abs(scroll.zoomScale - 2) < 0.001)
        await clock.frame()
        clock.measure("zoomOut") { scroll.setZoomScale(1, animated: false); scroll.layoutIfNeeded() }
        precondition(abs(scroll.zoomScale - 1) < 0.001)
        await clock.frame()
        clock.measure("dismiss") { preview.dismiss(); preview.view.layoutIfNeeded() }
        let deadline = CACurrentMediaTime() + 5
        while preview.view.superview != nil && CACurrentMediaTime() < deadline { await clock.frame() }
        precondition(preview.view.superview == nil && !source.isHidden, "Preview dismissal did not complete")
        await clock.frame()
    }

    private func descendant<T: UIView>(_ view: UIView, _ type: T.Type) -> T? {
        if let result = view as? T { return result }
        for child in view.subviews { if let result = descendant(child, type) { return result } }
        return nil
    }
}
