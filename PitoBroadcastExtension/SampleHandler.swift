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
            try sequenceHandler.perform(
                [request],
                on: pixelBuffer
            )

            var candidates: [String] = []

            if let observations = request.results {
                for observation in observations {
                    for contour in observation.topLevelContours {
                        let bounds =
                            contour.normalizedPath.boundingBoxOfPath

                        guard bounds.width >= 0.008,
                              bounds.height >= 0.008,
                              bounds.width <= 0.12,
                              bounds.height <= 0.12,
                              bounds.height > 0 else {
                            continue
                        }

                        let ratio = bounds.width / bounds.height

                        guard (0.72...1.28).contains(ratio) else {
                            continue
                        }

                        candidates.append(
                            String(
                                format: "(x: %.3f, y: %.3f)",
                                bounds.midX,
                                bounds.midY
                            )
                        )
                    }
                }
            }

            NSLog(
                "Pito live: %d possible balls: %@",
                candidates.count,
                candidates.joined(separator: ", ")
            )

        } catch {
            NSLog(
                "Pito detection error: %@",
                error.localizedDescription
            )
        }
    }

    override func broadcastFinished() {
        NSLog("Pito live detection stopped")
    }
}
