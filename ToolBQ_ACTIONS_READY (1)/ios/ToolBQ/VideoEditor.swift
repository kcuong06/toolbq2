import AVFoundation
import UIKit

struct OverlayOptions {
    var showHLine: Bool
    var showVLine: Bool
    var showChevronL: Bool
    var showChevronR: Bool
    var showBlinkCircle: Bool
    var logoImage: UIImage?
    var logoText: String
}

enum VideoEditor {
    static func exportEditedVideo(
        inputURL: URL,
        cutSeconds: Double,
        options: OverlayOptions,
        onProgress: @escaping (Double) -> Void
    ) async throws -> URL {
        let asset = AVAsset(url: inputURL)
        let duration = min(cutSeconds, asset.duration.seconds)
        
        let comp = AVMutableComposition()
        guard
            let vTrack = asset.tracks(withMediaType: .video).first,
            let vComp = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw NSError(domain: "Video", code: -1) }
        
        let timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        try vComp.insertTimeRange(timeRange, of: vTrack, at: .zero)
        vComp.preferredTransform = vTrack.preferredTransform
        
        var renderSize = vTrack.naturalSize.applying(vTrack.preferredTransform)
        renderSize = CGSize(width: abs(renderSize.width), height: abs(renderSize.height))
        
        if let aTrack = asset.tracks(withMediaType: .audio).first,
           let aComp = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? aComp.insertTimeRange(timeRange, of: aTrack, at: .zero)
        }
        
        let parent = CALayer()
        let videoLayer = CALayer()
        let overlay = CALayer()
        parent.frame = CGRect(origin: .zero, size: renderSize)
        videoLayer.frame = parent.frame
        overlay.frame = parent.frame
        overlay.masksToBounds = true
        
        if options.showHLine { overlay.addSublayer(makeLine(size: renderSize, vertical: false, alpha: 0.35)) }
        if options.showVLine { overlay.addSublayer(makeLine(size: renderSize, vertical: true,  alpha: 0.35)) }
        if options.showChevronL { overlay.addSublayer(makeChevron(text: "<", size: renderSize, leftToRight: true,  total: duration)) }
        if options.showChevronR { overlay.addSublayer(makeChevron(text: ">", size: renderSize, leftToRight: false, total: duration)) }
        if options.showBlinkCircle { overlay.addSublayer(makeBlinkCircle(size: renderSize, appearFor: 3, every: 10, total: duration)) }
        if let img = options.logoImage { overlay.addSublayer(makeLogoImage(img: img, size: renderSize, opacity: 0.35)) }
        if !options.logoText.isEmpty { overlay.addSublayer(makeLogoText(text: options.logoText, size: renderSize, opacity: 0.35)) }
        
        let videoComp = AVMutableVideoComposition()
        videoComp.renderSize = renderSize
        videoComp.frameDuration = CMTime(value: 1, timescale: 30)
        let instr = AVMutableVideoCompositionInstruction()
        instr.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        let layerInstr = AVMutableVideoCompositionLayerInstruction(assetTrack: vComp)
        instr.layerInstructions = [layerInstr]
        videoComp.instructions = [instr]
        videoComp.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parent
        )
        parent.addSublayer(videoLayer)
        parent.addSublayer(overlay)
        
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        guard let exporter = AVAssetExportSession(asset: comp, presetName: AVAssetExportPreset1280x720) else {
            throw NSError(domain: "Export", code: -2)
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = .mp4
        exporter.videoComposition = videoComp
        exporter.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 600))
        exporter.shouldOptimizeForNetworkUse = true
        
        Task.detached {
            while exporter.status == .waiting || exporter.status == .exporting {
                await MainActor.run { onProgress(Double(exporter.progress)) }
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            exporter.exportAsynchronously {
                if let e = exporter.error { cont.resume(throwing: e) }
                else { cont.resume() }
            }
        }
        return outputURL
    }
    
    private static func makeLine(size: CGSize, vertical: Bool, alpha: CGFloat) -> CALayer {
        let shape = CAShapeLayer()
        shape.strokeColor = UIColor.white.withAlphaComponent(alpha).cgColor
        shape.lineWidth = 2
        let path = UIBezierPath()
        if vertical {
            let x = size.width / 2
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
        } else {
            let y = size.height / 2
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
        }
        shape.path = path.cgPath
        return shape
    }
    
    private static func makeChevron(text: String, size: CGSize, leftToRight: Bool, total: Double) -> CALayer {
        let t = CATextLayer()
        t.string = text
        t.font = UIFont.boldSystemFont(ofSize: 40)
        t.fontSize = 40
        t.alignmentMode = .center
        t.foregroundColor = UIColor.white.withAlphaComponent(0.4).cgColor
        t.contentsScale = UIScreen.main.scale
        let w: CGFloat = 50, h: CGFloat = 50
        t.frame = CGRect(x: -w, y: size.height * 0.15, width: w, height: h)
        let anim = CABasicAnimation(keyPath: "position.x")
        anim.fromValue = leftToRight ? -w : (size.width + w)
        anim.toValue   = leftToRight ? (size.width + w) : -w
        anim.duration = 4
        anim.beginTime = AVCoreAnimationBeginTimeAtZero + 1
        anim.repeatCount = Float(ceil(total / 6))
        anim.autoreverses = false
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        t.add(anim, forKey: "move")
        return t
    }
    
    private static func makeBlinkCircle(size: CGSize, appearFor: Double, every: Double, total: Double) -> CALayer {
        let r: CGFloat = 18
        let layer = CALayer()
        layer.frame = CGRect(x: size.width * 0.85 - r, y: size.height * 0.15 - r, width: r * 2, height: r * 2)
        layer.cornerRadius = r
        layer.backgroundColor = UIColor.white.withAlphaComponent(0.5).cgColor
        
        let k = CAKeyframeAnimation(keyPath: "opacity")
        let period = every
        let steps = Int(ceil(total / period))
        k.values = [0, 1, 1, 0]
        k.keyTimes = [0, 0.1, NSNumber(value: appearFor/period), 1]
        k.duration = period
        k.beginTime = AVCoreAnimationBeginTimeAtZero
        k.repeatCount = Float(steps)
        layer.add(k, forKey: "blink")
        return layer
    }
    
    private static func makeLogoImage(img: UIImage, size: CGSize, opacity: CGFloat) -> CALayer {
        let maxW: CGFloat = size.width * 0.18
        let scale = min(1, maxW / max(img.size.width, 1))
        let w = img.size.width * scale
        let h = img.size.height * scale
        let x = size.width - w - 16
        let y: CGFloat = 16
        let l = CALayer()
        l.frame = CGRect(x: x, y: y, width: w, height: h)
        l.contents = img.cgImage
        l.opacity = Float(opacity)
        l.masksToBounds = true
        l.cornerRadius = 6
        return l
    }
    
    private static func makeLogoText(text: String, size: CGSize, opacity: CGFloat) -> CALayer {
        let t = CATextLayer()
        t.string = text
        t.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        t.fontSize = 18
        t.alignmentMode = .left
        t.foregroundColor = UIColor.white.withAlphaComponent(opacity).cgColor
        t.contentsScale = UIScreen.main.scale
        let padding: CGFloat = 16
        t.frame = CGRect(x: padding, y: padding, width: size.width * 0.5, height: 28)
        t.shadowOpacity = 0.3
        t.shadowRadius = 2
        t.shadowOffset = CGSize(width: 0, height: 1)
        return t
    }
}
