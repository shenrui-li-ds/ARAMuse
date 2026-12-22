import AppKit
import ScreenCaptureKit
import CoreImage
import MayhemCore

/// Each session owns its output. Late callbacks cannot publish into a replacement.
private final class VideoSink: NSObject, SCStreamOutput, SCStreamDelegate {
    private let lock = NSLock()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var latest: CGImage?
    private var failure: Error?
    let display: CGRect?

    init(display: CGRect?) { self.display = display }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock { failure = error; latest = nil }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]])?.first,
              let status = info[.status] as? Int, status == SCFrameStatus.complete.rawValue,
              let pixels = sample.imageBuffer else { return }
        if let display, LeagueSurface.current?.frame != display { return }
        let input = CIImage(cvPixelBuffer: pixels)
        guard let image = context.createCGImage(input, from: input.extent) else { return }
        lock.withLock { latest = image }
    }

    func take() throws -> CGImage? {
        try lock.withLock {
            if let failure { throw failure }
            defer { latest = nil }
            return latest
        }
    }
}

/// The system picker authorizes a stream. Retain that stream between OCR reads.
actor SharedFeed {
    static let current = SharedFeed()
    private var stream: SCStream?
    private var filter: SCContentFilter?
    private var sink: VideoSink?
    private var crop: CGRect?
    private let queue = DispatchQueue(label: "local.frostline.video", qos: .userInitiated)

    func stop() async {
        let old = stream
        stream = nil
        filter = nil
        sink = nil
        crop = nil
        try? await old?.stopCapture()
    }

    func next(_ source: SCContentFilter, _ config: SCStreamConfiguration, display: CGRect?) async throws -> CGImage {
        if filter !== source || crop != config.sourceRect {
            if stream != nil { await stop() }
            config.minimumFrameInterval = CMTime(value: 1, timescale: 4)
            config.queueDepth = 3
            config.capturesAudio = false
            config.pixelFormat = kCVPixelFormatType_32BGRA
            let output = VideoSink(display: display)
            let session = SCStream(filter: source, configuration: config, delegate: output)
            try session.addStreamOutput(output, type: .screen, sampleHandlerQueue: queue)
            stream = session
            sink = output
            filter = source
            crop = config.sourceRect
            do { try await session.startCapture() }
            catch {
                if stream === session { await stop() }
                throw error
            }
        }
        guard let output = sink else { throw CancellationError() }
        for _ in 0..<60 {
            guard sink === output else { throw CancellationError() }
            if let display, LeagueSurface.current?.frame != display {
                await stop()
                throw Capture.Problem.wrongDisplay
            }
            if let frame = try output.take() { return frame }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw Capture.Problem.waiting
    }
}
