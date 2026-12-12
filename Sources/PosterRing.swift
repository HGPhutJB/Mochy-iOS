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
    static func arcAngles() -> (start: CGFloat, end: CGFloat) {
        let right = acos((1 - center.x) / radius)      // chạm mép phải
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

    private let host = UIView()
    private let baseLine = CAShapeLayer()
    private let fillLine = CAShapeLayer()
    private let ticks = CAShapeLayer()
    private let playedTicks = CAShapeLayer()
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
        for l in [baseLine, fillLine, ticks, playedTicks] {
            l.fillColor = UIColor.clear.cgColor
            l.lineCap = .round
            host.layer.addSublayer(l)
        }
        baseLine.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
        fillLine.strokeColor = UIColor.white.cgColor
        ticks.strokeColor = UIColor(white: 1, alpha: 0.4).cgColor
        playedTicks.strokeColor = UIColor.white.cgColor
        // Kiểu Poster gốc: không vẽ đường cung, chỉ có thước vạch bên ngoài mép tròn (vạch đã hát trắng, chưa hát mờ).
        baseLine.opacity = 0
        fillLine.opacity = 0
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
        let a = PosterGeometry.arcAngles()
        elapsedLabel.sizeToFit(); totalLabel.sizeToFit()
        let p0 = point(at: a.start, extra: 26), p1 = point(at: a.end, extra: 26)
        elapsedLabel.center = CGPoint(x: max(elapsedLabel.bounds.width / 2 + 12, p0.x), y: min(bounds.height - 12, p0.y))
        totalLabel.center = CGPoint(x: min(bounds.width - totalLabel.bounds.width / 2 - 12, p1.x), y: p1.y)
        updateProgress()
    }

    private func arcPath(from startAngle: CGFloat, to endAngle: CGFloat) -> CGPath {
        // Đi theo chiều giảm góc (từ trái sang phải trên màn hình) = ngược chiều kim đồng hồ.
        return UIBezierPath(arcCenter: circleCenter, radius: circleRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false).cgPath
    }

    private func rebuildPaths() {
        let a = PosterGeometry.arcAngles()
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
        let a = PosterGeometry.arcAngles()
        let v = CGFloat(min(1, max(0, value)))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fillLine.path = v > 0.001 ? arcPath(from: a.start, to: a.start + (a.end - a.start) * v) : nil
        let played = Int((v * CGFloat(tickCount)).rounded(.down))
        if played != lastPlayedCount {
            lastPlayedCount = played
            playedTicks.path = tickPath(range: 0..<played)
        }
        CATransaction.commit()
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
        ticks.lineWidth = on ? 3.2 : 2.2
        playedTicks.lineWidth = on ? 3.2 : 2.2
        ticks.add(w, forKey: "w"); playedTicks.add(w, forKey: "w")
    }

    // MARK: - Chạm / kéo

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Chỉ nhận chạm gần cung tròn (28pt), phần còn lại của màn hình để cho các nút khác.
        let d = hypot(point.x - circleCenter.x, point.y - circleCenter.y)
        let a = PosterGeometry.arcAngles()
        let ang = atan2(point.y - circleCenter.y, point.x - circleCenter.x)
        return abs(d - (circleRadius + 20 + (expanded ? 12 : 0))) < 30 && ang >= a.end - 0.04 && ang <= a.start + 0.04
    }

    private func fraction(at p: CGPoint) -> Double {
        let a = PosterGeometry.arcAngles()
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
            let a = PosterGeometry.arcAngles()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            fillLine.path = arcPath(from: a.start, to: a.start + (a.end - a.start) * CGFloat(v))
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
