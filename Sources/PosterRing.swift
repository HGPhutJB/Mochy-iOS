import UIKit

/// Kiểu Poster của Mochy (Android): ảnh bìa cắt thành một hình tròn rất lớn quay từ góc trên-trái,
/// thanh tua nằm mỏng trên mép cung tròn; chạm vào thì thanh nở ra ngoài, hiện các vạch và hai mốc thời gian.
enum PosterGeometry {
    /// Tâm 0,13W · 0,06W, bán kính 1,14W trong khung W × 1,22W (CoverRing / PosterPlayerStyle của bản Android).
    static let center = CGPoint(x: 0.13, y: 0.06)
    static let radius: CGFloat = 1.14
    static let aspect: CGFloat = 1.22

    /// Đơn vị dài của poster: bằng bề ngang màn hình, nhưng màn thấp (16:9) thì thu lại theo chiều cao để bìa vẫn nằm trọn
    /// trong vòng tròn và lời không bị cung đè lên (cùng luật `minOf(w, h * 0.48f)` của bản Android cho màn gần vuông).
    static func unit(width w: CGFloat, height h: CGFloat) -> CGFloat {
        return min(w, max(h * 0.5, w * 0.7))
    }

    static func circlePath(width w: CGFloat) -> CGPath {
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

final class PosterRingView: UIView {
    var onScrub: ((Double, Bool) -> Void)?
    private(set) var isDragging = false

    var value: Double = 0 {
        didSet { if !isDragging { updateProgress() } }
    }
    var elapsedText = "0:00" { didSet { elapsedLabel.text = elapsedText } }
    var totalText = "-:--" { didSet { totalLabel.text = totalText } }

    // Sóng âm thời gian thực (CoverRing của Android): các thanh đứng ngoài mép cung, tần thấp ở bên trái.
    private let barsLayer = CAShapeLayer()
    private var barLevels = BarLevels()
    private var spectrum: [Float] = []
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var barsExpand: CGFloat = 0
    var visualizerOn = false { didSet { if oldValue != visualizerOn { updateLink() } } }
    var playing = false { didSet { if oldValue != playing { updateLink() } } }
    private final class LinkProxy {
        weak var owner: PosterRingView?
        @objc func tick(_ l: CADisplayLink) { owner?.tickBars(l) }
    }

    private let host = UIView()
    private let baseLine = CAShapeLayer()
    private let fillLine = CAShapeLayer()
    private let ticks = CAShapeLayer()
    private let playedTicks = CAShapeLayer()
    private let thumb = CAShapeLayer()
    private let lineExtra: CGFloat = -14   // đường thanh mảnh nằm TRONG ảnh bìa, cách mép tròn 14pt (như bản gốc)
    private var tickAngles: [CGFloat] = []
    private var lastPlayedCount = -1
    private let tickCount = 44
    private let elapsedLabel = UILabel()
    private let totalLabel = UILabel()
    private var expanded = false
    private var collapseTimer: Timer?
    private var lastWidth: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = false
        addSubview(host)
        barsLayer.fillColor = UIColor.clear.cgColor
        barsLayer.lineCap = .round
        barsLayer.lineWidth = 5
        barsLayer.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        layer.insertSublayer(barsLayer, at: 0)
        for l in [baseLine, fillLine, ticks, playedTicks] {
            l.fillColor = UIColor.clear.cgColor
            l.lineCap = .round
            host.layer.addSublayer(l)
        }
        baseLine.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
        fillLine.strokeColor = UIColor.white.cgColor
        ticks.strokeColor = UIColor(white: 1, alpha: 0.4).cgColor
        playedTicks.strokeColor = UIColor.white.cgColor
        // Thanh thời lượng là một đường liền ôm sát mép vòng tròn (phần đã phát trắng, phần chưa phát mờ) + chấm tròn ở đầu.
        baseLine.lineCap = .round
        fillLine.lineCap = .round
        setLineWidths(2.5)
        baseLine.strokeColor = UIColor(white: 1, alpha: 0.4).cgColor
        thumb.fillColor = UIColor.white.cgColor
        thumb.path = UIBezierPath(ovalIn: CGRect(x: -5.5, y: -5.5, width: 11, height: 11)).cgPath
        thumb.shadowColor = UIColor.black.cgColor
        thumb.shadowOpacity = 0.35
        thumb.shadowRadius = 3
        thumb.shadowOffset = .zero
        thumb.opacity = 0
        host.layer.addSublayer(thumb)
        for l in [elapsedLabel, totalLabel] {
            l.font = AppFont.font(12, .semibold)
            l.textColor = .white
            l.alpha = 0
            addSubview(l)
        }
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    /// Đơn vị dài của poster (xem `PosterGeometry.unit`); mặc định là bề ngang.
    var unit: CGFloat = 0 { didSet { if abs(oldValue - unit) > 0.5 { lastWidth = 0; setNeedsLayout() } } }
    private var u: CGFloat { return unit > 0 ? unit : bounds.width }
    private var arcs: (start: CGFloat, end: CGFloat) { return PosterGeometry.arcAngles(width: bounds.width, unit: u) }
    private var circleCenter: CGPoint { return CGPoint(x: PosterGeometry.center.x * u, y: PosterGeometry.center.y * u) }
    private var circleRadius: CGFloat { return PosterGeometry.radius * u }

    private func point(at angle: CGFloat, extra: CGFloat = 0) -> CGPoint {
        let r = circleRadius + extra
        return CGPoint(x: circleCenter.x + cos(angle) * r, y: circleCenter.y + sin(angle) * r)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        host.frame = bounds
        guard bounds.width > 0 else { return }
        if abs(lastWidth - bounds.width) > 0.5 { lastWidth = bounds.width; rebuildPaths() }
        let a = arcs
        elapsedLabel.sizeToFit(); totalLabel.sizeToFit()
        let p0 = point(at: a.start, extra: 26), p1 = point(at: a.end, extra: 26)
        elapsedLabel.center = CGPoint(x: max(elapsedLabel.bounds.width / 2 + 12, p0.x), y: min(bounds.height - 12, p0.y))
        totalLabel.center = CGPoint(x: min(bounds.width - totalLabel.bounds.width / 2 - 12, p1.x), y: p1.y)
        updateProgress()
    }

    private func arcPath(from startAngle: CGFloat, to endAngle: CGFloat) -> CGPath {
        // Đi theo chiều giảm góc (từ trái sang phải trên màn hình) = ngược chiều kim đồng hồ.
        return UIBezierPath(arcCenter: circleCenter, radius: circleRadius + lineExtra, startAngle: startAngle, endAngle: endAngle, clockwise: false).cgPath
    }

    private func rebuildPaths() {
        let a = arcs
        baseLine.path = arcPath(from: a.start, to: a.end)
        tickAngles = (0..<tickCount).map { i in a.start + (a.end - a.start) * (CGFloat(i) + 0.5) / CGFloat(tickCount) }
        ticks.path = tickPath(range: 0..<tickCount)
        ticks.lineWidth = 2.2
        playedTicks.lineWidth = 2.2
        lastPlayedCount = -1
    }

    /// Đường vẽ các vạch thước (cao thấp xen kẽ) cho các chỉ số trong `range`.
    private func tickPath(range: Range<Int>) -> CGPath {
        let path = UIBezierPath()
        for i in range where i < tickAngles.count {
            let len: CGFloat = i % 4 == 0 ? 22 : (i % 2 == 0 ? 15 : 11)
            path.move(to: point(at: tickAngles[i], extra: 8))
            path.addLine(to: point(at: tickAngles[i], extra: 8 + len))
        }
        return path.cgPath
    }

    private func setLineWidths(_ w: CGFloat) {
        baseLine.lineWidth = w
        fillLine.lineWidth = w
    }

    private func updateProgress() {
        guard bounds.width > 0 else { return }
        let a = arcs
        let v = CGFloat(min(1, max(0, value)))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLine.path = v > 0.001 ? arcPath(from: a.start, to: a.start + (a.end - a.start) * v) : nil
        thumb.position = point(at: a.start + (a.end - a.start) * v, extra: lineExtra)
        let played = Int((v * CGFloat(tickCount)).rounded(.down))
        if played != lastPlayedCount {
            lastPlayedCount = played
            playedTicks.path = tickPath(range: 0..<played)
        }
        CATransaction.commit()
    }

    // MARK: - Sóng âm

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { link?.invalidate(); link = nil } else { DispatchQueue.main.async { [weak self] in self?.updateLink() } }
    }

    private func updateLink() {
        let need = visualizerOn && window != nil && (playing || !barLevels.settled)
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
            barLevels = BarLevels()
            barsLayer.path = nil
        }
    }

    private func tickBars(_ l: CADisplayLink) {
        guard bounds.width > 0, visualizerOn else { return }
        let dt = lastFrame == 0 ? 0.016 : Float(min(max(l.timestamp - lastFrame, 0.001), 0.1))
        lastFrame = l.timestamp
        // Vị trí thanh tua mở ra thì đẩy các thanh ra xa hơn (gap 13 → 47 trong bản Android).
        barsExpand += ((expanded ? 1 : 0) - barsExpand) * CGFloat(1 - exp(-dt / 0.12))
        let r = circleRadius
        // Các thanh phủ gần hết mép cung đang hiện trên màn hình (từ 14pt tới 10pt cách hai mép).
        let c = circleCenter
        let start = acos(min(0.999, max(-0.999, (14 - c.x) / r)))
        let end = acos(min(0.999, max(-0.999, (bounds.width - 10 - c.x) / r)))
        let span = abs(start - end)
        let count = min(max(Int(r * span / 21), 12), 40)
        barLevels.resize(count)
        var heard = false
        if playing, SpectrumHub.shared.read(into: &spectrum, count: count) {
            heard = true
            barLevels.targets = spectrum
        }
        if !heard { barLevels.silence() }
        barLevels.ease(dt: dt)
        let path = UIBezierPath()
        let gap: CGFloat = 28 + 12 * barsExpand
        for i in 0..<count {
            let t = count == 1 ? 0 : CGFloat(i) / CGFloat(count - 1)
            let a = start + (end - start) * t
            let level = CGFloat(barLevels.shown[i])
            let taper = 0.65 + 0.35 * min(t, 0.3) / 0.3     // đầu trái nằm trên chỗ bắt đầu lời: thanh thấp hơn chút
            let len = 4 + (26 - 4) * level * taper
            let dir = CGPoint(x: cos(a), y: sin(a))
            // Sóng âm nằm bên trong ảnh bìa, dưới đường thanh thời lượng, đi từ mép vào tâm.
            let inner = CGPoint(x: c.x + dir.x * (r - gap), y: c.y + dir.y * (r - gap))
            path.move(to: inner)
            path.addLine(to: CGPoint(x: inner.x - dir.x * len, y: inner.y - dir.y * len))
        }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        barsLayer.frame = bounds
        barsLayer.path = path.cgPath
        barsLayer.strokeColor = UIColor(white: 1, alpha: 0.55 * (1 - 0.5 * barsExpand)).cgColor
        CATransaction.commit()
        if !playing && barLevels.settled { l.invalidate(); link = nil }
    }

    // MARK: - Mở rộng / thu gọn

    func peek(for seconds: TimeInterval) {
        setExpanded(true)
        collapseTimer?.invalidate()
        collapseTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self = self, !self.isDragging else { return }
            self.setExpanded(false)
        }
    }

    private func setExpanded(_ on: Bool) {
        guard expanded != on, bounds.width > 0 else { return }
        expanded = on
        let scale = (circleRadius + (on ? 12 : 0)) / circleRadius
        let c = circleCenter
        // Phóng quanh tâm hình tròn để thanh "dịch ra ngoài mép" như bản Android.
        var t = CGAffineTransform.identity
        t = t.translatedBy(x: c.x, y: c.y).scaledBy(x: scale, y: scale).translatedBy(x: -c.x, y: -c.y)
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
            self.host.transform = on ? t : .identity
            self.elapsedLabel.alpha = on ? 1 : 0
            self.totalLabel.alpha = on ? 1 : 0
        }, completion: nil)
        let w = CABasicAnimation(keyPath: "lineWidth")
        w.toValue = on ? 3.2 : 2.2
        w.duration = 0.25
        w.fromValue = on ? 2.5 : 3.5
        w.toValue = on ? 3.5 : 2.5
        setLineWidths(on ? 3.5 : 2.5)
        baseLine.add(w, forKey: "w"); fillLine.add(w, forKey: "w")
        let o = CABasicAnimation(keyPath: "opacity")
        o.duration = 0.25
        o.fromValue = on ? 0 : 1
        o.toValue = on ? 1 : 0
        thumb.opacity = on ? 1 : 0
        thumb.add(o, forKey: "o")
    }

    // MARK: - Chạm / kéo

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Chỉ nhận chạm gần cung tròn (28pt), phần còn lại của màn hình để cho các nút khác.
        let d = hypot(point.x - circleCenter.x, point.y - circleCenter.y)
        let a = arcs
        let ang = atan2(point.y - circleCenter.y, point.x - circleCenter.x)
        return abs(d - (circleRadius + 20 + (expanded ? 12 : 0))) < 30 && ang >= a.end - 0.04 && ang <= a.start + 0.04
    }

    private func fraction(at p: CGPoint) -> Double {
        let a = arcs
        let ang = atan2(p.y - circleCenter.y, p.x - circleCenter.x)
        let t = (a.start - ang) / (a.start - a.end)
        return Double(min(1, max(0, t)))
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
            isDragging = true
            collapseTimer?.invalidate()
            setExpanded(true)
            Haptics.tap()
            fallthrough
        case .changed:
            isDragging = true
            let a = arcs
            CATransaction.begin(); CATransaction.setDisableActions(true)
            fillLine.path = arcPath(from: a.start, to: a.start + (a.end - a.start) * CGFloat(v))
            thumb.position = point(at: a.start + (a.end - a.start) * CGFloat(v), extra: lineExtra)
            let played = Int((CGFloat(v) * CGFloat(tickCount)).rounded(.down))
            if played != lastPlayedCount { lastPlayedCount = played; playedTicks.path = tickPath(range: 0..<played) }
            CATransaction.commit()
            onScrub?(v, false)
        default:
            isDragging = false
            value = v
            onScrub?(v, true)
            peek(for: 1.4)
        }
    }
}
