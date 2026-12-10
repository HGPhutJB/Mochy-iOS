import UIKit

// Bộ thành phần dùng chung của kiểu "Mochy Android" (đợt 2), dựng lại từ mochy-music (GPL-3.0):
// SmoothCornerShape (ô vuông bo siêu elip), Press3D (nghiêng 3D khi chạm), RoundedHighlight (nền sáng 12% khi bấm hàng).

// MARK: - SmoothCornerShape

enum SmoothCorner {
    /// Hình chữ nhật mà mỗi góc là 1/4 siêu elip (số mũ 4 như bản Android; 2 là cung tròn thường).
    static func path(in rect: CGRect, radius: CGFloat, exponent: CGFloat = 4) -> UIBezierPath {
        let r = min(radius, min(rect.width, rect.height) / 2)
        guard r > 0 else { return UIBezierPath(rect: rect) }
        let steps = 12
        let power = Double(2 / exponent)
        func along(_ t: Double) -> CGFloat { return r * CGFloat(pow(abs(cos(t)), power)) }
        func across(_ t: Double) -> CGFloat { return r * CGFloat(pow(abs(sin(t)), power)) }
        let w = rect.width, h = rect.height, ox = rect.minX, oy = rect.minY
        let path = UIBezierPath()
        path.move(to: CGPoint(x: ox + r, y: oy))
        path.addLine(to: CGPoint(x: ox + w - r, y: oy))
        for i in 1...steps {   // trên phải
            let t = Double.pi / 2 * Double(i) / Double(steps)
            path.addLine(to: CGPoint(x: ox + w - r + across(t), y: oy + r - along(t)))
        }
        path.addLine(to: CGPoint(x: ox + w, y: oy + h - r))
        for i in 1...steps {   // dưới phải
            let t = Double.pi / 2 * Double(i) / Double(steps)
            path.addLine(to: CGPoint(x: ox + w - r + along(t), y: oy + h - r + across(t)))
        }
        path.addLine(to: CGPoint(x: ox + r, y: oy + h))
        for i in 1...steps {   // dưới trái
            let t = Double.pi / 2 * Double(i) / Double(steps)
            path.addLine(to: CGPoint(x: ox + r - across(t), y: oy + h - r + along(t)))
        }
        path.addLine(to: CGPoint(x: ox, y: oy + r))
        for i in 1...steps {   // trên trái
            let t = Double.pi / 2 * Double(i) / Double(steps)
            path.addLine(to: CGPoint(x: ox + r - along(t), y: oy + r - across(t)))
        }
        path.close()
        return path
    }
}

extension UIView {
    /// Bo góc kiểu Android (siêu elip) bằng mặt nạ ở kiểu Android, bo tròn thường ở các kiểu khác. Gọi trong layoutSubviews.
    func applyCorner(_ radius: CGFloat) {
        if UIStyle.android {
            layer.cornerRadius = 0
            let mask = (layer.mask as? CAShapeLayer) ?? CAShapeLayer()
            mask.frame = bounds
            mask.path = SmoothCorner.path(in: bounds, radius: radius).cgPath
            layer.mask = mask
        } else {
            if layer.mask is CAShapeLayer { layer.mask = nil }
            layer.cornerRadius = radius
        }
    }
}

// MARK: - Press3D

/// Chạm vào thẻ/nút thì thu 0,97 và nghiêng tối đa 7° về phía ngón tay, lò xo không nảy (độ cứng 420) như `press3D` của bản Android.
/// Chỉ hoạt động ở kiểu Android. Không chặn các cử chỉ khác của view.
final class Press3D: NSObject, UIGestureRecognizerDelegate {
    private weak var view: UIView?
    private let maxTilt: CGFloat
    private let pressedScale: CGFloat

    @discardableResult
    static func attach(to view: UIView, maxTilt: CGFloat = 7, pressedScale: CGFloat = 0.97) -> Press3D {
        let helper = Press3D(view: view, maxTilt: maxTilt, pressedScale: pressedScale)
        objc_setAssociatedObject(view, &Press3D.key, helper, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return helper
    }

    private static var key: UInt8 = 0

    private init(view: UIView, maxTilt: CGFloat, pressedScale: CGFloat) {
        self.view = view
        self.maxTilt = maxTilt
        self.pressedScale = pressedScale
        super.init()
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
        press.minimumPressDuration = 0
        press.cancelsTouchesInView = false
        press.delaysTouchesBegan = false
        press.allowableMovement = 10_000
        press.delegate = self
        view.addGestureRecognizer(press)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { return true }

    @objc private func handle(_ g: UILongPressGestureRecognizer) {
        guard UIStyle.android, let view = view, !UIAccessibility.isReduceMotionEnabled else { return }
        switch g.state {
        case .began:
            let size = view.bounds.size
            guard size.width > 0, size.height > 0 else { return }
            let p = g.location(in: view)
            let nx = max(-1, min(1, p.x / size.width * 2 - 1))
            let ny = max(-1, min(1, p.y / size.height * 2 - 1))
            var t = CATransform3DIdentity
            t.m34 = -1 / (size.width * 3)
            t = CATransform3DRotate(t, -ny * maxTilt * .pi / 180, 1, 0, 0)
            t = CATransform3DRotate(t, nx * maxTilt * .pi / 180, 0, 1, 0)
            t = CATransform3DScale(t, pressedScale, pressedScale, 1)
            spring(view) { view.layer.transform = t }
        case .ended, .cancelled, .failed:
            spring(view) { view.layer.transform = CATransform3DIdentity }
        default:
            break
        }
    }

    private func spring(_ view: UIView, _ changes: @escaping () -> Void) {
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState], animations: changes, completion: nil)
    }
}

// MARK: - RoundedHighlight

/// Nền sáng trắng 12% bo góc hiện dần sau hàng đang bấm (thay cho nền chọn chữ nhật), như `RoundedHighlight` của bản Android.
final class AndroidSelectionView: UIView {
    private let box = UIView()

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        box.backgroundColor = Theme.isDark ? UIColor(white: 1, alpha: 0.12) : UIColor(white: 0, alpha: 0.08)
        addSubview(box)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func layoutSubviews() {
        super.layoutSubviews()
        box.frame = bounds.insetBy(dx: 8, dy: 2)
        box.applyCorner(16)
    }
}

// MARK: - Chữ có giãn (letterSpacing của bản Android tính theo em)

extension Theme {
    /// Chuỗi có giãn chữ `em` × cỡ chữ (âm = chữ sát lại), như `letterSpacing = (-0.06).em` của Compose.
    static func tracked(_ text: String, font: UIFont, em: CGFloat, color: UIColor) -> NSAttributedString {
        return NSAttributedString(string: text, attributes: [.font: font, .kern: em * font.pointSize, .foregroundColor: color])
    }
}

// MARK: - RevealOnAppear

/// Mục xuất hiện lần đầu thì mờ dần + trượt lên 20pt trong 0,52 s (đường cong 0,2 / 0 / 0 / 1), mỗi khóa chỉ chạy một lần như `revealOnAppear` của bản Android.
enum AndroidReveal {
    private static var seen = Set<String>()
    private static var burstStart: CFTimeInterval = 0
    private static var burstCount = 0

    static func run(_ view: UIView, key: String, delay: TimeInterval? = nil) {
        guard UIStyle.android, !UIAccessibility.isReduceMotionEnabled, !seen.contains(key) else { return }
        seen.insert(key)
        // Các mục xuất hiện cùng lúc nối đuôi nhau, mỗi mục chậm 60 ms (tối đa 6 bậc).
        var wait = delay ?? 0
        if delay == nil {
            let now = CACurrentMediaTime()
            if now - burstStart > 0.12 { burstStart = now; burstCount = 0 }
            wait = Double(min(burstCount, 6)) * 0.06
            burstCount += 1
        }
        view.alpha = 0
        view.transform = CGAffineTransform(translationX: 0, y: 20)
        let timing = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.2, y: 0), controlPoint2: CGPoint(x: 0, y: 1))
        let animator = UIViewPropertyAnimator(duration: 0.52, timingParameters: timing)
        animator.addAnimations {
            view.alpha = 1
            view.transform = .identity
        }
        animator.startAnimation(afterDelay: wait)
    }

    static func reset() { seen.removeAll() }
}
