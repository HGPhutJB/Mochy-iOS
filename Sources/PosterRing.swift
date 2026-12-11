import UIKit

/// Kiểu Poster của Mochy (Android): ảnh bìa cắt thành một hình tròn rất lớn quay từ góc trên-trái,
/// thanh tua nằm mỏng trên mép cung tròn; chạm vào thì thanh nở ra ngoài, hiện các vạch và hai mốc thời gian.
enum PosterGeometry {
    /// Tâm 0,13W · 0,06W, bán kính 1,14W trong khung W × 1,22W (CoverRing / PosterPlayerStyle của bản Android).
    static let center = CGPoint(x: 0.13, y: 0.06)
    static let radius: CGFloat = 1.14
    static let aspect: CGFloat = 1.22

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
        for l in [baseLine, fillLine, ticks] {
            l.fillColor = UIColor.clear.cgColor
            l.lineCap = .round
            host.layer.addSublayer(l)
        }
        baseLine.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
        fillLine.strokeColor = UIColor.white.cgColor
        ticks.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        ticks.opacity = 0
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

    private var circleCenter: CGPoint { return CGPoint(x: PosterGeometry.center.x * bounds.width, y: PosterGeometry.center.y * bounds.width) }
    private var circleRadius: CGFloat { return PosterGeometry.radius * bounds.width }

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
        let tickPath = UIBezierPath()
        let count = 36
        for i in 0...count {
            let t = CGFloat(i) / CGFloat(count)
            let ang = a.start + (a.end - a.start) * t
            let len: CGFloat = i % 6 == 0 ? 16 : 10
            tickPath.move(to: point(at: ang, extra: 6))
            tickPath.addLine(to: point(at: ang, extra: 6 + len))
        }
        ticks.path = tickPath.cgPath
        setLineWidths(expanded ? 4 : 2)
        ticks.lineWidth = 2.5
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
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = ticks.presentation()?.opacity ?? ticks.opacity
        fade.toValue = on ? 1 : 0
        fade.duration = 0.25
        ticks.opacity = on ? 1 : 0
        ticks.add(fade, forKey: "fade")
        let w = CABasicAnimation(keyPath: "lineWidth")
        w.toValue = on ? 4 : 2
        w.duration = 0.25
        baseLine.lineWidth = on ? 4 : 2
        fillLine.lineWidth = on ? 4 : 2
        baseLine.add(w, forKey: "w"); fillLine.add(w, forKey: "w")
    }

    // MARK: - Chạm / kéo

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Chỉ nhận chạm gần cung tròn (28pt), phần còn lại của màn hình để cho các nút khác.
        let d = hypot(point.x - circleCenter.x, point.y - circleCenter.y)
        let a = PosterGeometry.arcAngles()
        let ang = atan2(point.y - circleCenter.y, point.x - circleCenter.x)
        return abs(d - (circleRadius + (expanded ? 12 : 0))) < 28 && ang >= a.end - 0.04 && ang <= a.start + 0.04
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
