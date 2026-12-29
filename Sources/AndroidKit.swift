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

// MARK: - Thẻ thư viện (LibraryCategoryCard)

/// Một thẻ danh mục: cao 78, bo 16, nền #121214; tên 15 đậm, số lượng 34 đậm màu phụ, hai bìa xếp chồng nghiêng ở góc dưới phải.
final class LibraryCategoryCardView: UIControl {
    private let titleLabel = UILabel()
    private let countLabel = UILabel()
    private let back = UIImageView()
    private let front = UIImageView()
    private let glyph = UIImageView()
    private var urls: [URL] = []
    private let large: Bool   // iPad: cao 160, chữ 17 / 40, hai bìa 56 và 60
    private let frontShadow = UIView()

    init(title: String, count: Int, covers: [URL], glyphIcon: UIImage?, tint: UIColor, round: Bool = false, large: Bool = false) {
        self.large = large
        super.init(frame: .zero)
        backgroundColor = Theme.isDark ? UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1) : UIColor(white: 0.941, alpha: 1)
        clipsToBounds = true
        titleLabel.attributedText = Theme.tracked(title, font: Theme.bold(large ? 17 : 15), em: -0.03, color: Theme.primaryText)
        countLabel.attributedText = Theme.tracked(String(count), font: large ? Theme.heavy(40) : Theme.bold(34), em: -0.03, color: Theme.secondaryText)
        let tileColor = Theme.isDark ? UIColor(red: 0.110, green: 0.110, blue: 0.122, alpha: 1) : UIColor(white: 0.88, alpha: 1)
        if large {
            frontShadow.isUserInteractionEnabled = false
            frontShadow.layer.shadowColor = UIColor.black.cgColor
            frontShadow.layer.shadowOpacity = 0.5
            frontShadow.layer.shadowRadius = 7
            frontShadow.layer.shadowOffset = CGSize(width: -6, height: 4)
        }
        for v in [back, front] {
            v.contentMode = .scaleAspectFill
            v.clipsToBounds = true
            v.backgroundColor = tileColor
            v.isUserInteractionEnabled = false
            addSubview(v)
        }
        if large { insertSubview(frontShadow, belowSubview: front) }
        back.alpha = large ? 1 : 0.55
        glyph.contentMode = .scaleAspectFit
        glyph.tintColor = tint
        glyph.image = glyphIcon?.withRenderingMode(.alwaysTemplate)
        addSubview(glyph)
        addSubview(titleLabel)
        addSubview(countLabel)
        addGlassBorder(.smooth(UIStyle.radius(large ? 18 : 16)))
        urls = covers
        for (i, url) in covers.prefix(2).enumerated() {
            ImageLoader.shared.load(url) { [weak self] image in
                guard let self = self else { return }
                (i == 0 ? self.front : self.back).image = image
            }
        }
        back.isHidden = covers.count < 2
        front.isHidden = covers.isEmpty
        frontShadow.isHidden = covers.isEmpty
        glyph.isHidden = !covers.isEmpty
        self.round = round
        if UIStyle.android { Press3D.attach(to: self) }
        addTarget(self, action: #selector(touchDown), for: .touchDown)
    }

    private var round = false

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    @objc private func touchDown() { Haptics.tap() }

    /// Bố cục iPad theo demo: tên + số ở góc trên trái, hai bìa nghiêng thò ra góc dưới phải 8 / 10pt.
    private func layoutLarge() {
        applyCorner(UIStyle.radius(18))
        titleLabel.frame = CGRect(x: 18, y: 16, width: max(0, bounds.width - 36), height: 22)
        countLabel.frame = CGRect(x: 18, y: 42, width: bounds.width * 0.6, height: 48)
        let origin = CGPoint(x: bounds.width + 8 - 96, y: bounds.height + 10 - 76)
        for v in [front, back, frontShadow] { v.transform = .identity }
        back.frame = CGRect(x: origin.x + 4, y: origin.y + 16, width: 56, height: 56)
        front.frame = CGRect(x: origin.x + 34, y: origin.y + 6, width: 60, height: 60)
        frontShadow.frame = front.frame
        frontShadow.layer.shadowPath = UIBezierPath(roundedRect: frontShadow.bounds, cornerRadius: round ? 30 : 10).cgPath
        back.layer.cornerRadius = round ? 28 : 10
        front.layer.cornerRadius = round ? 30 : 10
        let turn = CGAffineTransform(rotationAngle: round ? 0 : 9 * .pi / 180)
        front.transform = turn
        frontShadow.transform = turn
        back.transform = CGAffineTransform(rotationAngle: round ? 0 : -12 * .pi / 180)
        glyph.frame = CGRect(x: bounds.width - 18 - 44, y: bounds.height - 18 - 44, width: 44, height: 44)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if large {
            layoutLarge()
            return
        }
        applyCorner(UIStyle.radius(16))
        titleLabel.frame = CGRect(x: 14, y: 11, width: bounds.width - 26, height: 18)
        countLabel.frame = CGRect(x: 14, y: 29, width: bounds.width * 0.5, height: 38)
        let tile: CGFloat = 46
        // Hai bìa chồng nhau (sau mờ 55%, nghiêng -9°; trước nghiêng 7°), thò ra ngoài góc dưới phải 10 / 12pt.
        let rightEdge = bounds.width + 10
        let top = bounds.height + 12 - tile
        for v in [front, back] { v.transform = .identity }
        front.frame = CGRect(x: rightEdge - tile, y: top, width: tile, height: tile)
        back.frame = CGRect(x: rightEdge - tile * 1.55, y: top, width: tile, height: tile)
        let corner = round ? tile / 2 : tile * 0.22
        front.layer.cornerRadius = corner
        back.layer.cornerRadius = corner
        front.transform = CGAffineTransform(rotationAngle: round ? 0 : 7 * .pi / 180)
        back.transform = CGAffineTransform(rotationAngle: round ? 0 : -9 * .pi / 180)
        glyph.frame = CGRect(x: bounds.width - 14 - 30, y: bounds.height - 12 - 30, width: 30, height: 30)
    }
}

/// Hàng chứa lưới 2×2 thẻ danh mục của trang Thư viện.
final class LibraryCardGridCell: UITableViewCell {
    static let reuseId = "LibraryCardGridCell"
    static let rowHeight: CGFloat = 78 * 2 + 10 + 12
    private var cards: [LibraryCategoryCardView] = []
    var onTap: ((Int) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func configure(cards new: [LibraryCategoryCardView]) {
        cards.forEach { $0.removeFromSuperview() }
        cards = new
        for (i, card) in cards.enumerated() {
            card.tag = i
            card.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            contentView.addSubview(card)
        }
        setNeedsLayout()
    }

    @objc private func tapped(_ sender: UIControl) { onTap?(sender.tag) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset: CGFloat = 24, gap: CGFloat = 10
        let w = (contentView.bounds.width - inset * 2 - gap) / 2
        for (i, card) in cards.enumerated() {
            let col = CGFloat(i % 2), row = CGFloat(i / 2)
            card.frame = CGRect(x: inset + col * (w + gap), y: 6 + row * (78 + gap), width: w, height: 78)
        }
    }
}

// MARK: - Giữ nút trước/sau để đổi tốc độ (HoldSpeed của bản Android)

/// Giữ nút "bài trước" thì phát 0,5×, giữ nút "bài sau" thì phát 2×; nhả tay là về tốc độ cũ. Huy hiệu "0,5×"/"2×" bật lên phía trên nút.
final class HoldSpeedGesture: NSObject {
    private let factor: Float
    private let badge = UILabel()
    private weak var button: UIView?
    private static var key: UInt8 = 0

    static func attach(to view: UIView, factor: Float, text: String) {
        let g = HoldSpeedGesture(view: view, factor: factor, text: text)
        objc_setAssociatedObject(view, &HoldSpeedGesture.key, g, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    private init(view: UIView, factor: Float, text: String) {
        self.factor = factor
        self.button = view
        super.init()
        badge.text = text
        badge.font = AppFont.font(13, .bold)
        badge.textColor = .black
        badge.textAlignment = .center
        badge.backgroundColor = .white
        badge.clipsToBounds = true
        badge.alpha = 0
        badge.isUserInteractionEnabled = false
        let press = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
        press.minimumPressDuration = 0.4
        view.addGestureRecognizer(press)
    }

    @objc private func handle(_ g: UILongPressGestureRecognizer) {
        guard let button = button else { return }
        switch g.state {
        case .began:
            PlayerEngine.shared.setHoldRate(factor)
            Haptics.tap()
            if let host = button.superview {
                badge.sizeToFit()
                let w = max(badge.bounds.width + 20, 40), h: CGFloat = 24
                badge.frame = CGRect(x: button.frame.midX - w / 2, y: button.frame.minY - h + 4, width: w, height: h)
                badge.layer.cornerRadius = h / 2
                if badge.superview !== host { host.addSubview(badge) }
                host.bringSubviewToFront(badge)
            }
            badge.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 0, options: [.beginFromCurrentState], animations: {
                self.badge.alpha = 1
                self.badge.transform = CGAffineTransform(translationX: 0, y: -10)
            }, completion: nil)
        case .ended, .cancelled, .failed:
            PlayerEngine.shared.setHoldRate(nil)
            UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState], animations: {
                self.badge.alpha = 0
                self.badge.transform = .identity
            }, completion: nil)
        default:
            break
        }
    }
}

/// UIControl tự bo góc theo kích thước thật mỗi lần bố cục (applyCorner cần `bounds` đã có).
final class CornerControl: UIControl {
    var cornerValue: CGFloat
    init(radius: CGFloat) {
        cornerValue = radius
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }
    override func layoutSubviews() {
        super.layoutSubviews()
        applyCorner(cornerValue)
    }
}
