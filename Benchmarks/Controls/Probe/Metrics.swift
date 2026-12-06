import UIKit
import os.signpost

let probeLog = OSLog(subsystem: "org.bonekit.controlbench", category: .pointsOfInterest)

struct Sample: Codable {
    let implementation: String
    let scenario: String
    let round: Int
    let simulator: Bool
    let os: String
    let thermalStart: Int
    var thermalEnd = -1
    var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    var reduceMotion = UIAccessibility.isReduceMotionEnabled
    var inactiveFrames = 0
    var verifiedOperations = 0
    var timesNS: [String: [UInt64]] = [:]
    var frameIntervalsUS: [Int] = []
    var frameBudgetsUS: [Int] = []
    var initialFootprint: UInt64 = 0
    var sampledPeakFootprint: UInt64 = 0
    var processPeakFootprint: UInt64 = 0
    var width = 0
    var height = 0
}

@MainActor
final class Clock: NSObject {
    private var link: CADisplayLink!
    private var waiter: CheckedContinuation<Void, Never>?
    private var previous: (time: CFTimeInterval, budget: CFTimeInterval)?
    private var active = false
    var sample: Sample
    let signpost = OSSignpostID(log: probeLog)

    init(_ sample: Sample) {
        self.sample = sample
        super.init()
        link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFramesPerSecond = 60
        link.add(to: .main, forMode: .common)
    }

    func frame() async { await withCheckedContinuation { waiter = $0 } }
    func settle(_ seconds: Double) async {
        let until = CACurrentMediaTime() + seconds
        repeat { await frame() } while CACurrentMediaTime() < until
    }

    func begin() {
        sample.initialFootprint = probeFootprint()
        sample.sampledPeakFootprint = sample.initialFootprint
        previous = (link.timestamp, link.targetTimestamp - link.timestamp)
        active = true
        os_signpost(.begin, log: probeLog, name: "MeasuredWorkload", signpostID: signpost)
    }
    func end() {
        os_signpost(.end, log: probeLog, name: "MeasuredWorkload", signpostID: signpost)
        active = false
        link.invalidate()
        sample.sampledPeakFootprint = max(sample.sampledPeakFootprint, probeFootprint())
        sample.processPeakFootprint = probePeakFootprint()
        sample.thermalEnd = ProcessInfo.processInfo.thermalState.rawValue
    }

    func measure<T>(_ phase: String, _ body: () -> T) -> T {
        precondition(Thread.isMainThread)
        guard active else { return body() }
        let start = DispatchTime.now().uptimeNanoseconds
        let result = body()
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        sample.timesNS[phase, default: []].append(elapsed)
        return result
    }

    @objc private func tick(_ sender: CADisplayLink) {
        if active {
            if UIApplication.shared.connectedScenes.first?.activationState != .foregroundActive { sample.inactiveFrames += 1 }
            if let previous, previous.budget > 0 {
                sample.frameIntervalsUS.append(Int(((sender.timestamp - previous.time) * 1e6).rounded()))
                sample.frameBudgetsUS.append(Int((previous.budget * 1e6).rounded()))
            }
            previous = (sender.timestamp, sender.targetTimestamp - sender.timestamp)
            sample.sampledPeakFootprint = max(sample.sampledPeakFootprint, probeFootprint())
        }
        let continuation = waiter
        waiter = nil
        continuation?.resume()
    }
}

// Materialize every row of a deterministic RGBA8 bitmap before any timed UIKit operation.
func bitmap(width: Int, height: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    for y in 0..<height {
        let row = ctx.data!.assumingMemoryBound(to: UInt32.self).advanced(by: y * width)
        for x in 0..<width {
            let r = UInt32((x * 7 + y * 11) & 255)
            let g = UInt32((x * 13 + y * 3) & 255)
            let b = UInt32(((x ^ y) + y * 17) & 255)
            row[x] = r | (g << 8) | (b << 16) | 0xff000000
        }
    }
    return ctx.makeImage()!
}
