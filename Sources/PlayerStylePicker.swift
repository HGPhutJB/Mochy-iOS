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
        layer.cornerRadius = 44
        clipsToBounds = true
        addGlassBorder(.radius(44), light: false)   // viền liquid glass thay cho viền phẳng 1pt cũ
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = rect.width, h = rect.height
        let soft = UIColor(white: 1, alpha: 0.14), mid = UIColor(white: 1, alpha: 0.35), strong = UIColor(white: 1, alpha: 0.9)
        // Nền chuyển sắc theo màu ảnh bìa bài đang phát (như xem trước thật của bản gốc); chưa có bài thì xám.
        let art = PlayerEngine.shared.artwork
        let base = art?.averageColor() ?? UIColor(white: 0.45, alpha: 1)
        let cs = CGColorSpaceCreateDeviceRGB()
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        base.getRed(&r, green: &g, blue: &b, alpha: &a)
        let top = UIColor(red: min(1, r * 0.9 + 0.1), green: min(1, g * 0.9 + 0.1), blue: min(1, b * 0.9 + 0.1), alpha: 1)
        let bottom = UIColor(red: r * 0.35, green: g * 0.35, blue: b * 0.35, alpha: 1)
        if let grad = CGGradient(colorsSpace: cs, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        /// Vẽ ảnh bìa lấp đầy khung `r` (aspect fill); chưa có ảnh thì tô xám nhạt.
        func drawArt(_ rect: CGRect) {
            ctx.saveGState(); ctx.clip(to: rect)
            if let img = art {
                let k = max(rect.width / img.size.width, rect.height / img.size.height)
                let sz = CGSize(width: img.size.width * k, height: img.size.height * k)
                img.draw(in: CGRect(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2, width: sz.width, height: sz.height))
            } else { soft.setFill(); ctx.fill(rect) }
            ctx.restoreGState()
        }
        switch style {
        case .classic:
            let cover = CGRect(x: w * 0.1, y: h * 0.08, width: w * 0.8, height: w * 0.8)
            ctx.saveGState(); UIBezierPath(roundedRect: cover, cornerRadius: 22).addClip(); drawArt(cover); ctx.restoreGState()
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
            drawArt(CGRect(x: 0, y: 0, width: w, height: w * 1.22))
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
            drawArt(CGRect(x: screen.minX + 12, y: screen.minY + 30, width: screen.width * 0.36, height: screen.height * 0.5))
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
        view.backgroundColor = UIColor(white: 0, alpha: 0.96)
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

        titleLabel.font = AppFont.system(15, .semibold)
        titleLabel.textColor = UIColor(white: 1, alpha: 0.7)
        titleLabel.textAlignment = .center
        detailLabel.font = AppFont.system(12, .regular)
        detailLabel.textColor = UIColor(white: 1, alpha: 0.6)
        detailLabel.textAlignment = .center
        detailLabel.numberOfLines = 1
        dots.numberOfPages = styles.count
        dots.isUserInteractionEnabled = false
        for b in [editButton, setButton] {
            b.titleLabel?.font = AppFont.system(16, .bold)
            b.layer.cornerRadius = 25
            b.clipsToBounds = true
            b.addGlassBorder(.radius(25), light: false)
        }
        editButton.setTitle(L("Sửa"), for: .normal)
        editButton.setTitleColor(.white, for: .normal)
        editButton.backgroundColor = UIColor(white: 1, alpha: 0.14)
        editButton.addTarget(self, action: #selector(editTapped), for: .touchUpInside)
        setButton.setTitle(L("Đặt"), for: .normal)
        setButton.setTitleColor(.white, for: .normal)
        setButton.backgroundColor = UIColor(white: 1, alpha: 0.2)
        setButton.addTarget(self, action: #selector(setTapped), for: .touchUpInside)
        for v in [titleLabel, detailLabel, dots, editButton, setButton] { view.addSubview(v) }

        page = styles.firstIndex(of: AppSettings.playerStyle) ?? 0
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        // Giống bản gốc: tên kiểu nhỏ ở trên, thẻ lớn ~71% bề ngang với thẻ hai bên lấp ló, chấm trang, hai nút Edit/Set rộng ở đáy.
        let cardW = w * 0.71
        let top = view.safeAreaInsets.top + 34
        let bottomArea: CGFloat = 130 + view.safeAreaInsets.bottom
        let cardH = max(200, h - top - bottomArea)
        let gap: CGFloat = 14
        titleLabel.frame = CGRect(x: 20, y: view.safeAreaInsets.top + 6, width: w - 40, height: 22)
        scroll.frame = CGRect(x: (w - (cardW + gap)) / 2, y: top, width: cardW + gap, height: cardH)
        scroll.contentSize = CGSize(width: (cardW + gap) * CGFloat(styles.count), height: cardH)
        for (i, p) in previews.enumerated() {
            p.frame = CGRect(x: CGFloat(i) * (cardW + gap) + gap / 2, y: 0, width: cardW, height: cardH)
            p.setNeedsDisplay()
        }
        scroll.contentOffset = CGPoint(x: CGFloat(page) * (cardW + gap), y: 0)
        let y = scroll.frame.maxY + 14
        dots.frame = CGRect(x: 0, y: y, width: w, height: 20)
        detailLabel.frame = CGRect(x: 30, y: y + 20, width: w - 60, height: 18)
        let bw = (w - 40 - 14) / 2
        editButton.frame = CGRect(x: 20, y: y + 46, width: bw, height: 50)
        setButton.frame = CGRect(x: 20 + bw + 14, y: y + 46, width: bw, height: 50)
        updateLabels()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let step = scroll.bounds.width
        guard step > 0 else { return }
        let p = min(max(Int(round(scroll.contentOffset.x / step)), 0), styles.count - 1)
        if p != page { page = p; updateLabels(); Haptics.tap() }
        for (i, card) in previews.enumerated() {
            let d = min(abs(scroll.contentOffset.x / step - CGFloat(i)), 1)
            let s = 1 - 0.07 * d
            card.transform = CGAffineTransform(scaleX: s, y: s)
            card.alpha = 1 - 0.3 * d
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
