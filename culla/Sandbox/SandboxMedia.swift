#if CULLA_SANDBOX
import AVFoundation
import Photos   // Only for Apple's plain lists of values. They touch nothing.
import UIKit

// Where Culla gets its images and videos in the test app: drawn on the spot by
// `SandboxPicture`, never read from the iPhone.

// MARK: - Asking for them

nonisolated let PHImageResultIsDegradedKey = "sandbox.degraded"
nonisolated let PHImageResultIsInCloudKey = "sandbox.inCloud"
nonisolated let PHImageCancelledKey = "sandbox.cancelled"
nonisolated let PHImageErrorKey = "sandbox.error"
nonisolated let PHImageManagerMaximumSize = CGSize(width: -1, height: -1)

nonisolated final class PHImageRequestOptions: NSObject, @unchecked Sendable {
    var deliveryMode = PHImageRequestOptionsDeliveryMode.opportunistic
    var resizeMode = PHImageRequestOptionsResizeMode.fast
    var isNetworkAccessAllowed = false
    /// Answers before `requestImage` returns, on the same thread.
    var isSynchronous = false
}

nonisolated final class PHVideoRequestOptions: NSObject, @unchecked Sendable {
    var deliveryMode = PHVideoRequestOptionsDeliveryMode.automatic
    var isNetworkAccessAllowed = false
}

/// Carries an answer block to another thread.
nonisolated private struct SandboxAnswer<Value>: @unchecked Sendable { let call: (Value?, [AnyHashable: Any]?) -> Void }

nonisolated class PHImageManager: NSObject, @unchecked Sendable {
    private static let only = PHImageManager()
    class func `default`() -> PHImageManager { only }

    /// Four at a time, or a calendar full of thumbnails would take over the phone.
    private static let easel: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        return queue
    }()

    @discardableResult
    func requestImage(for asset: PHAsset, targetSize: CGSize, contentMode: PHImageContentMode, options: PHImageRequestOptions?, resultHandler: @escaping (UIImage?, [AnyHashable: Any]?) -> Void) -> Int32 {
        let photo = asset.photo
        if options?.isSynchronous == true {
            resultHandler(Self.image(of: photo, fitting: targetSize), [:])
            return 1
        }
        let answer = SandboxAnswer(call: resultHandler)
        Self.easel.addOperation {
            let image = Self.image(of: photo, fitting: targetSize)
            DispatchQueue.main.async { answer.call(image, [:]) } // Photos answers on the main thread too.
        }
        return 1
    }

    /// Nothing for a photo that has been deleted, like in Photos.
    private static func image(of photo: SandboxLibrary.Photo, fitting target: CGSize) -> UIImage? {
        guard SandboxLibrary.shared.everything({ $0.photos[photo.id] != nil }) else { return nil }
        return SandboxPicture.image(for: photo, fitting: target)
    }

    @discardableResult
    func requestPlayerItem(forVideo asset: PHAsset, options: PHVideoRequestOptions?, resultHandler: @escaping (AVPlayerItem?, [AnyHashable: Any]?) -> Void) -> Int32 {
        let photo = asset.photo
        let answer = SandboxAnswer(call: resultHandler)
        Self.easel.addOperation {
            let url = SandboxVideo.file(for: photo)
            DispatchQueue.main.async { answer.call(MainActor.assumeIsolated { url.map { AVPlayerItem(url: $0) } }, [:]) }
        }
        return 1
    }

    @discardableResult
    func requestAVAsset(forVideo asset: PHAsset, options: PHVideoRequestOptions?, resultHandler: @escaping (AVAsset?, AVAudioMix?, [AnyHashable: Any]?) -> Void) -> Int32 {
        let photo = asset.photo
        let answer = SandboxAnswer<AVAsset>(call: { video, info in resultHandler(video, nil, info) })
        Self.easel.addOperation {
            answer.call(SandboxVideo.file(for: photo).map { AVURLAsset(url: $0) }, [:])
        }
        return 1
    }
}

nonisolated final class PHCachingImageManager: PHImageManager, @unchecked Sendable {
    func startCachingImages(for assets: [PHAsset], targetSize: CGSize, contentMode: PHImageContentMode, options: PHImageRequestOptions?) {}
    func stopCachingImages(for assets: [PHAsset], targetSize: CGSize, contentMode: PHImageContentMode, options: PHImageRequestOptions?) {}
    func stopCachingImagesForAllAssets() {}
}

nonisolated extension SandboxPicture {
    static func image(for photo: SandboxLibrary.Photo, fitting target: CGSize) -> UIImage {
        if let file = photo.file, let image = SandboxStore.image(file, full: photo.size, fitting: target) { return image }
        return image(look: photo.look, scene: photo.scene, shot: photo.shot, size: photo.size, fitting: target)
    }
}

// MARK: - Videos

/// Makes a four-second clip of a photo, with a ball that crosses it, the first
/// time it's played. Kept in the test app's caches.
nonisolated enum SandboxVideo {
    private static let framesPerSecond: Int32 = 10
    /// One at a time: Culla asks for the same video twice almost at once.
    private static let lock = NSLock()

    static func file(for photo: SandboxLibrary.Photo) -> URL? {
        lock.withLock { readyFile(for: photo) }
    }

    private static func readyFile(for photo: SandboxLibrary.Photo) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(photo.id).mp4")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        do {
            try make(photo, at: url)
            return url
        } catch {
            print("[sandbox] couldn't make the video \(photo.id): \(error)")
            try? FileManager.default.removeItem(at: url)
            return nil
        }
    }

    private struct Failed: Error { let step: String }

    private static func make(_ photo: SandboxLibrary.Photo, at url: URL) throws {
        let size = photo.isLandscape ? CGSize(width: 960, height: 720) : CGSize(width: 720, height: 960)
        guard let still = SandboxPicture.image(for: photo, fitting: size).cgImage else { throw Failed(step: "drawing") }

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
        ])
        let frames = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failed(step: "starting") }
        writer.startSession(atSourceTime: .zero)

        let total = Int32(photo.duration) * framesPerSecond
        for frame in 0..<total {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002) }
            guard let pool = frames.pixelBufferPool else { throw writer.error ?? Failed(step: "getting memory") }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw Failed(step: "getting a frame") }
            CVPixelBufferLockBaseAddress(buffer, [])
            defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
            guard let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) else { throw Failed(step: "drawing a frame") }
            context.draw(still, in: CGRect(origin: .zero, size: size))
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: CGRect(x: size.width * CGFloat(frame) / CGFloat(total), y: size.height / 2, width: 60, height: 60))
            guard frames.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: framesPerSecond)) else {
                throw writer.error ?? Failed(step: "adding a frame")
            }
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else { throw writer.error ?? Failed(step: "finishing") }
    }
}
#endif
