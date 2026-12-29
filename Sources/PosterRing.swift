import UIKit
import AVFoundation

/// Kiểu Poster của Mochy (Android): ảnh bìa cắt thành một hình tròn rất lớn quay từ góc trên-trái,
/// thanh tua nằm mỏng trên mép cung tròn; chạm vào thì thanh nở ra ngoài, hiện các vạch và hai mốc thời gian.
enum PosterGeometry {
    /// Tâm 0,13W · 0,06W, bán kính 1,14W trong khung W × 1,22W (CoverRing / PosterPlayerStyle của bản Android).
    static let center = CGPoint(x: 0.13, y: 0.06)
    static let radius: CGFloat = 1.14
    static let aspect: CGFloat = 1.22
    /// Thanh sóng âm bắt đầu cách mép cung `barGap` (lúc thanh thời lượng thu lại) và dài tối đa `barMaxLength`;
    /// lời của Poster nằm dưới `bandReach` này để không chạm thanh.
    static let barGap: CGFloat = 13
    static let barMaxLength: CGFloat = 42
    static var bandReach: CGFloat { return barGap + barMaxLength }

    /// Đơn vị dài của poster: bằng bề ngang màn hình, nhưng màn thấp (16:9) thì thu lại theo chiều cao để bìa vẫn nằm trọn
    /// trong vòng tròn và lời không bị cung đè lên (cùng luật `minOf(w, h * 0.48f)` của bản Android cho màn gần vuông).
    static func unit(width w: CGFloat, height h: CGFloat) -> CGFloat {
        if isPadPortrait(CGSize(width: w, height: h)) { return (w * 0.651).rounded() }
        return min(w, max(h * 0.5, w * 0.7))
    }

    /// iPad dọc: cung tròn theo bản demo đã chốt (tâm 120 · 40, bán kính ≈760, đáy ≈800 trên khung 1024×1366).
    static func isPadPortrait(_ size: CGSize) -> Bool {
        return size.height > size.width && PadLayout.isActive(size)
    }

    /// Tâm cung (theo đơn vị poster) cho khung `size`; iPad dọc lùi sang phải một chút như bản demo.
    static func centerPoint(for size: CGSize) -> CGPoint {
        return isPadPortrait(size) ? CGPoint(x: 0.18, y: center.y) : center
    }

    static func circlePath(width w: CGFloat, center: CGPoint = PosterGeometry.center) -> CGPath {
        let c = CGPoint(x: center.x * w, y: center.y * w)
        return UIBezierPath(arcCenter: c, radius: radius * w, startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath
    }

    /// Góc (radian, đo từ trục x, chiều kim đồng hồ trong hệ toạ độ màn hình) của hai điểm cung cắt mép phải và mép trái.
    static func arcAngles(width: CGFloat = 0, unit: CGFloat = 0) -> (start: CGFloat, end: CGFloat) {
        // Mép phải màn hình nằm ở w/u đơn vị (bằng 1 khi unit = w); màn 16:9 thì u < w nên cung phải đi tiếp tới sát mép.
        let edge: CGFloat = (width > 0 && unit > 0) ? width / unit : 1
        let right = acos(min(0.999, (edge - center.x) / radius))      // chạm mép phải
        let left = acos((0 - center.x) / radius)       // chạm mép trái
        return (left, right)                           // đi từ trái (góc lớn) sang phải (góc nhỏ)
    }
}

/// Vòng thời lượng + sóng âm quanh bìa tròn của Poster, theo đúng `CoverRing.kt` của Mochy Android:
/// - Thanh thời lượng là MỘT cung: lúc nghỉ nằm mỏng, mờ ngay trong bìa (cách mép 15pt, dày 3); khi nở (3 giây đầu bài hoặc khi chạm)
///   nó dịch ra ngoài mép 22pt, dày 7, sáng hẳn, hai số thời gian xoay theo cung nằm ở hai đầu.
/// - Sóng âm đứng ngoài mép, bass ở bên trái → giọng/nhạc cụ ở giữa → hi-hat bên phải, bị đẩy ra xa hơn khi thanh nở (khoảng cách 13 → 47pt).
///   Ba vùng khác nhau về độ sáng, độ nhạy và nhịp nảy (xem `BarDynamics`). Không có thước vạch.
final class PosterRingView: UIView {
    var onScrub: ((Double, Bool) -> Void)?
    private(set) var isDragging = false

    var value: Double = 0 {
        didSet { if abs(oldValue - value) > 0.0005 { renderBar() } }
    }
    var elapsedText = "0:00" { didSet { if oldValue != elapsedText { elapsedLabel.text = elapsedText; renderBar() } } }
    var totalText = "-:--" { didSet { if oldValue != totalText { totalLabel.text = totalText; renderBar() } } }
    var visualizerOn = false { didSet { if oldValue != visualizerOn { updateLink() } } }
    var playing = false { didSet { if oldValue != playing { updateLink() } } }

    private final class LinkProxy {
        weak var owner: PosterRingView?
        @objc func tick(_ l: CADisplayLink) { owner?.step(l) }
    }

    /// Ba lớp sóng âm: bass (sáng nhất), giọng/nhạc cụ, hi-hat — cùng nét 5pt như bản cũ, mỗi vùng một độ sáng và nhịp nảy riêng.
    private let zoneLayers = [CAShapeLayer(), CAShapeLayer(), CAShapeLayer()]
    private let baseLayer = CAShapeLayer()
    private let fillLayer = CAShapeLayer()
    private let elapsedLabel = UILabel()
    private let totalLabel = UILabel()
    private let knob = CALayer()   // núm tròn ở vị trí đang phát (chỉ iPad, theo bản demo)
    private var dyn = BarDynamics()
    private var analysis = SpectrumFrame()
    private var latency: Double = 0            // độ trễ loa + người dùng chỉnh (giây), cập nhật ~2 lần/giây
    private var latencyStamp: CFTimeInterval = 0
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var e: CGFloat = 0            // 0 = thanh mỏng trong bìa, 1 = thanh nở ngoài mép
    private var ev: CGFloat = 0           // vận tốc của lò xo
    private var target: CGFloat = 0
    private var held = false
    private var collapseTimer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        for l in zoneLayers + [baseLayer, fillLayer] {
            l.fillColor = UIColor.clear.cgColor
            l.lineCap = .round
            layer.addSublayer(l)
        }
        for l in zoneLayers { l.lineWidth = 5 }      // nét 5pt như bản cũ; ba vùng khác nhau ở độ sáng và nhịp nảy, không ở độ dày
        knob.bounds = CGRect(x: 0, y: 0, width: 22, height: 22)
        knob.cornerRadius = 11
        knob.backgroundColor = UIColor.white.cgColor
        knob.isHidden = true
        layer.addSublayer(knob)
        for l in [elapsedLabel, totalLabel] {
            l.font = AppFont.font(12, .semibold)
            l.textColor = .white
            l.alpha = 0
            addSubview(l)
        }
        elapsedLabel.text = elapsedText   // bài mới ở 0:00 thì chữ vẫn có sẵn (trên iPad số hiện ngay, không đợi nhịp đổi đầu tiên)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    /// Đơn vị dài của poster (xem `PosterGeometry.unit`); mặc định là bề ngang.
    var unit: CGFloat = 0 { didSet { if abs(oldValue - unit) > 0.5 { setNeedsLayout() } } }
    private var u: CGFloat { return unit > 0 ? unit : bounds.width }
    /// iPad dọc: thanh thời lượng dày, luôn hiện số và có núm (bản demo); iPhone giữ kiểu thanh mỏng ẩn trong bìa.
    private var pad: Bool { return PosterGeometry.isPadPortrait(bounds.size) }
    private var c: CGPoint {
        let k = PosterGeometry.centerPoint(for: bounds.size)
        return CGPoint(x: k.x * u, y: k.y * u)
    }
    private var R: CGFloat { return PosterGeometry.radius * u }

    // MARK: Hình học (RingGeometry của bản Android)

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { return a + (b - a) * t }
    private func barRadius(_ e: CGFloat) -> CGFloat { return R + lerp(-15, 22, e) }
    /// Góc (rad, 0 = phải, π/2 = xuống) nơi đường tròn bán kính r cắt x ở nửa dưới.
    private func angleAtX(_ x: CGFloat, _ r: CGFloat) -> CGFloat {
        let dx = min(max(x - c.x, -r * 0.999), r * 0.999)
        return atan2(sqrt(r * r - dx * dx), dx)
    }
    private func span(_ r: CGFloat, from: CGFloat, to: CGFloat) -> (CGFloat, CGFloat) {
        return (angleAtX(from, r), angleAtX(bounds.width - to, r))
    }
    private func barEnds(_ e: CGFloat) -> (CGFloat, CGFloat) {
        // iPad: đầu trái chừa chỗ cho số thời gian đã phát (bản demo bắt đầu ở x≈81).
        if pad { return span(barRadius(e), from: lerp(81, 96, e), to: lerp(26, 52, e)) }
        return span(barRadius(e), from: lerp(26, 64, e), to: lerp(26, 52, e))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0 else { return }
        for l in zoneLayers { l.frame = bounds }
        for l in [elapsedLabel, totalLabel] { l.font = pad ? AppFont.font(16, .bold) : AppFont.font(12, .semibold) }
        renderBar()
    }

    // MARK: Vẽ thanh thời lượng + hai số

    private func renderBar() {
        guard bounds.width > 0 else { return }
        let r = barRadius(e)
        let (start, end) = barEnds(e)
        let stroke = pad ? lerp(8, 10, e) : lerp(3, 7, e)
        let ink = pad ? 1 : lerp(0.3, 1, e)
        let v = CGFloat(min(1, max(0, value)))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        baseLayer.path = UIBezierPath(arcCenter: c, radius: r, startAngle: start, endAngle: end, clockwise: false).cgPath
        baseLayer.lineWidth = stroke
        baseLayer.strokeColor = UIColor(white: 1, alpha: (pad ? 0.36 : 0.38) * ink).cgColor
        let played = max(v, 0.0005)
        fillLayer.path = UIBezierPath(arcCenter: c, radius: r, startAngle: start, endAngle: start + (end - start) * played, clockwise: false).cgPath
        fillLayer.lineWidth = stroke
        fillLayer.strokeColor = UIColor(white: 1, alpha: (pad ? 1 : 0.96) * ink).cgColor
        knob.isHidden = !pad
        if pad {
            let a = start + (end - start) * v
            knob.position = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            let k: CGFloat = isDragging ? 1.3 : 1
            knob.transform = CATransform3DMakeScale(k, k, 1)
        }
        CATransaction.commit()
        // hai số thời gian: chỉ hiện khi thanh đã nở (e > 0,3), xoay theo cung, luôn đứng thẳng chiều đọc (iPad: luôn hiện)
        let shown = pad ? 1 : min(1, max(0, (e - 0.3) / 0.7))
        let hasTotal = totalText != "-:--"
        place(elapsedLabel, at: start, outward: 1, r: r, shown: shown)
        place(totalLabel, at: end, outward: -1, r: r, shown: hasTotal ? shown : 0)
    }

    private func place(_ label: UILabel, at angle: CGFloat, outward: CGFloat, r: CGFloat, shown: CGFloat) {
        label.alpha = shown
        guard shown > 0.001 else { return }
        label.sizeToFit()
        // iPad: đầu phải của cung nằm sát điểm xa nhất (gần như thẳng đứng) nên tổng thời gian đứng ngang ngay trên đầu thanh như bản demo.
        if pad && outward < 0 && abs(angle) < 0.35 {
            label.center = CGPoint(x: c.x + cos(angle) * r, y: c.y + sin(angle) * r - label.bounds.height / 2 - 12)
            label.transform = .identity
            return
        }
        // iPad: chừa thêm cho núm tròn khi mới bắt đầu bài.
        let gapPx = label.bounds.width / 2 + (pad ? 16 : 8) + 10 * (1 - shown)
        let a = angle + outward * gapPx / r
        let at = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
        var turn = a - .pi / 2
        while turn > .pi / 2 { turn -= .pi }
        while turn < -.pi / 2 { turn += .pi }
        let s = 0.86 + 0.14 * shown
        label.center = at
        label.transform = CGAffineTransform(rotationAngle: turn).scaledBy(x: s, y: s)
    }

    // MARK: Khung hình: lò xo mở/thu + sóng âm

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { link?.invalidate(); link = nil } else { DispatchQueue.main.async { [weak self] in self?.updateLink() } }
    }

    private var springSettled: Bool { return abs(e - target) < 0.002 && abs(ev) < 0.01 }

    private func updateLink() {
        let need = window != nil && ((visualizerOn && (playing || !dyn.settled)) || !springSettled)
        if need, link == nil {
            let proxy = LinkProxy(); proxy.owner = self
            let l = CADisplayLink(target: proxy, selector: #selector(LinkProxy.tick(_:)))
            l.add(to: .main, forMode: .common)
            link = l
            lastFrame = 0
        } else if !need, let l = link {
            l.invalidate(); link = nil
        }
        if !visualizerOn {
            dyn = BarDynamics()
            for l in zoneLayers { l.path = nil }
        }
    }

    private func step(_ l: CADisplayLink) {
        guard bounds.width > 0 else { return }
        let dt = lastFrame == 0 ? 0.016 : min(max(l.timestamp - lastFrame, 0.001), 0.05)
        lastFrame = l.timestamp
        if !springSettled {
            // mở: lò xo độ cứng 340, tắt dần 0,7; thu: độ cứng 170, tắt dần 0,9 (Android ExpandSpring / CollapseSpring)
            let opening = target > e
            let k: CGFloat = opening ? 340 : 170
            let z: CGFloat = opening ? 0.7 : 0.9
            let steps = max(1, Int(ceil(dt / 0.004)))
            let h = CGFloat(dt) / CGFloat(steps)
            for _ in 0..<steps {
                let a = k * (target - e) - 2 * z * sqrt(k) * ev
                ev += a * h
                e += ev * h
            }
            if springSettled { e = target; ev = 0 }
            renderBar()
        }
        if visualizerOn { renderBars(dt: Float(dt)) }
        updateLink()
    }

    /// Thời điểm (giây, theo bài) của âm đang vang ra loa: vị trí phát trừ độ trễ thiết bị phát (loa/Bluetooth) và độ căn nhịp người dùng chỉnh.
    private func audibleTime() -> Double? {
        let now = CACurrentMediaTime()
        if now - latencyStamp > 0.5 {
            latencyStamp = now
            let hardware = min(0.5, max(0, AVAudioSession.sharedInstance().outputLatency))
            latency = hardware + Double(AppSettings.visualizerDelayMs) / 1000
        }
        let t = PlayerEngine.shared.livePosition
        return t.isFinite ? t - latency : nil
    }

    private func renderBars(dt: Float) {
        let r = R
        let (start, end) = span(r, from: 14, to: 10)
        let spanRad = abs(start - end)
        let count = min(max(Int(r * spanRad / 21), 12), 40)       // cách nhau ~21pt, 12–40 thanh: số thanh và khoảng cách như bản cũ
        dyn.resize(count, sampleRate: SpectrumHub.shared.sampleRate)
        var heard = false
        if playing, SpectrumHub.shared.read(into: &analysis, count: count, at: audibleTime(), fallbackDelay: latency) {
            heard = true
            dyn.update(analysis, dt: dt)
        }
        if !heard { dyn.silence(dt: dt) }
        let gap = PosterGeometry.barGap + 34 * e
        let maxLen = PosterGeometry.barMaxLength * (1 - 0.45 * e)     // thanh nở ra xa hơn thì thanh sóng ngắn lại để không đè lời
        let zoneLength: [CGFloat] = [1, 0.95, 0.86]                   // hi-hat ngắn hơn bass một chút
        let paths = [UIBezierPath(), UIBezierPath(), UIBezierPath()]
        for i in 0..<count {
            let t = count == 1 ? 0 : CGFloat(i) / CGFloat(count - 1)
            let a = start + (end - start) * t
            let zone = dyn.zone(of: i)
            let level = CGFloat(dyn.level(i))
            let len = 4 + (maxLen * zoneLength[zone] - 4) * level
            let dir = CGPoint(x: cos(a), y: sin(a))
            let inner = CGPoint(x: c.x + dir.x * (r + gap), y: c.y + dir.y * (r + gap))
            paths[zone].move(to: inner)
            paths[zone].addLine(to: CGPoint(x: inner.x + dir.x * len, y: inner.y + dir.y * len))
        }
        let calm = 1 - 0.5 * e
        let baseAlpha: [CGFloat] = [0.60, 0.54, 0.48]
        let pulse = dyn.pulse
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for z in 0..<3 {
            zoneLayers[z].path = paths[z].cgPath
            // Mỗi nhịp của vùng làm cả vùng sáng lên một chút: nhìn thấy được nhịp ngay cả khi các thanh đã cao.
            let alpha = min(1, baseAlpha[z] + CGFloat(pulse[z]) * 0.28) * calm
            zoneLayers[z].strokeColor = UIColor(white: 1, alpha: alpha).cgColor
        }
        CATransaction.commit()
    }

    // MARK: Nở / thu

    /// Nở ra rồi tự thu sau `seconds` giây trừ khi đang bị giữ (Android: peek).
    func peek(for seconds: TimeInterval) {
        collapseTimer?.invalidate()
        setTarget(1)
        collapseTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self = self, !self.held else { return }
            self.setTarget(0)
        }
    }

    private func setTarget(_ t: CGFloat) {
        target = t
        updateLink()
    }

    // MARK: Chạm / kéo (Android: onBand, grab, letGo)

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let d = hypot(point.x - c.x, point.y - c.y)
        if d < R - 46 || d > R + 60 { return false }
        let (start, end) = barEnds(0)
        let ang = atan2(point.y - c.y, point.x - c.x)
        return ang >= min(start, end) - 0.07 && ang <= max(start, end) + 0.07
    }

    private func fraction(at p: CGPoint) -> Double {
        let (start, end) = barEnds(1)
        let ang = atan2(p.y - c.y, p.x - c.x)
        return Double(min(1, max(0, (ang - start) / (end - start))))
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        let v = fraction(at: g.location(in: self))
        value = v
        onScrub?(v, true)
        peek(for: 1.4)
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        let v = fraction(at: g.location(in: self))
        switch g.state {
        case .began:
            isDragging = true; held = true
            collapseTimer?.invalidate()
            setTarget(1)
            Haptics.tap()
            fallthrough
        case .changed:
            isDragging = true
            value = v
            onScrub?(v, false)
        default:
            isDragging = false; held = false
            value = v
            onScrub?(v, true)
            peek(for: 1.4)
        }
    }
}
