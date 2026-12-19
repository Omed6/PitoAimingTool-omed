import ReplayKit
import Vision
import CoreImage
import CoreMedia

class SampleHandler: RPBroadcastSampleHandler {

    private let sequenceHandler = VNSequenceRequestHandler()

    override func broadcastStarted(
        withSetupInfo setupInfo: [String : NSObject]?
    ) {
        print("Pito live detection started")
    }

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        guard sampleBufferType == .video else { return }

        guard let pixelBuffer =
            CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let request = VNDetectContoursRequest()
        request.contrastAdjustment = 1.0
        request.maximumImageDimension = 640

        do {
            try sequenceHandler.perform(
                [request],
                on: pixelBuffer
            )

            let count = request.results?.count ?? 0
            print("Pito live frame detected. Contours: \(count)")

        } catch {
            print("Vision detection error: \(error)")
        }
    }

    override func broadcastFinished() {
        print("Pito live detection stopped")
    }
}
