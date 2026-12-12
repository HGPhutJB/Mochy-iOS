import UIKit

// Mochy Remake — chọn kiểu trình phát: nhấn giữ trên màn đang phát để mở carousel (vuốt ngang qua các kiểu, nút "Sửa" / "Đặt") như bản Mochy gốc.
// Mỗi kiểu được làm riêng, từng cái một; kiểu chưa làm xong thì không đưa vào danh sách.

enum PlayerStyle: String, CaseIterable {
    case classic, poster, ipod

    var title: String {
        switch self {
        case .classic: return L("Mặc định")
        case .poster: return L("Poster")
        case .ipod: return L("iPod")
        }
    }

    var detail: String {
        switch self {
        case .classic: return L("Bìa vuông, tên bài và nút ở dưới")
        case .poster: return L("Bìa cắt tròn, thanh tua vòng cung, lời lớn")
        case .ipod: return L("Thân iPod bạc, màn hình Đang phát, bánh xe click")
        }
    }
}

extension Notification.Name {
    static let playerStyleChanged = Notification.Name("mochyios.playerStyleChanged")
}

extension AppSettings {
    /// Kiểu trình phát đang dùng. Máy cũ chỉ có công tắc Poster (`player.poster`) nên đọc từ đó khi chưa chọn lần nào.
    static var playerStyle: PlayerStyle {
        get {
            if let raw = UserDefaults.standard.string(forKey: "player.style"), let s = PlayerStyle(rawValue: raw) { return s }
            return UserDefaults.standard.bool(forKey: "player.poster") ? .poster : .classic
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "player.style")
            UserDefaults.standard.set(newValue == .poster, forKey: "player.poster")
            NotificationCenter.default.post(name: .playerStyleChanged, object: nil)
        }
    }
}

/// Hình xem trước thu nhỏ của một kiểu, vẽ bằng nét vẽ đơn giản.
private final class PlayerStylePreview: UIView {
    let style: PlayerStyle
    init(style: PlayerStyle) {
        self.style = style
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 0.09, alpha: 1)
        layer.cornerRadius = 26
        clipsToBounds = true
        layer.borderWidth = 1
        layer.borderColor = UIColor(white: 1, alpha: 0.08).cgColor
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = rect.width, h = rect.height
        let soft = UIColor(white: 1, alpha: 0.14), mid = UIColor(white: 1, alpha: 0.35), strong = UIColor(white: 1, alpha: 0.9)
        switch style {
        case .classic:
            let cover = CGRect(x: w * 0.1, y: h * 0.08, width: w * 0.8, height: w * 0.8)
            soft.setFill(); UIBezierPath(roundedRect: cover, cornerRadius: 14).fill()
            strong.setFill(); UIBezierPath(roundedRect: CGRect(x: w * 0.1, y: cover.maxY + 22, width: w * 0.5, height: 9), cornerRadius: 4.5).fill()
            mid.setFill(); UIBezierPath(roundedRect: CGRect(x: w * 0.1, y: cover.maxY + 40, width: w * 0.32, height: 7), cornerRadius: 3.5).fill()
            soft.setFill(); UIBezierPath(roundedRect: CGRect(x: w * 0.1, y: cover.maxY + 70, width: w * 0.8, height: 5), cornerRadius: 2.5).fill()
            strong.setFill(); ctx.fillEllipse(in: CGRect(x: w / 2 - 17, y: h - 78, width: 34, height: 34))
            mid.setFill()
            ctx.fillEllipse(in: CGRect(x: w * 0.25 - 10, y: h - 70, width: 20, height: 20))
            ctx.fillEllipse(in: CGRect(x: w * 0.75 - 10, y: h - 70, width: 20, height: 20))
        case .poster:
            ctx.saveGState()
            let circle = UIBezierPath(arcCenter: CGPoint(x: w * 0.13, y: w * 0.06), radius: w * 1.14, startAngle: 0, endAngle: .pi * 2, clockwise: true)
            circle.addClip()
            soft.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: w, height: w * 1.22))
            ctx.restoreGState()
            mid.setFill()
            for i in 0..<14 {
                let a = CGFloat(i) / 13 * (.pi / 2) * 0.9 + 0.1
                let c = CGPoint(x: w * 0.13, y: w * 0.06)
                let r0 = w * 1.18, r1 = w * (i % 4 == 0 ? 1.27 : 1.23)
                let p = UIBezierPath()
                p.move(to: CGPoint(x: c.x + cos(a) * r0, y: c.y + sin(a) * r0))
                p.addLine(to: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1))
                p.lineWidth = 2; mid.setStroke(); p.stroke()
            }
            strong.setFill(); UIBezierPath(roundedRect: CGRect(x: w * 0.08, y: h * 0.7, width: w * 0.5, height: 12), cornerRadius: 6).fill()
            mid.setFill(); UIBezierPath(roundedRect: CGRect(x: w * 0.08, y: h * 0.7 + 24, width: w * 0.38, height: 12), cornerRadius: 6).fill()
            strong.setFill()
            for i in 0..<4 { ctx.fillEllipse(in: CGRect(x: w * 0.85 - 6, y: h * 0.68 + CGFloat(i) * 26, width: 12, height: 12)) }
        case .ipod:
            let screen = CGRect(x: w * 0.08, y: h * 0.07, width: w * 0.84, height: w * 0.84 * 0.755)
            UIColor(white: 0.9, alpha: 1).setFill(); UIBezierPath(roundedRect: screen, cornerRadius: 8).fill()
            soft.setFill(); ctx.fill(CGRect(x: screen.minX + 12, y: screen.minY + 30, width: screen.width * 0.36, height: screen.height * 0.5))
            strong.setFill(); UIBezierPath(roundedRect: CGRect(x: screen.minX + screen.width * 0.5, y: screen.minY + 44, width: screen.width * 0.4, height: 8), cornerRadius: 4).fill()
            mid.setFill(); UIBezierPath(roundedRect: CGRect(x: screen.minX + screen.width * 0.5, y: screen.minY + 62, width: screen.width * 0.28, height: 6), cornerRadius: 3).fill()
            let wc = CGPoint(x: w / 2, y: h * 0.72), wr = w * 0.34
            UIColor(white: 0.95, alpha: 1).setFill(); ctx.fillEllipse(in: CGRect(x: wc.x - wr, y: wc.y - wr, width: wr * 2, height: wr * 2))
            UIColor(white: 0.6, alpha: 1).setFill(); ctx.fillEllipse(in: CGRect(x: wc.x - wr * 0.47, y: wc.y - wr * 0.47, width: wr * 0.94, height: wr * 0.94))
        }
    }
}

final class PlayerStylePickerViewController: UIViewController, UIScrollViewDelegate {
    private let scroll = UIScrollView()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let dots = UIPageControl()
    private let editButton = UIButton(type: .system)
    private let setButton = UIButton(type: .system)
    private let styles = PlayerStyle.allCases
    private var previews: [PlayerStylePreview] = []
    private var page = 0

    override var preferredStatusBarStyle: UIStatusBarStyle { return .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0, alpha: 0.82)
        let tap = UITapGestureRecognizer(target: self, action: #selector(close))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)

        scroll.isPagingEnabled = true
        scroll.showsHorizontalScrollIndicator = false
        scroll.clipsToBounds = false
        scroll.delegate = self
        view.addSubview(scroll)
        for s in styles {
            let p = PlayerStylePreview(style: s)
            scroll.addSubview(p)
            previews.append(p)
        }

        titleLabel.font = AppFont.system(22, .bold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        detailLabel.font = AppFont.system(14, .regular)
        detailLabel.textColor = UIColor(white: 1, alpha: 0.6)
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 2
        dots.numberOfPages = styles.count
        dots.isUserInteractionEnabled = false
        for b in [editButton, setButton] {
            b.titleLabel?.font = AppFont.system(16, .bold)
            b.layer.cornerRadius = 22
            b.clipsToBounds = true
        }
        editButton.setTitle(L("Sửa"), for: .normal)
        editButton.setTitleColor(.white, for: .normal)
        editButton.backgroundColor = UIColor(white: 1, alpha: 0.14)
        editButton.addTarget(self, action: #selector(editTapped), for: .touchUpInside)
        setButton.setTitle(L("Đặt"), for: .normal)
        setButton.setTitleColor(.black, for: .normal)
        setButton.backgroundColor = .white
        setButton.addTarget(self, action: #selector(setTapped), for: .touchUpInside)
        for v in [titleLabel, detailLabel, dots, editButton, setButton] { view.addSubview(v) }

        page = styles.firstIndex(of: AppSettings.playerStyle) ?? 0
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let cardW = min(w * 0.68, 300)
        let cardH = min(cardW * 1.95, h * 0.62)
        let gap: CGFloat = 16
        let top = max(view.safeAreaInsets.top + 24, (h - cardH) / 2 - 70)
        // Cuộn từng trang rộng bằng một thẻ + khoảng cách; thẻ nằm giữa màn hình, thấy lấp ló thẻ hai bên.
        scroll.frame = CGRect(x: (w - (cardW + gap)) / 2, y: top, width: cardW + gap, height: cardH)
        scroll.contentSize = CGSize(width: (cardW + gap) * CGFloat(styles.count), height: cardH)
        for (i, p) in previews.enumerated() {
            p.frame = CGRect(x: CGFloat(i) * (cardW + gap) + gap / 2, y: 0, width: cardW, height: cardH)
            p.setNeedsDisplay()
        }
        scroll.contentOffset = CGPoint(x: CGFloat(page) * (cardW + gap), y: 0)
        let y = scroll.frame.maxY + 20
        titleLabel.frame = CGRect(x: 20, y: y, width: w - 40, height: 28)
        detailLabel.frame = CGRect(x: 30, y: y + 32, width: w - 60, height: 40)
        dots.frame = CGRect(x: 0, y: y + 76, width: w, height: 20)
        let bw: CGFloat = 120
        editButton.frame = CGRect(x: w / 2 - bw - 8, y: y + 108, width: bw, height: 44)
        setButton.frame = CGRect(x: w / 2 + 8, y: y + 108, width: bw, height: 44)
        updateLabels()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let step = scroll.bounds.width
        guard step > 0 else { return }
        let p = min(max(Int(round(scroll.contentOffset.x / step)), 0), styles.count - 1)
        if p != page { page = p; updateLabels(); Haptics.tap() }
        for (i, card) in previews.enumerated() {
            let d = min(abs(scroll.contentOffset.x / step - CGFloat(i)), 1)
            let s = 1 - 0.1 * d
            card.transform = CGAffineTransform(scaleX: s, y: s)
            card.alpha = 1 - 0.45 * d
        }
    }

    private func updateLabels() {
        let s = styles[min(page, styles.count - 1)]
        titleLabel.text = s.title + (s == AppSettings.playerStyle ? "  ✓" : "")
        detailLabel.text = s.detail
        dots.currentPage = page
    }

    @objc private func setTapped() {
        AppSettings.playerStyle = styles[page]
        Haptics.tap()
        dismiss(animated: true)
    }

    @objc private func editTapped() {
        Toast.show(L("Chỉnh riêng từng kiểu sẽ có ở bản sau"))
    }

    @objc private func close() { dismiss(animated: true) }
}

extension PlayerStylePickerViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Chạm ra ngoài các thẻ và nút thì đóng.
        var v: UIView? = touch.view
        while let cur = v { if cur === scroll || cur is UIButton { return false }; v = cur.superview }
        return true
    }
}
