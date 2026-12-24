import HostCore
import ScreenCaptureKit

/// Watches the host's own window and reports the first composed frame that shows a greeting.
final class Pixels: NSObject, SCStreamOutput, SCStreamDelegate {
    private let trace: Trace
    private let queue = DispatchQueue(label: "pulse.pixels", qos: .userInteractive)
    private var stream: SCStream?
    private var row = 0
    private var shown: [[Int]] = []
    private var expected: (text: String, colors: [[Int]])?

    init(trace: @escaping Trace) { self.trace = trace }

    @MainActor func start(_ window: NSWindow) async throws {
        let content = try await SCShareableContent.currentProcess
        guard let own = content.windows.first(where: { Int($0.windowID) == window.windowNumber }) else {
            throw CocoaError(.featureUnsupported)
        }
        let configuration = SCStreamConfiguration()
        configuration.width = Int(window.frame.width)
        configuration.height = Int(window.frame.height)
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 120)
        row = Int(window.frame.height - window.contentLayoutRect.height) + 10
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: own), configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    /// Call this when the page receives a greeting, before it can paint it.
    func expect(_ text: String) {
        queue.async { [self] in
            let colors = patches(text)
            expected = !matches(shown, colors) ? (text, colors) : nil
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let image = sample.imageBuffer,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let time = info[.displayTime] as? UInt64
        else { return }
        CVPixelBufferLockBaseAddress(image, .readOnly)
        let bytes = CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to: UInt8.self)
        let line = row * CVPixelBufferGetBytesPerRow(image)
        shown = [10, 30].map { x in [2, 1, 0].map { Int(bytes[line + x * 4 + $0]) } }
        CVPixelBufferUnlockBaseAddress(image, .readOnly)
        if let expected, matches(shown, expected.colors) {
            self.expected = nil
            trace("visible", ["value": expected.text, "shown": nanoseconds(time)])
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        trace("capture_stopped", ["code": (error as NSError).code])
    }

    /// Color conversion moves a level by a few units. Levels are 32 apart.
    private func matches(_ a: [[Int]], _ b: [[Int]]) -> Bool {
        !a.isEmpty && zip(a.joined(), b.joined()).allSatisfy { abs($0 - $1) < 12 }
    }
}

/// Nanoseconds on the clock that every event uses.
private func nanoseconds(_ ticks: UInt64) -> UInt64 {
    var base = mach_timebase_info_data_t()
    mach_timebase_info(&base)
    return ticks * UInt64(base.numer) / UInt64(base.denom)
}
