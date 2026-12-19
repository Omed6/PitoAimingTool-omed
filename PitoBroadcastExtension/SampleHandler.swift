import ReplayKit
import Vision
import CoreMedia

final class SampleHandler: RPBroadcastSampleHandler {

    private let sequenceHandler = VNSequenceRequestHandler()
    private var frameNumber = 0

    override func broadcastStarted(
        withSetupInfo setupInfo: [String : NSObject]?
    ) {
        frameNumber = 0
        NSLog("Pito live detection started")
    }

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        guard sampleBufferType == .video else { return }

        frameNumber += 1
        guard frameNumber % 6 == 0 else { return }

        guard let pixelBuffer =
            CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let request = VNDetectContoursRequest()
        request.contrastAdjustment = 1.2
        request.maximumImageDimension = 640

        do {
            try sequenceHandler.perform([request], on: pixelBuffer)

            let candidates = (request.results ?? []).flatMap {
                observation in

                observation.topLevelContours.compactMap { contour in
                    let b = contour.normalizedPath.boundingBoxOfPath

                    guard b.width >= 0.008,
                          b.height >= 0.008,
                          b.width <= 0.12,
                          b.height <= 0.12,
                          (0.72...1.28).contains(b.width / b.height)
                    else {
                        return nil
                    }

                    return String(
                        format: "(x: %.3f, y: %.3f)",
                        b.midX, b.midY
                    )
                }
            }

            NSLog(
                "Pito live: %d possible balls: %@",
                candidates.count,
                candidates.joined(separator: ", ")
            )

        } catch {
            NSLog("Pito detection error: %@", error.localizedDescription)
        }
    }

    override func broadcastFinished() {
        NSLog("Pito live detection stopped")
    }
}
