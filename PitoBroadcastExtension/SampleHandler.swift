
import ReplayKit
import CoreMedia

class SampleHandler: RPBroadcastSampleHandler {

    override func broadcastStarted(withSetupInfo setupInfo: [String : NSObject]?) {
        print("Pito live broadcast started")
    }

    override func broadcastPaused() {
        print("Broadcast paused")
    }

    override func broadcastResumed() {
        print("Broadcast resumed")
    }

    override func broadcastFinished() {
        print("Broadcast finished")
    }

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        guard sampleBufferType == .video else { return }

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        print("Pito received live frame: \(width) x \(height)")
    }
}
