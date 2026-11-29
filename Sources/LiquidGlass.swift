import UIKit
import Metal
import QuartzCore

extension Notification.Name {
    /// Công tắc Liquid Glass đổi (do người dùng, chế độ tiết kiệm pin hoặc tự hạ cấp).
    static let liquidGlassChanged = Notification.Name("mochy.liquidGlassChanged")
}

/// Liquid Glass thật cho iOS 12: khúc xạ + tán sắc + highlight chạy trên GPU bằng Metal.
/// Một lần chụp nền dùng chung cho mọi khối kính; không có Metal / chế độ tiết kiệm pin / máy quá chậm thì
/// `isEnabled` = false và mọi nơi tự quay về kính mờ cũ.
enum LiquidGlass {
    private static let key = "mochy.liquidGlass"

    /// Người dùng bật (mặc định bật).
    static var userEnabled: Bool {
        get { return UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            degraded = false
            NotificationCenter.default.post(name: .liquidGlassChanged, object: nil)
        }
    }

    /// Máy chụp nền quá chậm: tự tắt trong phiên này.
    fileprivate(set) static var degraded = false

    static var isEnabled: Bool {
        return userEnabled && !degraded && !Mat.active && !ProcessInfo.processInfo.isLowPowerModeEnabled
            && LiquidGlassEngine.shared.isAvailable
    }

    static func degrade() {
        guard !degraded else { return }
        degraded = true
        NotificationCenter.default.post(name: .liquidGlassChanged, object: nil)
    }
}

/// Mọi thành viên là Float để bố cục khớp `LGUniforms` trong LiquidGlass.metal.
private struct LGUniforms {
    var sizeX: Float = 0, sizeY: Float = 0
    var originX: Float = 0, originY: Float = 0
    var scaleX: Float = 1, scaleY: Float = 1
    var screenX: Float = 1, screenY: Float = 1
    var radius: Float = 0
    var dark: Float = 1
    var tintR: Float = 0, tintG: Float = 0, tintB: Float = 0, tintA: Float = 0
    var ior: Float = 1.5
    var bezel: Float = 10
    var dispersion: Float = 0.06
    var specular: Float = 0.25
    var mip: Float = 2
    var press: Float = 0
    var saturation: Float = 1.15
    var refraction: Float = 0.8
}

/// Khối kính lỏng: một CAMetalLayer do `LiquidGlassEngine` vẽ.
final class LiquidGlassView: UIView {
    override class var layerClass: AnyClass { return CAMetalLayer.self }
    var metalLayer: CAMetalLayer { return layer as! CAMetalLayer }

    /// View chứa chữ/icon nằm đè lên kính: bị ẩn tạm lúc chụp nền để chữ không in bóng xuống dưới kính.
    weak var hostView: UIView?

    /// Bo góc (pt); mặc định viên thuốc (nửa chiều cao).
    var cornerRadius: CGFloat? { didSet { markDirty() } }
    var light = false { didSet { markDirty() } }
    /// Màu phủ (nút nổi bật); nil = trắng/đen nhạt theo sáng/tối.
    var tintColor2: UIColor? { didSet { markDirty() } }
    var bezel: CGFloat? { didSet { markDirty() } }
    var strength: Float = 0.8 { didSet { markDirty() } }
    var blurPoints: Float = 7 { didSet { markDirty() } }

    fileprivate var lastRect = CGRect.null
    fileprivate var dirty = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        isOpaque = false
        let l = metalLayer
        l.pixelFormat = .bgra8Unorm
        l.framebufferOnly = true
        l.isOpaque = false
        l.contentsScale = min(UIScreen.main.scale, 2)
        l.device = LiquidGlassEngine.shared.device
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func markDirty() { dirty = true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { LiquidGlassEngine.shared.register(self) } else { LiquidGlassEngine.shared.unregister(self) }
        markDirty()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = metalLayer.contentsScale
        let size = CGSize(width: max(bounds.width * s, 1), height: max(bounds.height * s, 1))
        if metalLayer.drawableSize != size { metalLayer.drawableSize = size }
        markDirty()
    }

    fileprivate var effectiveRadius: CGFloat { return cornerRadius ?? bounds.height / 2 }
    fileprivate var effectiveBezel: CGFloat { return bezel ?? min(12, max(5, min(bounds.width, bounds.height) * 0.3)) }
}

final class LiquidGlassEngine {
    static let shared = LiquidGlassEngine()

    let device: MTLDevice?
    private var queue: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    private var sampler: MTLSamplerState?
    var isAvailable: Bool { return pipeline != nil }

    private let hosts = NSHashTable<LiquidGlassView>.weakObjects()
    private var link: CADisplayLink?

    // Ảnh nền chụp từ cây layer của cửa sổ (1 lần cho mọi khối kính), hai texture luân phiên để GPU không đọc dở.
    private var textures: [MTLTexture] = []
    private var texIndex = 0
    private var bitmap: UnsafeMutableRawPointer?
    private var ctx: CGContext?
    private var bitmapSize = (w: 0, h: 0)
    private var pxPerPt: CGFloat = 1
    private var lastCapture: CFTimeInterval = 0
    private var activeUntil: CFTimeInterval = 0
    private var lastHash: UInt64 = 0
    private var bgChanged = true
    private var costEMA: Double = 0
    private var slowFrames = 0

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        device = dev
        guard let d = dev, let q = d.makeCommandQueue() else { return }
        queue = q
        guard let lib = LiquidGlassEngine.loadLibrary(d),
              let vf = lib.makeFunction(name: "lg_vertex"), let ff = lib.makeFunction(name: "lg_fragment") else { return }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = vf
        desc.fragmentFunction = ff
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try? d.makeRenderPipelineState(descriptor: desc)
        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge
        sampler = d.makeSamplerState(descriptor: sd)
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(settingsChanged), name: .liquidGlassChanged, object: nil)
        nc.addObserver(self, selector: #selector(settingsChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        nc.addObserver(self, selector: #selector(lowMemory), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    /// Ưu tiên thư viện đã biên dịch lúc build (kiểm lỗi ở CI), không có thì biên dịch từ mã nguồn kèm theo.
    private static func loadLibrary(_ d: MTLDevice) -> MTLLibrary? {
        if let path = Bundle.main.path(forResource: "LiquidGlass", ofType: "metallib"), let lib = try? d.makeLibrary(filepath: path) { return lib }
        if let path = Bundle.main.path(forResource: "LiquidGlass", ofType: "metal"),
           let src = try? String(contentsOfFile: path, encoding: .utf8), let lib = try? d.makeLibrary(source: src, options: nil) { return lib }
        return nil
    }

    @objc private func settingsChanged() {
        for h in hosts.allObjects { h.markDirty() }
        updateLink()
    }

    @objc private func lowMemory() {
        textures.removeAll()
    }

    // MARK: Đăng ký

    func register(_ v: LiquidGlassView) {
        hosts.add(v)
        bgChanged = true
        updateLink()
    }

    func unregister(_ v: LiquidGlassView) {
        hosts.remove(v)
        updateLink()
    }

    private func updateLink() {
        let need = LiquidGlass.isEnabled && hosts.count > 0
        if need && link == nil {
            let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        } else if !need, let l = link {
            l.invalidate()
            link = nil
        }
    }

    // MARK: Vòng lặp

    private func isVisible(_ v: UIView) -> Bool {
        guard v.window != nil, v.bounds.width > 1, v.bounds.height > 1 else { return false }
        var cur: UIView? = v
        while let c = cur {
            if c.isHidden || c.alpha < 0.01 { return false }
            cur = c.superview
        }
        return true
    }

    @objc private func tick(_ l: CADisplayLink) {
        guard LiquidGlass.isEnabled, let queue = queue, let pipeline = pipeline else { return }
        let visible = hosts.allObjects.filter { isVisible($0) }
        guard let window = visible.first?.window else { return }
        let now = CACurrentMediaTime()

        // Chụp nền: 30 khung/giây khi nền đang đổi, ~12 khung/giây khi đứng yên (chỉ để phát hiện thay đổi).
        let interval = now < activeUntil ? 1.0 / 30.0 : 1.0 / 12.0
        let anyDirty = visible.contains { $0.dirty }
        var captured = false
        if now - lastCapture >= interval || (anyDirty && now - lastCapture >= 1.0 / 40.0) {
            lastCapture = now
            capture(window: window, hosts: visible)
            captured = true
            if bgChanged { activeUntil = now + 0.7 }
        }

        // Tính độ rộng/cao chụp có thể đổi (xoay màn hình) nên texture được kiểm trong capture().
        guard !textures.isEmpty else { return }

        // Vẽ lại khi nền mới, hoặc kính đổi vị trí/trạng thái.
        var rects: [(LiquidGlassView, CGRect)] = []
        var needDraw = captured && bgChanged
        for v in visible {
            let pl = v.layer.presentation() ?? v.layer
            let r = pl.convert(pl.bounds, to: window.layer)
            rects.append((v, r))
            if v.dirty || r != v.lastRect { needDraw = true }
        }
        guard needDraw, let cb = queue.makeCommandBuffer() else { return }

        if captured && bgChanged, let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: textures[texIndex])
            blit.endEncoding()
        }
        let tex = textures[texIndex]
        let screen = window.bounds.size
        let maxMip = Float(max(tex.mipmapLevelCount - 1, 0))

        for (v, r) in rects {
            v.lastRect = r
            v.dirty = false
            guard let drawable = v.metalLayer.nextDrawable() else { v.dirty = true; continue }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = drawable.texture
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
            pass.colorAttachments[0].storeAction = .store
            guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { continue }
            var u = uniforms(for: v, rect: r, screen: screen, maxMip: maxMip)
            enc.setRenderPipelineState(pipeline)
            enc.setFragmentBytes(&u, length: MemoryLayout<LGUniforms>.stride, index: 0)
            enc.setFragmentTexture(tex, index: 0)
            enc.setFragmentSamplerState(sampler, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
            cb.present(drawable)
        }
        cb.commit()
    }

    private func uniforms(for v: LiquidGlassView, rect r: CGRect, screen: CGSize, maxMip: Float) -> LGUniforms {
        var u = LGUniforms()
        let b = v.bounds
        u.sizeX = Float(b.width); u.sizeY = Float(b.height)
        u.originX = Float(r.minX); u.originY = Float(r.minY)
        u.scaleX = b.width > 0 ? Float(r.width / b.width) : 1
        u.scaleY = b.height > 0 ? Float(r.height / b.height) : 1
        u.screenX = Float(screen.width); u.screenY = Float(screen.height)
        u.radius = Float(v.effectiveRadius)
        u.dark = v.light ? 0 : 1
        var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
        if let c = v.tintColor2, c.getRed(&tr, green: &tg, blue: &tb, alpha: &ta) {
            u.tintR = Float(tr); u.tintG = Float(tg); u.tintB = Float(tb); u.tintA = Float(min(ta, 0.7))
        } else if v.light {
            u.tintR = 1; u.tintG = 1; u.tintB = 1; u.tintA = 0.26
        } else {
            u.tintR = 0.04; u.tintG = 0.04; u.tintB = 0.06; u.tintA = 0.26
        }
        u.bezel = Float(v.effectiveBezel)
        u.refraction = v.strength
        u.ior = 1.5
        u.dispersion = 0.07
        u.specular = v.light ? 0.30 : 0.26
        u.saturation = 1.18
        // Mức mip tương ứng độ mờ (điểm ảnh chụp = pt * pxPerPt).
        let px = max(v.blurPoints * Float(pxPerPt), 1)
        u.mip = min(max(log2(px) , 0), maxMip)
        let grow = Float(max(u.scaleX, u.scaleY)) - 1
        u.press = min(max(grow / 0.12, 0), 1)
        return u
    }

    // MARK: Chụp nền

    private func capture(window: UIWindow, hosts visible: [LiquidGlassView]) {
        let start = CACurrentMediaTime()
        let size = window.bounds.size
        let w = max(Int((size.width * pxPerPt).rounded()), 8), h = max(Int((size.height * pxPerPt).rounded()), 8)
        if w != bitmapSize.w || h != bitmapSize.h || ctx == nil || textures.count != 2 { rebuild(w, h) }
        guard let ctx = ctx, let bitmap = bitmap, let dev = device else { return }

        // Ẩn các khối kính (cả chữ/icon phía trên) để nền chụp được sạch.
        var restore: [(CALayer, Bool)] = []
        for v in visible {
            let host = v.hostView ?? v
            restore.append((host.layer, host.layer.isHidden))
            host.layer.isHidden = true
        }
        ctx.saveGState()
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: pxPerPt, y: -pxPerPt)
        window.layer.render(in: ctx)
        ctx.restoreGState()
        for (l, was) in restore { l.isHidden = was }

        // Băm thưa để biết nền có đổi không.
        let count = w * h
        let words = bitmap.bindMemory(to: UInt32.self, capacity: count)
        var hash: UInt64 = 1469598103934665603
        var i = 0
        while i < count { hash = (hash ^ UInt64(words[i])) &* 1099511628211; i += 53 }
        bgChanged = hash != lastHash
        lastHash = hash
        if bgChanged {
            texIndex = (texIndex + 1) % 2
            textures[texIndex].replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bitmap, bytesPerRow: w * 4)
        }
        _ = dev

        // Tự điều chỉnh: chụp chậm thì giảm độ phân giải, vẫn chậm thì tắt hiệu ứng trong phiên.
        let ms = (CACurrentMediaTime() - start) * 1000
        costEMA = costEMA == 0 ? ms : costEMA * 0.9 + ms * 0.1
        if costEMA > 12, pxPerPt > 0.55 { pxPerPt = 0.55; costEMA = 0; bitmapSize = (0, 0); bgChanged = true }
        else if costEMA > 20 { slowFrames += 1; if slowFrames > 90 { LiquidGlass.degrade() } }
        else { slowFrames = 0 }
    }

    private func rebuild(_ w: Int, _ h: Int) {
        guard let dev = device else { return }
        bitmapSize = (w, h)
        if let b = bitmap { free(b) }
        bitmap = calloc(w * h, 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ctx = CGContext(data: bitmap, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info)
        ctx?.interpolationQuality = .low
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: true)
        td.usage = .shaderRead
        textures = (0..<2).compactMap { _ in dev.makeTexture(descriptor: td) }
        texIndex = 0
        lastHash = 0
        bgChanged = true
    }
}
