import AppKit
import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

// MARK: - 数据

struct Theme {
    var id: String
    var name: String
    var imagePath: String
    var number: Int
    var count: Int
    var favorite: Bool = false
}

let stateRoot = (NSHomeDirectory() as NSString)
    .appendingPathComponent("Library/Application Support/CodexDreamSkinStudio")
let themesRoot = (stateRoot as NSString).appendingPathComponent("themes")
let usagePath = (stateRoot as NSString).appendingPathComponent("usage.json")
let switchScript = (NSHomeDirectory() as NSString)
    .appendingPathComponent(".codex/codex-dream-skin-studio/scripts/switch-theme-macos.sh")

// MARK: - 缩略图缓存（降低常驻内存：不再把 2400×1350 原图整张解码进列表）
let thumbsRoot = (stateRoot as NSString).appendingPathComponent("thumbs3")
final class ThumbCache {
    static let shared = ThumbCache()
    private var store: [String: NSImage] = [:]
    private var order: [String] = []
    private let limit = 16

    func image(key: String) -> NSImage? {
        if let img = store[key] {
            if let i = order.firstIndex(of: key) { order.remove(at: i); order.append(key) }
            return img
        }
        return nil
    }

    func put(_ img: NSImage, key: String) {
        store[key] = img
        order.append(key)
        while order.count > limit {
            let old = order.removeFirst()
            store.removeValue(forKey: old)
        }
    }
}

/// 把圆角烘进图片像素，避免每个 imageView 长期持有离屏遮罩缓冲。
func roundedCopy(_ cg: CGImage, radius: CGFloat) -> CGImage? {
    let w = cg.width, h = cg.height
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                             bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
    let rect = CGRect(x: 0, y: 0, width: w, height: h)
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    ctx.draw(cg, in: rect)
    return ctx.makeImage()
}

/// 生成（或复用）384px 缩略图，返回可显示的小图。原图只在生成时短暂解码。
func thumbnailImage(for path: String, key: String) -> NSImage? {
    if let hit = ThumbCache.shared.image(key: key) { return hit }
    let fm = FileManager.default
    let dest = (thumbsRoot as NSString).appendingPathComponent("\(key).png")
    let srcDate = (try? fm.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? nil
    let dstDate = (try? fm.attributesOfItem(atPath: dest)[.modificationDate] as? Date) ?? nil
    let fresh = dstDate != nil && srcDate != nil && dstDate! >= srcDate!
    if !fresh, let img = NSImage(contentsOfFile: dest), dstDate != nil {
        ThumbCache.shared.put(img, key: key)
        return img
    }
    let url = URL(fileURLWithPath: path)
    let opts: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 384,
        kCGImageSourceShouldCacheImmediately: false,
    ]
    var thumb: NSImage? = nil
    if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
       let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
        let rounded = roundedCopy(cg, radius: 16) ?? cg
        thumb = NSImage(cgImage: rounded, size: NSSize(width: cg.width, height: cg.height))
        if let data = pngData(rounded) {
            try? fm.createDirectory(atPath: thumbsRoot, withIntermediateDirectories: true)
            try? data.write(to: URL(fileURLWithPath: dest))
        }
    }
    if let thumb { ThumbCache.shared.put(thumb, key: key) }
    else if let fallback = NSImage(contentsOfFile: path) { thumb = fallback }
    return thumb
}

func loadUsage() -> [String: Any] {
    guard let data = FileManager.default.contents(atPath: usagePath),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return ["schema": 1, "numbers": [String: Int](), "counts": [String: Int](),
                "random": ["enabled": false, "intervalMinutes": 30]]
    }
    return obj
}

func saveUsage(_ usage: [String: Any]) {
    if let data = try? JSONSerialization.data(withJSONObject: usage, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: usagePath))
    }
}

func discoverThemes() -> [Theme] {
    var usage = loadUsage()
    var numbers = usage["numbers"] as? [String: Int] ?? [:]
    let counts = usage["counts"] as? [String: Int] ?? [:]
    let favorites = Set((usage["favorites"] as? [String]) ?? [])
    let fm = FileManager.default
    var list: [(String, String, String)] = []
    if let dirs = try? fm.contentsOfDirectory(atPath: themesRoot) {
        for dir in dirs.sorted() {
            let path = (themesRoot as NSString).appendingPathComponent(dir)
            let metaPath = (path as NSString).appendingPathComponent("theme.json")
            guard let data = fm.contents(atPath: metaPath),
                  let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = meta["id"] as? String, !id.isEmpty else { continue }
            let image = (meta["image"] as? String) ?? "background.jpg"
            let imagePath = (path as NSString).appendingPathComponent(image)
            guard fm.fileExists(atPath: imagePath) else { continue }
            list.append((id, (meta["name"] as? String) ?? id, imagePath))
        }
    }
    var next = (numbers.values.max() ?? 0) + 1
    var themes: [Theme] = []
    for (id, name, imagePath) in list {
        if numbers[id] == nil { numbers[id] = next; next += 1 }
        themes.append(Theme(id: id, name: name, imagePath: imagePath,
                            number: numbers[id] ?? 0, count: counts[id] ?? 0,
                            favorite: favorites.contains(id)))
    }
    usage["numbers"] = numbers
    usage["counts"] = counts
    saveUsage(usage)
    return themes.sorted { $0.number < $1.number }
}

func bumpCount(_ id: String) {
    var usage = loadUsage()
    var counts = usage["counts"] as? [String: Int] ?? [:]
    counts[id, default: 0] += 1
    usage["counts"] = counts
    saveUsage(usage)
}

func currentThemeID() -> String? {
    let path = (stateRoot as NSString).appendingPathComponent("theme/theme.json")
    guard let data = FileManager.default.contents(atPath: path),
          let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return meta["id"] as? String
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}


// MARK: - 从图片新建主题

func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }

func hsvHex(_ h: Double, _ s: Double, _ v: Double) -> String {
    let hh = h.truncatingRemainder(dividingBy: 1.0) * 6
    let i = Int(floor(hh))
    let f = hh - Double(i)
    let p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s)
    let rgb: (Double, Double, Double)
    switch (i % 6) {
    case 0: rgb = (v, t, p)
    case 1: rgb = (q, v, p)
    case 2: rgb = (p, v, t)
    case 3: rgb = (p, q, v)
    case 4: rgb = (t, p, v)
    default: rgb = (v, p, q)
    }
    return String(format: "#%02x%02x%02x", Int(rgb.0 * 255), Int(rgb.1 * 255), Int(rgb.2 * 255))
}

func cgImage(from url: URL) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

func bitmapContext(_ w: Int, _ h: Int) -> CGContext? {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
}

func averageColor(_ cg: CGImage) -> (Double, Double, Double)? {
    guard let ctx = bitmapContext(1, 1) else { return nil }
    ctx.interpolationQuality = .medium
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    guard let data = ctx.data else { return nil }
    let p = data.bindMemory(to: UInt8.self, capacity: 4)
    return (Double(p[0]) / 255, Double(p[1]) / 255, Double(p[2]) / 255)
}

func rgbToHSV(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
    let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
    var h = 0.0
    if d > 0.0001 {
        if mx == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
        else if mx == g { h = (b - r) / d + 2 }
        else { h = (r - g) / d + 4 }
        h /= 6
        if h < 0 { h += 1 }
    }
    return (h, mx == 0 ? 0 : d / mx, mx)
}

func palette(from cg: CGImage) -> [String: String] {
    var bins = [Double](repeating: 0, count: 24)
    var vivid = (s: 0.0, h: 0.0, v: 0.0)
    var brightest = (score: 0.0, h: 0.0, s: 0.0, v: 0.0)
    var sumS = 0.0, sumV = 0.0, count = 0.0
    if let ctx = bitmapContext(40, 40) {
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 40, height: 40))
        if let data = ctx.data {
            let p = data.bindMemory(to: UInt8.self, capacity: 40 * 40 * 4)
            for i in stride(from: 0, to: 40 * 40 * 4, by: 4) {
                let (h, s, v) = rgbToHSV(Double(p[i]) / 255, Double(p[i + 1]) / 255, Double(p[i + 2]) / 255)
                if v < 0.06 { continue }
                let w = s * (0.35 + v)
                bins[min(23, Int(h * 24))] += w
                sumS += s; sumV += v; count += 1
                let vividScore = s * (0.5 + v)
                if vividScore > vivid.s { vivid = (s, h, v) }
                let brightScore = v * (0.3 + s)
                if brightScore > brightest.score { brightest = (brightScore, h, s, v) }
            }
        }
    }
    var domBin = 0
    for (i, w) in bins.enumerated() where w > bins[domBin] { domBin = i }
    let domH = (Double(domBin) + 0.5) / 24
    let avgS = count > 0 ? sumS / count : 0.4
    let avgV = count > 0 ? sumV / count : 0.5

    // 次要色相：离强调色最远的强势色相
    var secBin = -1, secW = -1.0
    for (i, w) in bins.enumerated() where w > 0 {
        let h = (Double(i) + 0.5) / 24
        var dist = abs(h - vivid.h); dist = min(dist, 1 - dist)
        if dist > 0.18 && w * dist > secW { secW = w * dist; secBin = i }
    }
    let secH = secBin >= 0 ? (Double(secBin) + 0.5) / 24 : (vivid.h + 0.5).truncatingRemainder(dividingBy: 1)

    let accentS = clamp(max(0.45, vivid.s), 0, 1)
    let accentV = clamp(vivid.v, 0.62, 0.86)
    let accentHex = hsvHex(vivid.h, accentS, accentV)
    let accentRGB = (Double(Int(accentHex.dropFirst(1).prefix(2), radix: 16) ?? 0) / 255,
                     Double(Int(accentHex.dropFirst(3).prefix(2), radix: 16) ?? 0) / 255,
                     Double(Int(accentHex.dropFirst(5).prefix(2), radix: 16) ?? 0) / 255)
    return [
        "background": hsvHex(domH, min(0.55, avgS * 0.7), 0.055),
        "panel": hsvHex(domH, min(0.5, avgS * 0.6), 0.10),
        "panelAlt": hsvHex(domH, min(0.45, avgS * 0.55), 0.14),
        "accent": accentHex,
        "accentAlt": hsvHex(vivid.h, max(0.25, vivid.s * 0.55), 0.93),
        "secondary": hsvHex(secH, 0.5, 0.68),
        "highlight": hsvHex(brightest.h, max(0.3, brightest.s * 0.7), 0.92),
        "text": hsvHex(domH, 0.055, 0.965),
        "muted": hsvHex(domH, 0.14, 0.68),
        "line": String(format: "rgba(%d, %d, %d, .28)",
                       Int(accentRGB.0 * 255), Int(accentRGB.1 * 255), Int(accentRGB.2 * 255)),
        "_avgV": String(avgV),
    ]
}

func paddedWide(_ cg: CGImage) -> CGImage {
    let ratio = Double(cg.width) / Double(cg.height)
    if ratio >= 1.45 { return cg }
    let W = 2400, H = 1350
    guard let ctx = bitmapContext(W, H) else { return cg }
    let avg = averageColor(cg) ?? (0.06, 0.06, 0.09)
    ctx.setFillColor(red: avg.0 * 0.35, green: avg.1 * 0.35, blue: avg.2 * 0.35, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let sh = CGFloat(H), sw = sh * CGFloat(ratio)
    ctx.draw(cg, in: CGRect(x: (CGFloat(W) - sw) / 2, y: 0, width: sw, height: sh))
    return ctx.makeImage() ?? cg
}

func pngData(_ cg: CGImage) -> Data? {
    let out = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, cg, nil)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return out as Data
}

func jpegData(_ cg: CGImage, quality: Double = 0.88) -> Data? {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return data as Data
}


// MARK: - GIF 处理

func isAnimatedGIF(_ url: URL) -> Bool {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
    return CGImageSourceGetCount(src) > 1
}

// ChatGPT 渲染层对单个内联 CSS 值有约 2MB 上限，base64 后约放大 1.34 倍
let GIF_BASE64_BUDGET = 1_400_000

func compressGIF(_ data: Data, maxWidth: CGFloat, step: Int) -> Data? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let count = CGImageSourceGetCount(src)
    guard count > 1 else { return nil }
    let out = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(out, "com.compuserve.gif" as CFString,
                                                      (count + step - 1) / step, nil) else { return nil }
    CGImageDestinationSetProperties(dest, [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
    ] as CFDictionary)
    for i in stride(from: 0, to: count, by: step) {
        guard let frame = CGImageSourceCreateImageAtIndex(src, i, nil) else { continue }
        let delay: Double = {
            guard let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any],
                  let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any],
                  let d = gif[kCGImagePropertyGIFDelayTime] as? Double, d > 0.01 else { return 0.08 }
            return min(d * Double(step), 0.5)
        }()
        var image = frame
        if maxWidth > 0, CGFloat(frame.width) > maxWidth {
            let ratio = maxWidth / CGFloat(frame.width)
            let w = Int(maxWidth), h = max(1, Int(CGFloat(frame.height) * ratio))
            if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.interpolationQuality = .high
                ctx.draw(frame, in: CGRect(x: 0, y: 0, width: w, height: h))
                if let scaled = ctx.makeImage() { image = scaled }
            }
        }
        CGImageDestinationAddImage(dest, image, [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: delay,
                kCGImagePropertyGIFUnclampedDelayTime: delay,
            ]
        ] as CFDictionary)
    }
    guard CGImageDestinationFinalize(dest) else { return nil }
    return out as Data
}

func fitGIF(_ data: Data) -> Data? {
    if data.count <= GIF_BASE64_BUDGET { return data }
    for (w, step) in [(CGFloat(0), 1), (CGFloat(640), 2), (CGFloat(480), 2), (CGFloat(400), 3)] {
        if let out = compressGIF(data, maxWidth: w, step: step), out.count <= GIF_BASE64_BUDGET {
            return out
        }
    }
    return nil
}

// MARK: - 视频转动态壁纸
//
// ChatGPT 渲染层给壁纸用的 CSS 自定义属性有硬上限：base64 后超过约 2MB 会被静默丢弃
// （实测 2048KB 成功、2050KB 起读回为空），所以 GIF 原文件必须控制在 1.4MB 以内。
// 采用「正放 + 倒放」拼接，接缝天然无缝，且不用寻找视频里的匹配帧。

let VIDEO_CLIP_SECONDS = 3.0
let VIDEO_FPS = 6.0

/// 从视频中截取一段，正放后倒放拼接成无缝循环 GIF。
func videoToGIF(_ url: URL) -> (data: Data, cover: CGImage)? {
    let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    let duration = CMTimeGetSeconds(asset.duration)
    guard duration.isFinite, duration > 0.5 else { return nil }

    // 跳过片头，从 10% 处开始取，避免黑场和字幕
    let clip = min(VIDEO_CLIP_SECONDS, max(1.0, duration * 0.25))
    let start = min(duration * 0.10, max(0, duration - clip - 0.1))

    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    generator.maximumSize = CGSize(width: 720, height: 720)

    let frameCount = max(4, Int(clip * VIDEO_FPS))
    var frames: [CGImage] = []
    frames.reserveCapacity(frameCount)
    for i in 0..<frameCount {
        let t = CMTime(seconds: start + Double(i) / VIDEO_FPS, preferredTimescale: 600)
        if let cg = try? generator.copyCGImage(at: t, actualTime: nil) { frames.append(cg) }
    }
    guard frames.count >= 4 else { return nil }

    // 正放 + 倒放（去掉首尾重复帧），循环回到起点时画面完全一致
    var loop = frames
    loop.append(contentsOf: Array(frames.dropFirst().dropLast().reversed()))
    guard let cover = frames.first else { return nil }

    let delay = 1.0 / VIDEO_FPS
    // 从大往小试，挑第一个能塞进预算的尺寸
    for maxWidth in [720, 640, 560, 480, 420, 380] {
        guard let data = encodeGIF(loop, maxWidth: CGFloat(maxWidth), delay: delay) else { continue }
        if data.count <= GIF_BASE64_BUDGET { return (data, cover) }
    }
    return nil
}

/// 把连续帧编码成循环 GIF，超过 maxWidth 时等比缩小。
func encodeGIF(_ frames: [CGImage], maxWidth: CGFloat, delay: Double) -> Data? {
    let out = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(out, "com.compuserve.gif" as CFString,
                                                     frames.count, nil) else { return nil }
    CGImageDestinationSetProperties(dest, [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
    ] as CFDictionary)
    let props: [CFString: Any] = [
        kCGImagePropertyGIFDictionary: [
            kCGImagePropertyGIFDelayTime: delay,
            kCGImagePropertyGIFUnclampedDelayTime: delay
        ]
    ]
    for frame in frames {
        var image = frame
        if CGFloat(frame.width) > maxWidth {
            let ratio = maxWidth / CGFloat(frame.width)
            let w = Int(maxWidth), h = max(1, Int(CGFloat(frame.height) * ratio))
            if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.interpolationQuality = .high
                ctx.draw(frame, in: CGRect(x: 0, y: 0, width: w, height: h))
                image = ctx.makeImage() ?? frame
            }
        }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
    }
    guard CGImageDestinationFinalize(dest) else { return nil }
    return out as Data
}

/// 是否是需要抽帧转换的视频文件
func isVideoFile(_ url: URL) -> Bool {
    ["mp4", "mov", "m4v", "avi", "mkv", "webm"].contains(url.pathExtension.lowercased())
}

func makeTheme(from url: URL, index: Int, forcedID: String? = nil, forcedName: String? = nil) -> String? {
    let isGIF = url.pathExtension.lowercased() == "gif" && isAnimatedGIF(url)
    var gifData: Data? = nil
    var cg: CGImage!
    if isVideoFile(url) {
        guard let made = videoToGIF(url) else {
            NSLog("[gpt壁纸] 视频无法转成动态壁纸（可能过长或格式不支持）: %@", url.lastPathComponent)
            return nil
        }
        gifData = made.data
        cg = paddedWide(made.cover)
    } else if isGIF {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        guard let fitted = fitGIF(raw) else {
            NSLog("[gpt壁纸] GIF 过大，压缩后仍超出限制: %@", url.lastPathComponent)
            return nil
        }
        gifData = fitted
        guard let src = CGImageSourceCreateWithData(fitted as CFData, nil),
              let first = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        cg = first
    } else {
        guard let loaded = cgImage(from: url) else { return nil }
        cg = paddedWide(loaded)
    }
    let data: Data
    if let gifData {
        data = gifData
    } else {
        guard let jpg = jpegData(cg), jpg.count > 0, jpg.count < 10 * 1024 * 1024 else { return nil }
        data = jpg
    }
    let fm = FileManager.default
    let id = forcedID ?? "img-user-\(UUID().uuidString.prefix(8).lowercased())"
    let dir = (themesRoot as NSString).appendingPathComponent(id)
    try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let imgName = gifData == nil ? "background.jpg" : "background.gif"
    let imgPath = (dir as NSString).appendingPathComponent(imgName)
    do { try data.write(to: URL(fileURLWithPath: imgPath)) } catch { return nil }

    var colors = palette(from: cg)
    colors.removeValue(forKey: "_avgV")
    let name: String
    if let forcedName {
        name = forcedName
    } else {
        let scene = classifyScene(cg)
        name = uniqueThemeName(scene, hueWord: hueWord(colors["accent"] ?? "#5a6fa8"))
    }
    let theme: [String: Any] = [
        "schemaVersion": 1,
        "id": id,
        "name": name,
        "brandSubtitle": "CODEX DREAM SKIN",
        "tagline": "这一张，是我自己放进来的。",
        "projectPrefix": "选择项目 · ",
        "projectLabel": "◇  选择项目",
        "statusText": "DREAM SKIN ONLINE",
        "quote": "MAKE SOMETHING WONDERFUL",
        "image": imgName,
        "appearance": "dark",
        "art": ["focusX": 0.4, "focusY": 0.4, "safeArea": "right", "taskMode": "full"],
        "colors": colors,
        "promoTitle": "Codex Dream Skin",
        "promoSub": name,
        "promoUrl": "https://github.com/Fei-Away/Codex-Dream-Skin",
    ]
    if let json = try? JSONSerialization.data(withJSONObject: theme, options: [.prettyPrinted]) {
        try? json.write(to: URL(fileURLWithPath: (dir as NSString).appendingPathComponent("theme.json")))
    } else { return nil }
    return id
}


final class PillButton: NSView {
    private let label = NSTextField(labelWithString: "")
    var onClick: (() -> Void)?
    private var accent = false

    init(title: String, width: CGFloat, accent: Bool = false) {
        self.accent = accent
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 30))
        wantsLayer = true
        layer?.cornerRadius = 9
        label.frame = NSRect(x: 0, y: 5, width: width, height: 20)
        label.alignment = .center
        label.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        label.stringValue = title
        addSubview(label)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    func setTitle(_ t: String, accent on: Bool) {
        label.stringValue = t
        accent = on
        refresh()
    }

    private func refresh() {
        layer?.backgroundColor = (accent ? NSColor(red: 0.86, green: 0.47, blue: 0.32, alpha: 1)
                                        : PAL.pillBg).cgColor
        label.textColor = accent ? NSColor(white: 0.99, alpha: 1) : PAL.pillText
    }

    override func mouseDown(with event: NSEvent) { onClick?() }
}



// MARK: - 界面配色

enum UIStyle: String {
    case system, white, gray, black
    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .white:  return "白"
        case .gray:   return "灰"
        case .black:  return "黑"
        }
    }
    static let ordered: [UIStyle] = [.system, .white, .gray, .black]
}

struct Palette {
    var window: NSColor
    var card: NSColor
    var cardCurrent: NSColor
    var border: NSColor
    var borderCurrent: NSColor
    var text: NSColor
    var sub: NSColor
    var hint: NSColor
    var badge: NSColor
    var heartStroke: NSColor
    var heartFillBg: NSColor
    var pillBg: NSColor
    var pillText: NSColor
}

let PALETTE_GRAY = Palette(
    window: NSColor(white: 0.23, alpha: 1),
    card: NSColor(white: 0.29, alpha: 1),
    cardCurrent: NSColor(white: 0.34, alpha: 1),
    border: NSColor(white: 0.42, alpha: 1),
    borderCurrent: NSColor(red: 0.98, green: 0.58, blue: 0.38, alpha: 1),
    text: NSColor(white: 0.99, alpha: 1),
    sub: NSColor(white: 0.80, alpha: 1),
    hint: NSColor(white: 0.74, alpha: 1),
    badge: NSColor(red: 1.0, green: 0.72, blue: 0.52, alpha: 1),
    heartStroke: NSColor(white: 0.95, alpha: 0.85),
    heartFillBg: NSColor(white: 0.12, alpha: 0.42),
    pillBg: NSColor(white: 0.42, alpha: 1),
    pillText: NSColor(white: 0.98, alpha: 1))

let PALETTE_WHITE = Palette(
    window: NSColor(white: 0.95, alpha: 1),
    card: NSColor.white,
    cardCurrent: NSColor(red: 1.0, green: 0.96, blue: 0.93, alpha: 1),
    border: NSColor(white: 0.84, alpha: 1),
    borderCurrent: NSColor(red: 0.90, green: 0.44, blue: 0.20, alpha: 1),
    text: NSColor(white: 0.11, alpha: 1),
    sub: NSColor(white: 0.36, alpha: 1),
    hint: NSColor(white: 0.45, alpha: 1),
    badge: NSColor(red: 0.76, green: 0.32, blue: 0.10, alpha: 1),
    heartStroke: NSColor(white: 0.30, alpha: 0.75),
    heartFillBg: NSColor(white: 0.90, alpha: 0.85),
    pillBg: NSColor(white: 0.88, alpha: 1),
    pillText: NSColor(white: 0.15, alpha: 1))

let PALETTE_BLACK = Palette(
    window: NSColor(white: 0.075, alpha: 1),
    card: NSColor(white: 0.115, alpha: 1),
    cardCurrent: NSColor(white: 0.17, alpha: 1),
    border: NSColor(white: 0.22, alpha: 1),
    borderCurrent: NSColor(red: 1.0, green: 0.55, blue: 0.32, alpha: 1),
    text: NSColor(white: 0.96, alpha: 1),
    sub: NSColor(white: 0.66, alpha: 1),
    hint: NSColor(white: 0.55, alpha: 1),
    badge: NSColor(red: 1.0, green: 0.68, blue: 0.45, alpha: 1),
    heartStroke: NSColor(white: 0.9, alpha: 0.8),
    heartFillBg: NSColor(white: 0.05, alpha: 0.55),
    pillBg: NSColor(white: 0.22, alpha: 1),
    pillText: NSColor(white: 0.95, alpha: 1))

let appVersion = "1.9.3"

var uiStyle: UIStyle = .system
var PAL: Palette = PALETTE_GRAY
var blurAmount: Double = 10
var intensityAmount: Double = 50

func resolvedPalette() -> Palette {
    switch uiStyle {
    case .white:  return PALETTE_WHITE
    case .gray:   return PALETTE_GRAY
    case .black:  return PALETTE_BLACK
    case .system:
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return dark ? PALETTE_BLACK : PALETTE_WHITE
    }
}

// MARK: - 首次启动导入内置壁纸

func existingThemeNames() -> Set<String> {
    var names = Set<String>()
    if let dirs = try? FileManager.default.contentsOfDirectory(atPath: themesRoot) {
        for dir in dirs {
            let metaPath = ((themesRoot as NSString).appendingPathComponent(dir) as NSString)
                .appendingPathComponent("theme.json")
            if let data = FileManager.default.contents(atPath: metaPath),
               let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let name = meta["name"] as? String {
                names.insert(name)
            }
        }
    }
    return names
}

@discardableResult
func seedBundledWallpapers() -> Int {
    guard let res = Bundle.main.resourcePath else { return 0 }
    let dir = (res as NSString).appendingPathComponent("Wallpapers")
    let indexPath = (dir as NSString).appendingPathComponent("index.json")
    guard let data = FileManager.default.contents(atPath: indexPath),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let list = obj["wallpapers"] as? [[String: Any]] else { return 0 }

    var usage = loadUsage()
    if (usage["bundledSeed"] as? String) == "1" { return 0 }

    let have = existingThemeNames()
    var added = 0
    for (i, item) in list.enumerated() {
        guard let file = item["file"] as? String,
              let name = item["name"] as? String else { continue }
        if have.contains(name) { continue }          // 已有同名主题，跳过（避免重复）
        let num = item["number"] as? Int ?? (i + 1)
        let id = String(format: "img-bundled-%02d", num)
        let src = (dir as NSString).appendingPathComponent(file)
        if makeTheme(from: URL(fileURLWithPath: src), index: num,
                     forcedID: id, forcedName: name) != nil {
            added += 1
        }
    }
    usage["bundledSeed"] = "1"
    saveUsage(usage)
    return added
}



// MARK: - 编号唯一性

func themeIDsOnDisk() -> [String] {
    guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: themesRoot) else { return [] }
    return dirs.filter { dir in
        FileManager.default.fileExists(atPath:
            ((themesRoot as NSString).appendingPathComponent(dir) as NSString).appendingPathComponent("theme.json"))
    }.sorted()
}

/// 保证：① 每个存在的主题都有编号；② 编号互不重复；③ 已删除主题的编号被回收
@discardableResult
func normalizeNumbers() -> [String: Int] {
    var usage = loadUsage()
    var numbers = usage["numbers"] as? [String: Int] ?? [:]
    let ids = themeIDsOnDisk()
    let idSet = Set(ids)

    // 回收已不存在的主题编号
    numbers = numbers.filter { idSet.contains($0.key) }

    var used = Set<Int>()
    var result: [String: Int] = [:]
    var cursor = 1
    func takeNext() -> Int {
        while used.contains(cursor) { cursor += 1 }
        used.insert(cursor)
        return cursor
    }

    // 先按编号排序保留，重复的重新分配
    for (id, n) in numbers.sorted(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
        if used.contains(n) {
            result[id] = takeNext()
        } else {
            used.insert(n)
            result[id] = n
        }
    }
    // 没有编号的主题补上
    for id in ids where result[id] == nil {
        result[id] = takeNext()
    }

    usage["numbers"] = result
    saveUsage(usage)
    return result
}

// MARK: - 本地 AI 取名

let SCENE_RULES: [(keys: [String], phrase: String)] = [
    (["ocean", "sea", "beach", "coast", "shore"], "碧海晴岚"),
    (["snow", "frozen", "ice", "glacier", "winter"], "霜原极光"),
    (["aurora", "night_sky", "star", "moon", "galaxy", "space"], "星屑长夜"),
    (["cherry", "blossom", "flower", "petal", "sakura"], "樱岸春昼"),
    (["city", "skyline", "building", "urban", "street", "architecture"], "霓城夜色"),
    (["mountain", "hill", "valley", "cliff"], "山野长歌"),
    (["forest", "tree", "wood", "leaf", "garden", "plant"], "林间微光"),
    (["lake", "river", "pond", "waterfall"], "水色天光"),
    (["room", "indoor", "furniture", "interior", "desk", "table"], "室内心事"),
    (["food", "dessert", "drink", "cafe"], "午后食光"),
    (["car", "vehicle", "motor", "road"], "街头夜行"),
    (["sky", "cloud", "sunset", "sunrise", "dusk"], "云上晚照"),
    (["rain", "fog", "mist"], "雨雾薄暮"),
    (["costume", "clothing", "dress", "kimono"], "盛装一刻"),
    (["people", "adult", "person", "portrait", "selfie"], "少年心事"),
]

let HUE_WORDS: [(limit: Double, word: String)] = [
    (20, "绯红"), (45, "暖橙"), (70, "鎏金"), (160, "青翠"),
    (200, "湖青"), (250, "幽蓝"), (290, "紫罗兰"), (330, "品红"), (361, "绯红"),
]

func classifyScene(_ cg: CGImage) -> String {
    let request = VNClassifyImageRequest()
    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
    guard (try? handler.perform([request])) != nil,
          let results = request.results, !results.isEmpty else { return "光影一隅" }
    let characterKeys = ["people", "adult", "person", "portrait", "selfie", "human"]
    let top = results.prefix(15)
    var bestPhrase = "光影一隅"
    var bestScore = 0.0
    for (order, rule) in SCENE_RULES.enumerated() {
        var score = 0.0
        for obs in top {
            let id = obs.identifier.lowercased()
            if characterKeys.contains(where: { id.contains($0) }) { continue }
            guard rule.keys.contains(where: { id.contains($0) }) else { continue }
            score = max(score, Double(obs.confidence))
        }
        // 越靠前的规则越具体，给一点点加成，避免 night_sky 抢掉樱花
        score *= (1.0 + Double(SCENE_RULES.count - order) * 0.01)
        if score > bestScore { bestScore = score; bestPhrase = rule.phrase }
    }
    if bestScore > 0 { return bestPhrase }
    // 没有任何场景线索时，才退回“人物”类命名
    if top.contains(where: { obs in
        let id = obs.identifier.lowercased()
        return characterKeys.contains(where: { id.contains($0) })
    }) { return "少年心事" }
    return "光影一隅"
}

func hueWord(_ hex: String) -> String {
    let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard s.count == 6,
          let r = UInt8(s.prefix(2), radix: 16),
          let g = UInt8(s.dropFirst(2).prefix(2), radix: 16),
          let b = UInt8(s.dropFirst(4).prefix(2), radix: 16) else { return "幽蓝" }
    let maxC = max(r, g, b), minC = min(r, g, b)
    if maxC == minC { return "素白" }
    let d = Double(maxC) - Double(minC)
    var h = 0.0
    if maxC == r { h = 60 * (Double(g) - Double(b)) / d }
    else if maxC == g { h = 60 * (2 + (Double(b) - Double(r)) / d) }
    else { h = 60 * (4 + (Double(r) - Double(g)) / d) }
    if h < 0 { h += 360 }
    for entry in HUE_WORDS where h < entry.limit { return entry.word }
    return "绯红"
}

func uniqueThemeName(_ base: String, hueWord word: String) -> String {
    let existing = existingThemeNames()
    if !existing.contains(base) { return base }
    let withHue = "\(base) · \(word)"
    if !existing.contains(withHue) { return withHue }
    var i = 2
    while existing.contains("\(withHue) \(i)") { i += 1 }
    return "\(withHue) \(i)"
}

// MARK: - 卡片

final class FocusTextField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            window.makeFirstResponder(self)
            self.selectText(nil)
        }
    }
}


final class PencilButton: NSView {
    var onTap: (() -> Void)?

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        PAL.pillBg.withAlphaComponent(0.95).setFill()
        bg.fill()

        let cx = bounds.midX, cy = bounds.midY
        let body = NSBezierPath()
        body.move(to: NSPoint(x: cx - 4.6, y: cy + 4.6))
        body.line(to: NSPoint(x: cx + 3.2, y: cy - 3.2))
        body.lineWidth = 2.6
        PAL.pillText.setStroke()
        body.stroke()

        let tip = NSBezierPath()
        tip.move(to: NSPoint(x: cx - 6.2, y: cy + 6.2))
        tip.line(to: NSPoint(x: cx - 4.2, y: cy + 1.6))
        tip.line(to: NSPoint(x: cx - 1.6, y: cy + 4.2))
        tip.close()
        PAL.pillText.setFill()
        tip.fill()
    }

    override func mouseDown(with event: NSEvent) { onTap?() }
}


final class TrashButton: NSView {
    var onTap: (() -> Void)?

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        NSColor(white: 0.08, alpha: 0.55).setFill()
        bg.fill()

        let red = NSColor(red: 0.98, green: 0.30, blue: 0.32, alpha: 1)
        red.setStroke()
        red.setFill()

        let w = bounds.width, h = bounds.height
        let left = w * 0.27, right = w * 0.73
        let top = h * 0.72, bottom = h * 0.20

        // 桶身
        let body = NSBezierPath()
        body.move(to: NSPoint(x: left + 1.2, y: top))
        body.line(to: NSPoint(x: left + 2.4, y: bottom + 1.4))
        body.curve(to: NSPoint(x: left + 4.4, y: bottom),
                   controlPoint1: NSPoint(x: left + 2.6, y: bottom + 0.4),
                   controlPoint2: NSPoint(x: left + 3.2, y: bottom))
        body.line(to: NSPoint(x: right - 4.4, y: bottom))
        body.curve(to: NSPoint(x: right - 2.4, y: bottom + 1.4),
                   controlPoint1: NSPoint(x: right - 3.2, y: bottom),
                   controlPoint2: NSPoint(x: right - 2.6, y: bottom + 0.4))
        body.line(to: NSPoint(x: right - 1.2, y: top))
        body.lineWidth = 1.6
        body.stroke()

        // 桶盖
        let lid = NSBezierPath()
        lid.move(to: NSPoint(x: w * 0.18, y: top + 1.6))
        lid.line(to: NSPoint(x: w * 0.82, y: top + 1.6))
        lid.lineWidth = 1.8
        lid.stroke()

        // 提手
        let handle = NSBezierPath()
        handle.move(to: NSPoint(x: w * 0.40, y: top + 1.6))
        handle.line(to: NSPoint(x: w * 0.40, y: top + 3.4))
        handle.line(to: NSPoint(x: w * 0.60, y: top + 3.4))
        handle.line(to: NSPoint(x: w * 0.60, y: top + 1.6))
        handle.lineWidth = 1.4
        handle.stroke()

        // 桶内两道竖线
        for dx in [-0.08, 0.08] {
            let line = NSBezierPath()
            line.move(to: NSPoint(x: w * (0.5 + dx), y: top - 2.0))
            line.line(to: NSPoint(x: w * (0.5 + dx), y: bottom + 3.0))
            line.lineWidth = 1.2
            line.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) { onTap?() }
}

final class HeartView: NSView {
    var filled = false { didSet { needsDisplay = true } }
    var onTap: (() -> Void)?

    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width * 0.78
        let h = bounds.height * 0.72
        let cx = bounds.midX
        let bottom = bounds.midY - h * 0.46
        let top = bounds.midY + h * 0.36
        let path = NSBezierPath()
        path.move(to: NSPoint(x: cx, y: bottom))
        path.curve(to: NSPoint(x: cx - w / 2, y: top - h * 0.16),
                   controlPoint1: NSPoint(x: cx - w * 0.20, y: bottom + h * 0.24),
                   controlPoint2: NSPoint(x: cx - w / 2, y: bottom + h * 0.54))
        path.curve(to: NSPoint(x: cx, y: top),
                   controlPoint1: NSPoint(x: cx - w / 2, y: top + h * 0.14),
                   controlPoint2: NSPoint(x: cx - w * 0.22, y: top + h * 0.18))
        path.curve(to: NSPoint(x: cx + w / 2, y: top - h * 0.16),
                   controlPoint1: NSPoint(x: cx + w * 0.22, y: top + h * 0.18),
                   controlPoint2: NSPoint(x: cx + w / 2, y: top + h * 0.14))
        path.curve(to: NSPoint(x: cx, y: bottom),
                   controlPoint1: NSPoint(x: cx + w / 2, y: bottom + h * 0.54),
                   controlPoint2: NSPoint(x: cx + w * 0.20, y: bottom + h * 0.24))
        path.close()
        if filled {
            NSColor(red: 1.0, green: 0.42, blue: 0.58, alpha: 1).setFill()
            path.fill()
            NSColor(white: 1, alpha: 0.55).setStroke()
            path.lineWidth = 1
            path.stroke()
        } else {
            PAL.heartFillBg.setFill()
            path.fill()
            PAL.heartStroke.setStroke()
            path.lineWidth = 1.2
            path.stroke()
        }
    }

    override func mouseDown(with event: NSEvent) { onTap?() }
}

final class CardView: NSView {
    var theme: Theme
    var isMostUsed: Bool
    var isCurrent: Bool
    var onSelect: (() -> Void)?
    var onToggleHeart: (() -> Void)?
    var onRename: (() -> Void)?
    var onRenumber: (() -> Void)?
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?
    private var heartView: HeartView?
    private var pencilView: PencilButton?
    private var trashView: TrashButton?
    private var imageView: NSImageView?
    private var badgeLabel: NSTextField?
    private var nameLabel: NSTextField?
    private var subLabel: NSTextField?

    private var subtitleText: String {
        var s = "用过 \(theme.count) 次"
        if isMostUsed && theme.count > 0 { s += "  ·  ★ 常用" }
        if theme.favorite { s += "  ·  ♥ 收藏" }
        if isCurrent { s += "  ·  当前" }
        return s
    }

    /// 是否已加载图片（用于可视区懒加载）
    var hasImage: Bool { imageView?.image != nil }

    func loadImageIfNeeded() {
        guard imageView?.image == nil else { return }
        imageView?.image = thumbnailImage(for: theme.imagePath, key: theme.id)
    }

    func unloadImage() {
        imageView?.image = nil
    }

    /// 复用卡片：只更新内容，不重建视图
    func update(theme: Theme, isMostUsed: Bool, isCurrent: Bool) {
        self.theme = theme
        self.isMostUsed = isMostUsed
        self.isCurrent = isCurrent
        layer?.backgroundColor = (isCurrent ? PAL.cardCurrent : PAL.card).cgColor
        layer?.borderWidth = isCurrent ? 2 : 1
        layer?.borderColor = (isCurrent ? PAL.borderCurrent : PAL.border).cgColor
        if hasImage { imageView?.image = thumbnailImage(for: theme.imagePath, key: theme.id) }
        badgeLabel?.stringValue = String(format: "#%02d", theme.number)
        nameLabel?.stringValue = theme.name
        subLabel?.stringValue = subtitleText
        heartView?.filled = theme.favorite
        heartView?.isHidden = !theme.favorite
        heartView?.needsDisplay = true
    }

    init(theme: Theme, isMostUsed: Bool, isCurrent: Bool,
         onSelect: @escaping () -> Void,
         onToggleHeart: @escaping () -> Void,
         onRename: @escaping () -> Void,
         onRenumber: @escaping () -> Void,
         onEdit: @escaping () -> Void,
         onDelete: @escaping () -> Void) {
        self.theme = theme
        self.isMostUsed = isMostUsed
        self.isCurrent = isCurrent
        self.onSelect = onSelect
        self.onToggleHeart = onToggleHeart
        self.onRename = onRename
        self.onRenumber = onRenumber
        self.onEdit = onEdit
        self.onDelete = onDelete
        super.init(frame: NSRect(x: 0, y: 0, width: 226, height: 208))
        wantsLayer = true
        layer?.cornerRadius = 14
        layer?.backgroundColor = (isCurrent ? PAL.cardCurrent : PAL.card).cgColor
        layer?.borderWidth = isCurrent ? 2 : 1
        layer?.borderColor = (isCurrent ? PAL.borderCurrent : PAL.border).cgColor

        let iv = NSImageView(frame: NSRect(x: 10, y: 58, width: 206, height: 128))
        iv.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iv)
        imageView = iv

        let heart = HeartView(frame: NSRect(x: 188, y: 62, width: 26, height: 24))
        heart.filled = theme.favorite
        heart.isHidden = !theme.favorite    // 未收藏默认隐藏，悬停才浮现
        heart.onTap = { [weak self] in self?.onToggleHeart?() }
        addSubview(heart)
        heartView = heart

        let badge = NSTextField(labelWithString: String(format: "#%02d", theme.number))
        badge.frame = NSRect(x: 18, y: 172, width: 70, height: 20)
        badge.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .bold)
        badge.textColor = PAL.badge
        addSubview(badge)
        badgeLabel = badge

        let name = NSTextField(labelWithString: theme.name)
        name.frame = NSRect(x: 10, y: 30, width: 174, height: 20)
        name.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        name.textColor = PAL.text
        name.lineBreakMode = .byTruncatingTail
        addSubview(name)
        nameLabel = name

        let subText = subtitleText
        let sub = NSTextField(labelWithString: subText)
        sub.frame = NSRect(x: 10, y: 10, width: 206, height: 16)
        sub.font = NSFont.systemFont(ofSize: 11)
        sub.textColor = PAL.sub
        sub.lineBreakMode = .byTruncatingTail
        addSubview(sub)
        self.subLabel = sub

        let trash = TrashButton(frame: NSRect(x: 186, y: 152, width: 26, height: 26))
        trash.isHidden = ProcessInfo.processInfo.environment["DSH_PENCIL"] != "1"
        trash.toolTip = "删除这张壁纸"
        trash.onTap = { [weak self] in self?.onDelete?() }
        addSubview(trash)
        trashView = trash

        let pencil = PencilButton(frame: NSRect(x: 188, y: 30, width: 20, height: 20))
        pencil.alphaValue = ProcessInfo.processInfo.environment["DSH_PENCIL"] == "1" ? 1 : 0
        pencil.toolTip = "编辑名称与编号"
        pencil.onTap = { [weak self] in self?.onEdit?() }
        addSubview(pencil)
        pencilView = pencil
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) { onSelect?() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        if !theme.favorite { heartView?.isHidden = false; heartView?.alphaValue = 0.45 }
        pencilView?.isHidden = false
        trashView?.isHidden = false
    }

    override func mouseExited(with event: NSEvent) {
        if !theme.favorite { heartView?.isHidden = true }
        pencilView?.isHidden = true
        trashView?.isHidden = ProcessInfo.processInfo.environment["DSH_PENCIL"] != "1"
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let m = NSMenu()
        let r = NSMenuItem(title: "编辑名称与编号…", action: #selector(doRename), keyEquivalent: "")
        r.target = self
        let n = NSMenuItem(title: "修改编号…", action: #selector(doRenumber), keyEquivalent: "")
        n.target = self
        let f = NSMenuItem(title: theme.favorite ? "取消收藏" : "收藏", action: #selector(doHeart), keyEquivalent: "")
        f.target = self
        m.addItem(r); m.addItem(n); m.addItem(NSMenuItem.separator()); m.addItem(f)
        return m
    }

    @objc private func doRename() { onRename?() }
    @objc private func doRenumber() { onRenumber?() }
    @objc private func doHeart() { onToggleHeart?() }
}

// MARK: - 主程序

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var themes: [Theme] = []
    var grid: NSView!
    var scroll: NSScrollView!
    var randomToggle: NSButton!
    var randomPill: PillButton!
    var randomOn = false
    var appearancePopup: NSPopUpButton!
    var blurSlider: NSSlider!
    var blurValueLabel: NSTextField!
    var intensitySlider: NSSlider!
    var intensityValueLabel: NSTextField!
    var intervalPopup: NSPopUpButton!
    var statusLabel: NSTextField!
    var applying = false
    var randomTimer: Timer?
    var lastRandomAt = Date()
    var lastCurrent: String?
    var cardPool: [String: CardView] = [:]

    func loadSettings() {
        let settings = loadUsage()
        uiStyle = UIStyle(rawValue: (settings["uiStyle"] as? String) ?? "system") ?? .system
        blurAmount = (settings["blur"] as? Double) ?? 10
        intensityAmount = (settings["intensity"] as? Double) ?? 50
        applyAppearance()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadSettings()
        normalizeNumbers()
        buildUI()
        seedBundledWallpapers()
        themes = discoverThemes()
        lastCurrent = currentThemeID()
        reloadGrid()
        startRandomTimer()
    }

    func applyAppearance() {
        switch uiStyle {
        case .white:  NSApp.appearance = NSAppearance(named: .aqua)
        case .system: NSApp.appearance = nil
        case .gray, .black: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func buildUI() {
        PAL = resolvedPalette()
        let W: CGFloat = 1000, H: CGFloat = 720
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: W, height: H),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "gpt壁纸"
        window.center()
        window.backgroundColor = PAL.window

        let root = NSView(frame: NSRect(x: 0, y: 0, width: W, height: H))
        root.wantsLayer = true
        root.layer?.backgroundColor = PAL.window.cgColor
        window.contentView = root

        let title = NSTextField(labelWithString: "gpt壁纸")
        title.frame = NSRect(x: 24, y: 668, width: 200, height: 30)
        title.font = NSFont.systemFont(ofSize: 22, weight: .bold)
        title.textColor = PAL.text
        root.addSubview(title)

        let hint = NSTextField(labelWithString: "点任意一张切换 · 右键可改名/改编号 · 爱心收藏")
        hint.frame = NSRect(x: 24, y: 646, width: 560, height: 18)
        hint.font = NSFont.systemFont(ofSize: 12)
        hint.textColor = PAL.hint
        root.addSubview(hint)

        // 配色
        let styleLabel = NSTextField(labelWithString: "配色")
        styleLabel.frame = NSRect(x: 404, y: 671, width: 34, height: 18)
        styleLabel.font = NSFont.systemFont(ofSize: 12)
        styleLabel.textColor = PAL.hint
        root.addSubview(styleLabel)

        let stylePopup = NSPopUpButton(frame: NSRect(x: 440, y: 660, width: 112, height: 28), pullsDown: false)
        for style in UIStyle.ordered { stylePopup.addItem(withTitle: style.label) }
        stylePopup.selectItem(at: UIStyle.ordered.firstIndex(of: uiStyle) ?? 0)
        stylePopup.target = self
        stylePopup.action = #selector(styleChanged(_:))
        root.addSubview(stylePopup)
        appearancePopup = stylePopup

        // 随机更换
        let togglePill = PillButton(title: randomOn ? "随机更换：开" : "随机更换：关", width: 128)
        togglePill.frame.origin = NSPoint(x: 566, y: 659)
        togglePill.onClick = { [weak self] in self?.toggleRandom() }
        randomPill = togglePill
        root.addSubview(togglePill)

        intervalPopup = NSPopUpButton(frame: NSRect(x: 704, y: 660, width: 104, height: 28), pullsDown: false)
        for m in [5, 10, 30, 60, 120] { intervalPopup.addItem(withTitle: "每 \(m) 分钟") }
        intervalPopup.selectItem(at: 2)
        intervalPopup.target = self
        intervalPopup.action = #selector(intervalChanged(_:))
        root.addSubview(intervalPopup)

        let addBtn = PillButton(title: "＋ 添加壁纸", width: 138)
        addBtn.frame.origin = NSPoint(x: 818, y: 659)
        addBtn.onClick = { [weak self] in self?.addWallpapers() }
        root.addSubview(addBtn)

        // 壁纸强度（在 GPT 里的呈现程度）
        let intLabel = NSTextField(labelWithString: "壁纸强度")
        intLabel.frame = NSRect(x: 24, y: 610, width: 64, height: 18)
        intLabel.font = NSFont.systemFont(ofSize: 12)
        intLabel.textColor = PAL.hint
        root.addSubview(intLabel)

        let iSlider = NSSlider(value: intensityAmount, minValue: 0, maxValue: 100,
                               target: self, action: #selector(intensityChanged(_:)))
        iSlider.frame = NSRect(x: 92, y: 604, width: 176, height: 26)
        iSlider.isContinuous = false
        iSlider.numberOfTickMarks = 6
        iSlider.tickMarkPosition = .below
        iSlider.allowsTickMarkValuesOnly = true
        root.addSubview(iSlider)
        intensitySlider = iSlider
        addTickLabels(root: root, slider: iSlider, values: [0, 20, 40, 60, 80, 100])

        let iValue = NSTextField(labelWithString: String(format: "%.0f%%", intensityAmount))
        iValue.frame = NSRect(x: 272, y: 610, width: 52, height: 18)
        iValue.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        iValue.textColor = PAL.sub
        root.addSubview(iValue)
        intensityValueLabel = iValue

        // 面板模糊（毛玻璃，与壁纸强度不同）
        let blurLabel = NSTextField(labelWithString: "面板模糊")
        blurLabel.frame = NSRect(x: 330, y: 610, width: 62, height: 18)
        blurLabel.font = NSFont.systemFont(ofSize: 12)
        blurLabel.textColor = PAL.hint
        root.addSubview(blurLabel)

        let slider = NSSlider(value: blurAmount / 0.3, minValue: 0, maxValue: 100,
                              target: self, action: #selector(blurChanged(_:)))
        slider.frame = NSRect(x: 396, y: 604, width: 176, height: 26)
        slider.isContinuous = false
        slider.numberOfTickMarks = 6
        slider.tickMarkPosition = .below
        slider.allowsTickMarkValuesOnly = true
        root.addSubview(slider)
        blurSlider = slider
        addTickLabels(root: root, slider: slider, values: [0, 20, 40, 60, 80, 100])

        let blurValue = NSTextField(labelWithString: String(format: "%.0f%% · %.0f px", blurAmount / 0.3, blurAmount))
        blurValue.frame = NSRect(x: 578, y: 610, width: 84, height: 18)
        blurValue.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        blurValue.textColor = PAL.sub
        root.addSubview(blurValue)
        blurValueLabel = blurValue

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.frame = NSRect(x: 596, y: 644, width: 380, height: 18)
        statusLabel.alignment = .right
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.textColor = PAL.hint
        root.addSubview(statusLabel)

        scroll = NSScrollView(frame: NSRect(x: 16, y: 54, width: 968, height: 524))
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        grid = FlippedView(frame: NSRect(x: 0, y: 0, width: 950, height: 560))
        grid.wantsLayer = true
        scroll.documentView = grid
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrollDidMove),
                                               name: NSView.boundsDidChangeNotification,
                                               object: scroll.contentView)
        root.addSubview(scroll)

        let versionButton = PillButton(title: "检查更新（v\(appVersion)）", width: 168)
        versionButton.frame.origin = NSPoint(x: 24, y: 14)
        versionButton.onClick = { [weak self] in self?.checkForUpdate() }
        root.addSubview(versionButton)

        let restoreButton = PillButton(title: "不使用壁纸", width: 108)
        restoreButton.frame.origin = NSPoint(x: 202, y: 14)
        restoreButton.onClick = { [weak self] in self?.restoreOriginal() }
        root.addSubview(restoreButton)

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // 窗口布局完成后再挂载可见卡片（此前 bounds 尚未确定）
        DispatchQueue.main.async { [weak self] in self?.updateVisibleImages() }
    }

    func restoreOriginal() {
        let script = (NSHomeDirectory() as NSString)
            .appendingPathComponent(".codex/codex-dream-skin-studio/scripts/restore-dream-skin-macos.sh")
        guard FileManager.default.fileExists(atPath: script) else {
            statusLabel.stringValue = "未找到恢复脚本，请确认 Dream Skin 已安装"
            return
        }
        statusLabel.stringValue = "正在恢复默认外观…"
        DispatchQueue.global().async { [weak self] in
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = [script]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            var ok = false
            do {
                try proc.run()
                proc.waitUntilExit()
                ok = proc.terminationStatus == 0
            } catch {
                ok = false
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.statusLabel.stringValue = ok ? "已恢复默认外观（不再使用壁纸）" : "恢复失败，请稍后重试"
                self.reloadGrid()
            }
        }
    }

    func checkForUpdate() {
        guard let url = URL(string: "https://api.github.com/repos/08meteor/gpt-wallpaper/releases/latest") else { return }
        var request = URLRequest(url: url)
        request.setValue("gpt-wallpaper", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 12
        statusLabel.stringValue = "正在检查更新…"
        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                guard error == nil,
                      let data,
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tag = obj["tag_name"] as? String else {
                    self.statusLabel.stringValue = "检查更新失败，请检查网络后重试"
                    return
                }
                let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                if Self.isNewer(latest, than: appVersion) {
                    self.statusLabel.stringValue = "发现新版本 v\(latest)"
                    let alert = NSAlert()
                    alert.messageText = "发现新版本 v\(latest)"
                    alert.informativeText = "当前版本 v\(appVersion)。是否打开下载页面？"
                    alert.addButton(withTitle: "打开下载页")
                    alert.addButton(withTitle: "稍后")
                    if alert.runModal() == .alertFirstButtonReturn,
                       let page = URL(string: "https://github.com/08meteor/gpt-wallpaper/releases/latest") {
                        NSWorkspace.shared.open(page)
                    }
                } else {
                    self.statusLabel.stringValue = "已是最新版本 v\(appVersion)"
                }
            }
        }.resume()
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    func addTickLabels(root: NSView, slider: NSSlider, values: [Int]) {
        let inset: CGFloat = 8
        let usable = slider.frame.width - inset * 2
        for (i, v) in values.enumerated() {
            let label = NSTextField(labelWithString: "\(v)")
            let x = slider.frame.minX + inset + usable * CGFloat(i) / CGFloat(max(1, values.count - 1))
            label.frame = NSRect(x: x - 10, y: 586, width: 20, height: 12)
            label.alignment = .center
            label.font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular)
            label.textColor = PAL.hint
            root.addSubview(label)
        }
    }

    func rebuildUI() {
        let frame = window.frame
        window.close()
        applyAppearance()
        buildUI()
        window.setFrame(frame, display: true)
        window.makeKeyAndOrderFront(nil)
        reloadGrid()
    }

    @objc func styleChanged(_ sender: NSPopUpButton) {
        let idx = max(0, min(UIStyle.ordered.count - 1, sender.indexOfSelectedItem))
        uiStyle = UIStyle.ordered[idx]
        var usage = loadUsage()
        usage["uiStyle"] = uiStyle.rawValue
        saveUsage(usage)
        rebuildUI()
    }

    @objc func intensityChanged(_ sender: NSSlider) {
        intensityAmount = sender.doubleValue
        intensityValueLabel?.stringValue = String(format: "%.0f%%", intensityAmount)
        var usage = loadUsage()
        usage["intensity"] = intensityAmount
        saveUsage(usage)
        if let id = currentThemeID() { writePref(id, key: "transparency", value: intensityAmount) }
        kickInjector()
        statusLabel.stringValue = "壁纸强度已设为 \(Int(intensityAmount))%"
    }

    @objc func blurChanged(_ sender: NSSlider) {
        let percent = sender.doubleValue
        blurAmount = (percent * 0.3).rounded()
        blurValueLabel?.stringValue = String(format: "%.0f%% · %.0f px", percent, blurAmount)
        var usage = loadUsage()
        usage["blur"] = blurAmount
        saveUsage(usage)
        if let id = currentThemeID() { writePref(id, key: "blur", value: blurAmount) }
        kickInjector()
        statusLabel.stringValue = "面板模糊已设为 \(Int(blurAmount)) px"
    }

    func writePref(_ themeID: String, key: String, value: Double) {
        let path = (stateRoot as NSString).appendingPathComponent("theme-preferences.json")
        var data = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))))
            as? [String: Any] ?? ["schemaVersion": 1, "themes": [String: Any]()]
        if data["schemaVersion"] as? Int != 1 { data["schemaVersion"] = 1 }
        var themes = data["themes"] as? [String: Any] ?? [:]
        var entry = themes[themeID] as? [String: Any] ?? [:]
        entry[key] = value
        themes[themeID] = entry
        data["themes"] = themes
        if let out = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys]) {
            try? out.write(to: URL(fileURLWithPath: path))
        }
    }

    func kickInjector() {
        for label in ["com.openai.codex-dream-skin-studio.injector", "com.dreamskin.keepalive"] {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            p.arguments = ["kickstart", "-k", "gui/\(getuid())/\(label)"]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try? p.run()
        }
    }

    func reloadGrid() {
        var list = discoverThemes()
        // 收藏置顶，其余按编号
        list.sort { a, b in
            if a.favorite != b.favorite { return a.favorite && !b.favorite }
            return a.number < b.number
        }
        themes = list
        let mostUsed = list.max(by: { $0.count < $1.count })
        let mostUsedID = (mostUsed?.count ?? 0) > 0 ? mostUsed?.id : nil
        let current = currentThemeID()
        lastCurrent = current

        let perRow = 4, cardW = 226, cardH = 208, gap = 12, pad = 8
        // 复用已有卡片：只更新内容与位置，避免反复销毁/重建图层
        var existing: [String: CardView] = [:]
        for v in grid.subviews {
            if let c = v as? CardView { existing[c.theme.id] = c }
        }
        for (id, c) in cardPool where existing[id] == nil { existing[id] = c }
        var row = 0, col = 0
        var used = Set<String>()
        for t in list {
            let card: CardView
            if let old = existing[t.id] {
                card = old
                card.update(theme: t, isMostUsed: t.id == mostUsedID, isCurrent: t.id == current)
            } else {
                card = CardView(
                    theme: t,
                    isMostUsed: t.id == mostUsedID,
                    isCurrent: t.id == current,
                    onSelect: { [weak self] in self?.apply(t) },
                    onToggleHeart: { [weak self] in self?.toggleFavorite(t) },
                    onRename: { [weak self] in self?.editTheme(t) },
                    onRenumber: { [weak self] in self?.renumberTheme(t) },
                    onEdit: { [weak self] in self?.editTheme(t) },
                    onDelete: { [weak self] in self?.deleteTheme(t) }
                )
            }
            cardPool[t.id] = card
            used.insert(t.id)
            card.frame.origin = NSPoint(x: pad + col * (cardW + gap),
                                        y: pad + row * (cardH + gap))
            col += 1
            if col == perRow { col = 0; row += 1 }
        }
        for (id, v) in existing where !used.contains(id) {
            v.removeFromSuperview()
            cardPool.removeValue(forKey: id)
        }
        let rows = max(1, (list.count + perRow - 1) / perRow)
        grid.frame = NSRect(x: 0, y: 0, width: 950,
                            height: CGFloat(pad * 2 + rows * cardH + (rows - 1) * gap))
        var cur = ""
        if let c = list.first(where: { $0.id == current }) {
            cur = "当前：#\(String(format: "%02d", c.number)) \(c.name)"
        }
        updateVisibleImages()
        let favCount = list.filter { $0.favorite }.count
        statusLabel.stringValue = "共 \(list.count) 套壁纸"
            + (favCount > 0 ? "　·　收藏 \(favCount)" : "")
            + (cur.isEmpty ? "" : "　·　" + cur)
    }

    /// 只为当前可视区域内的卡片加载缩略图，其余释放，显著降低常驻内存
    func updateVisibleImages() {
        let clip = scroll.contentView.bounds
        // 上下各预留一屏，滚动时不闪烁
        let window = clip.insetBy(dx: 0, dy: -60)
        let cards = Array(cardPool.values)
        for c in cards {
            if c.frame.intersects(window) {
                c.loadImageIfNeeded()
                if c.superview == nil { grid.addSubview(c) }
            } else if c.superview != nil {
                c.removeFromSuperview()
                c.unloadImage()
            }
        }
        for (_, c) in cardPool where c.superview == nil { c.unloadImage() }
    }

    @objc func scrollDidMove(_ note: Notification) {
        updateVisibleImages()
    }

    // MARK: 收藏 / 改名 / 改编号

    func toggleFavorite(_ t: Theme) {
        var usage = loadUsage()
        var favs = Set((usage["favorites"] as? [String]) ?? [])
        if favs.contains(t.id) { favs.remove(t.id) } else { favs.insert(t.id) }
        usage["favorites"] = Array(favs).sorted()
        saveUsage(usage)
        reloadGrid()
    }

    func patchThemeJSON(dir: String, mutate: (inout [String: Any]) -> Void) {
        let path = (dir as NSString).appendingPathComponent("theme.json")
        guard let data = FileManager.default.contents(atPath: path),
              var meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        mutate(&meta)
        if let out = try? JSONSerialization.data(withJSONObject: meta,
                                                 options: [.prettyPrinted, .sortedKeys]) {
            try? out.write(to: URL(fileURLWithPath: path))
        }
    }

    func applyRename(_ id: String, _ newName: String) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let dir = (themesRoot as NSString).appendingPathComponent(id)
        patchThemeJSON(dir: dir) { meta in
            meta["name"] = name
            meta["promoSub"] = name
        }
        if currentThemeID() == id {
            let active = (stateRoot as NSString).appendingPathComponent("theme")
            patchThemeJSON(dir: active) { meta in
                meta["name"] = name
                meta["promoSub"] = name
            }
        }
    }

    func applyNumber(_ id: String, _ n: Int, old: Int) -> String? {
        var usage = loadUsage()
        var numbers = usage["numbers"] as? [String: Int] ?? [:]
        var swappedName: String? = nil
        if n != old, let other = numbers.first(where: { $0.value == n && $0.key != id })?.key {
            numbers[other] = old
            swappedName = themeDisplayName(other)
        }
        numbers[id] = n
        usage["numbers"] = numbers
        saveUsage(usage)
        normalizeNumbers()
        return swappedName
    }

    func themeDisplayName(_ id: String) -> String? {
        let path = ((themesRoot as NSString).appendingPathComponent(id) as NSString)
            .appendingPathComponent("theme.json")
        guard let data = FileManager.default.contents(atPath: path),
              let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return meta["name"] as? String
    }

    func editTheme(_ t: Theme) {
        let alert = NSAlert()
        alert.messageText = "编辑壁纸"
        alert.informativeText = "可以改名称和编号；编号 1–999，冲突会自动互换"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")

        let box = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 78))
        let nameLabel = NSTextField(labelWithString: "名称")
        nameLabel.frame = NSRect(x: 0, y: 54, width: 40, height: 18)
        nameLabel.textColor = .secondaryLabelColor
        let nameField = FocusTextField(frame: NSRect(x: 44, y: 52, width: 276, height: 24))
        nameField.stringValue = t.name
        nameField.isEditable = true
        nameField.usesSingleLineMode = true
        let numLabel = NSTextField(labelWithString: "编号")
        numLabel.frame = NSRect(x: 0, y: 16, width: 40, height: 18)
        numLabel.textColor = .secondaryLabelColor
        let numField = NSTextField(frame: NSRect(x: 44, y: 14, width: 90, height: 24))
        numField.stringValue = String(t.number)
        numField.isEditable = true
        numField.usesSingleLineMode = true
        box.addSubview(nameLabel)
        box.addSubview(nameField)
        box.addSubview(numLabel)
        box.addSubview(numField)
        alert.accessoryView = box
        alert.window.initialFirstResponder = nameField
        alert.layout()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            alert.window.makeFirstResponder(nameField)
            nameField.selectText(nil)
        }
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let newName = nameField.stringValue
        let numText = numField.stringValue.trimmingCharacters(in: .whitespaces)
        var changed = false
        if newName.trimmingCharacters(in: .whitespacesAndNewlines) != t.name {
            applyRename(t.id, newName)
            changed = true
        }
        var swapNote = ""
        if let n = Int(numText), n >= 1, n <= 999, n != t.number {
            if let swapped = applyNumber(t.id, n, old: t.number) {
                swapNote = "（#\(String(format: "%02d", n)) 原属「\(swapped)」，已与其互换）"
            }
            changed = true
        }
        reloadGrid()
        statusLabel.stringValue = changed ? "已保存修改\(swapNote)" : "没有改动"
    }

    func renameTheme(_ t: Theme) {
        guard let input = prompt("重命名壁纸", "给「\(t.name)」起个新名字", t.name) else { return }
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let dir = (themesRoot as NSString).appendingPathComponent(t.id)
        patchThemeJSON(dir: dir) { meta in
            meta["name"] = name
            meta["promoSub"] = name
        }
        if currentThemeID() == t.id {
            let active = (stateRoot as NSString).appendingPathComponent("theme")
            patchThemeJSON(dir: active) { meta in
                meta["name"] = name
                meta["promoSub"] = name
            }
        }
        reloadGrid()
        statusLabel.stringValue = "已重命名为「\(name)」"
    }

    func renumberTheme(_ t: Theme) {
        guard let input = prompt("修改编号", "输入 1–999 之间的新编号", String(t.number)),
              let n = Int(input.trimmingCharacters(in: .whitespaces)), n >= 1, n <= 999 else { return }
        var usage = loadUsage()
        var numbers = usage["numbers"] as? [String: Int] ?? [:]
        if n != t.number, let other = numbers.first(where: { $0.value == n && $0.key != t.id })?.key {
            numbers[other] = t.number
        }
        numbers[t.id] = n
        usage["numbers"] = numbers
        saveUsage(usage)
        reloadGrid()
        statusLabel.stringValue = "编号已改为 #\(String(format: "%02d", n))"
    }

    func deleteThemeFiles(id: String) {
        let dir = (themesRoot as NSString).appendingPathComponent(id)
        try? FileManager.default.removeItem(atPath: dir)

        var usage = loadUsage()
        var nums = usage["numbers"] as? [String: Int] ?? [:]
        nums.removeValue(forKey: id)
        usage["numbers"] = nums
        var counts = usage["counts"] as? [String: Int] ?? [:]
        counts.removeValue(forKey: id)
        usage["counts"] = counts
        if var favs = usage["favorites"] as? [String] {
            favs.removeAll { $0 == id }
            usage["favorites"] = favs
        }
        saveUsage(usage)
        normalizeNumbers()

        let prefPath = (stateRoot as NSString).appendingPathComponent("theme-preferences.json")
        if let data = FileManager.default.contents(atPath: prefPath),
           var prefs = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           var themes = prefs["themes"] as? [String: Any] {
            themes.removeValue(forKey: id)
            prefs["themes"] = themes
            if let out = try? JSONSerialization.data(withJSONObject: prefs, options: [.prettyPrinted, .sortedKeys]) {
                try? out.write(to: URL(fileURLWithPath: prefPath))
            }
        }
    }

    func deleteTheme(_ t: Theme) {
        if currentThemeID() == t.id {
            let warn = NSAlert()
            warn.messageText = "这张壁纸正在使用中"
            warn.informativeText = "请先切换到其他壁纸，再删除「\(t.name)」。"
            warn.addButton(withTitle: "知道了")
            warn.runModal()
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "删除壁纸？"
        alert.informativeText = "「\(t.name)」会从图库移除，磁盘上的图片也会一起删除，无法恢复。"
        alert.addButton(withTitle: "删除")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        deleteThemeFiles(id: t.id)
        reloadGrid()
        statusLabel.stringValue = "已删除「\(t.name)」"
    }

    func prompt(_ title: String, _ message: String, _ value: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")
        let field = FocusTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 26))
        field.stringValue = value
        field.isEditable = true
        field.isSelectable = true
        field.usesSingleLineMode = true
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.layout()
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            alert.window.makeFirstResponder(field)
            field.selectText(nil)
        }
        let resp = alert.runModal()
        return resp == .alertFirstButtonReturn ? field.stringValue : nil
    }

    @objc func addWallpapers() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加的壁纸"
        panel.message = "可以一次选多张图片或视频；视频会自动截取 3 秒做成循环动图"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.png, .jpeg, .webP, .heic, .tiff, .gif, .bmp, .movie, .mpeg4Movie, .quickTimeMovie]
        panel.begin { [weak self] resp in
            guard let self, resp == .OK else { return }
            var added = 0
            for (i, url) in panel.urls.enumerated() {
                if makeTheme(from: url, index: i + 1) != nil { added += 1 }
            }
            self.reloadGrid()
            self.statusLabel.stringValue = added > 0
                ? "已添加 \(added) 张壁纸，点卡片即可切换"
                : "没有添加成功，请确认是有效图片"
        }
    }

    func toggleRandom() {
        let turningOn = !randomOn
        randomOn = turningOn
        randomPill.setTitle(turningOn ? "随机更换：开" : "随机更换：关", accent: turningOn)
        var usage = loadUsage()
        usage["random"] = ["enabled": turningOn, "intervalMinutes": intervalMinutes()]
        saveUsage(usage)
        lastRandomAt = Date()
        statusLabel.stringValue = turningOn
            ? "随机更换已开启，每 \(intervalMinutes()) 分钟切一次"
            : "随机更换已关闭"
    }

    @objc func intervalChanged(_ sender: NSPopUpButton) {
        var usage = loadUsage()
        let enabled = (usage["random"] as? [String: Any])?["enabled"] as? Bool ?? false
        usage["random"] = ["enabled": enabled, "intervalMinutes": intervalMinutes()]
        saveUsage(usage)
        lastRandomAt = Date()
    }

    func intervalMinutes() -> Int {
        [5, 10, 30, 60, 120][max(0, min(4, intervalPopup.indexOfSelectedItem))]
    }

    func startRandomTimer() {
        randomTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self, self.randomOn, !self.applying else { return }
            let elapsed = Date().timeIntervalSince(self.lastRandomAt)
            if elapsed >= Double(self.intervalMinutes()) * 60 {
                self.lastRandomAt = Date()
                self.pickRandom()
            }
        }
    }

    func pickRandom() {
        let others = themes.filter { $0.id != lastCurrent }
        guard let pick = others.randomElement() else { return }
        apply(pick, isRandom: true)
    }

    func apply(_ theme: Theme, isRandom: Bool = false) {
        if applying { return }
        applying = true
        statusLabel.stringValue = "正在应用 #\(String(format: "%02d", theme.number)) \(theme.name)…"
        let script = switchScript
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [script, "--id", theme.id]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            var ok = false
            do { try p.run(); p.waitUntilExit(); ok = p.terminationStatus == 0 } catch { ok = false }
            DispatchQueue.main.async {
                guard let self else { return }
                self.applying = false
                if ok {
                    bumpCount(theme.id)
                    self.writePref(theme.id, key: "blur", value: blurAmount)
                    self.writePref(theme.id, key: "transparency", value: intensityAmount)
                    self.kickInjector()
                    self.reloadGrid()
                    self.statusLabel.stringValue = "已切换：#\(String(format: "%02d", theme.number)) \(theme.name)"
                        + (isRandom ? "（随机）" : "")
                } else {
                    self.statusLabel.stringValue = "切换失败：#\(String(format: "%02d", theme.number)) \(theme.name)"
                }
            }
        }
    }
}

// MARK: - 自检模式

if CommandLine.arguments.contains("--selftest") {
    let themes = discoverThemes()
    print("themes: \(themes.count)")
    for t in themes.prefix(5) {
        print("  #\(t.number) \(t.name) count=\(t.count)")
    }
    print("current: \(currentThemeID() ?? "none")")
    exit(0)
}

if CommandLine.arguments.contains("--seed") {
    let n = seedBundledWallpapers()
    print("seeded \(n)")
    exit(0)
}

if let idx = CommandLine.arguments.firstIndex(of: "--import"),
   idx + 1 < CommandLine.arguments.count {
    let url = URL(fileURLWithPath: CommandLine.arguments[idx + 1])
    var forced: String? = nil
    if let j = CommandLine.arguments.firstIndex(of: "--name"), j + 1 < CommandLine.arguments.count {
        forced = CommandLine.arguments[j + 1]
    }
    if let id = makeTheme(from: url, index: 1, forcedName: forced) { print("created \(id)") }
    else { print("failed") }
    exit(0)
}

if let idx = CommandLine.arguments.firstIndex(of: "--apply"),
   idx + 1 < CommandLine.arguments.count {
    let themeID = CommandLine.arguments[idx + 1]
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/bash")
    p.arguments = [switchScript, "--id", themeID]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    do {
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus == 0 { bumpCount(themeID); print("applied \(themeID)") }
        else { print("failed \(p.terminationStatus)") }
    } catch { print("error \(error)") }
    exit(0)
}

if let idx = CommandLine.arguments.firstIndex(of: "--snapshot"),
   idx + 1 < CommandLine.arguments.count {
    _ = NSApplication.shared
    let d = AppDelegate()
    normalizeNumbers()
    d.loadSettings()
    d.buildUI()
    d.themes = discoverThemes()
    d.reloadGrid()
    d.window.contentView?.layoutSubtreeIfNeeded()
    if let view = d.window.contentView,
       let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: CommandLine.arguments[idx + 1]))
            print("snapshot written")
        }
    }
    exit(0)
}

// MARK: - 无界面调试用

if let i = CommandLine.arguments.firstIndex(of: "--favorite"),
   i + 1 < CommandLine.arguments.count {
    let id = CommandLine.arguments[i + 1]
    var u = loadUsage()
    var f = Set((u["favorites"] as? [String]) ?? [])
    if f.contains(id) { f.remove(id); print("unfavorited \(id)") }
    else { f.insert(id); print("favorited \(id)") }
    u["favorites"] = Array(f).sorted()
    saveUsage(u)
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--set-name"),
   i + 2 < CommandLine.arguments.count {
    let id = CommandLine.arguments[i + 1], name = CommandLine.arguments[i + 2]
    let path = (((themesRoot as NSString).appendingPathComponent(id)) as NSString).appendingPathComponent("theme.json")
    if let data = FileManager.default.contents(atPath: path),
       var meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        meta["name"] = name; meta["promoSub"] = name
        if let out = try? JSONSerialization.data(withJSONObject: meta, options: [.prettyPrinted, .sortedKeys]) {
            try? out.write(to: URL(fileURLWithPath: path))
            print("renamed \(id) -> \(name)")
        }
    }
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--set-number"),
   i + 2 < CommandLine.arguments.count {
    let id = CommandLine.arguments[i + 1]
    guard let n = Int(CommandLine.arguments[i + 2]) else { print("bad number"); exit(1) }
    var u = loadUsage()
    var nums = u["numbers"] as? [String: Int] ?? [:]
    if let other = nums.first(where: { $0.value == n && $0.key != id })?.key,
       let old = nums[id] { nums[other] = old }
    nums[id] = n
    u["numbers"] = nums
    saveUsage(u)
    print("set \(id) -> #\(n)")
    exit(0)
}


if CommandLine.arguments.contains("--fix-numbers") {
    let map = normalizeNumbers()
    print("numbers:", map.count)
    for (id, n) in map.sorted(by: { ($0.value, $0.key) < ($1.value, $1.key) }).prefix(30) {
        print(String(format: "  #%02d  %@", n, id))
    }
    exit(0)
}

if let i = CommandLine.arguments.firstIndex(of: "--delete-theme"),
   i + 1 < CommandLine.arguments.count {
    let id = CommandLine.arguments[i + 1]
    _ = NSApplication.shared
    NSApplication.shared.setActivationPolicy(.accessory)
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    delegate.deleteThemeFiles(id: id)
    print("deleted", id)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.appearance = NSAppearance(named: .darkAqua)
app.run()
