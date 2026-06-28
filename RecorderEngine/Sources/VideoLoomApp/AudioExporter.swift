import AVFoundation
import Foundation

enum AudioExporter {
    static func export(from videoURL: URL) async {
        let audioURL = videoURL.deletingPathExtension().appendingPathExtension("m4a")
        try? FileManager.default.removeItem(at: audioURL)

        let asset = AVURLAsset(url: videoURL)
        guard let session = AVAssetExportSession(asset: asset,
                                                 presetName: AVAssetExportPresetPassthrough) else { return }
        session.outputURL = audioURL
        session.outputFileType = .m4a

        await session.export()
    }
}
