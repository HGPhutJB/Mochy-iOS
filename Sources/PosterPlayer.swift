import UIKit

/// Lớp phủ của trình phát Poster (Mochy Android): lời cỡ lớn ngay trên bìa (từ đã hát trắng đậm, từ đang hát to hơn, từ chưa hát mờ),
/// cột nút dọc bên phải (tim, lùi, phát/tạm dừng, tiến) và tên bài + nghệ sĩ ở góc dưới trái.
/// Chỉ là phần hiển thị: các nút gọi lại đúng hành động của trình phát hiện có.
final class PosterOverlayView: UIView {
    let heartButton = UIButton(type: .custom)
    let prevButton = UIButton(type: .custom)
    let playButton = UIButton(type: .custom)
    let nextButton = UIButton(type: .custom)
    var onLyricsTap: (() -> Void)?
    /// Đơn vị dài của poster (`PosterGeometry.unit`): lời bắt đầu ngay dưới cung tròn (1,24 đơn vị) như bản Android.
    var unit: CGFloat = 0 { didSet { if abs(oldValue - unit) > 0.5 { setNeedsLayout() } } }
    /// Chừa chỗ cho các thanh sóng âm dưới cung (VisualizerRoom của Android).
    var visualizerRoom: CGFloat = 0 { didSet { if oldValue != visualizerRoom { setNeedsLayout() } } }
    private var lyricRoom: CGFloat = 120

    private let lyricLabel = UILabel()
    private let artistLabel = UILabel()
    private let titleLabel = UILabel()
    private var lastKey = ""
    private var shownLine = -1
    private let baseSize: CGFloat = 18
    private let activeSize: CGFloat = 27

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        lyricLabel.numberOfLines = 0
        lyricLabel.lineBreakMode = .byWordWrapping
        lyricLabel.isUserInteractionEnabled = true
        lyricLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(lyricTapped)))
        addSubview(lyricLabel)
        artistLabel.font = AppFont.font(12, .semibold)
        artistLabel.textColor = UIColor(white: 1, alpha: 0.85)
        titleLabel.font = AppFont.font(14, .bold)
        titleLabel.textColor = .white
        addSubview(artistLabel)
        addSubview(titleLabel)
        for b in [heartButton, prevButton, playButton, nextButton] {
            b.tintColor = .white
            b.adjustsImageWhenHighlighted = false
            addSubview(b)
        }
        // Mỗi nút nằm trong một viên thuốc 59×42 nền trắng mờ có viền mảnh (TurntablePills của Android).
        for b in [heartButton, prevButton, playButton, nextButton] {
            b.backgroundColor = UIColor(white: 1, alpha: 0.10)
            b.layer.cornerRadius = 21
            b.layer.borderWidth = 1
            b.layer.borderColor = UIColor(white: 1, alpha: 0.18).cgColor
        }
        prevButton.setImage(Icons.previous(24).withRenderingMode(.alwaysTemplate), for: .normal)
        nextButton.setImage(Icons.next(24).withRenderingMode(.alwaysTemplate), for: .normal)
        playButton.setImage(Icons.pause(24).withRenderingMode(.alwaysTemplate), for: .normal)
        heartButton.setImage(Icons.heart(20, filled: false).withRenderingMode(.alwaysTemplate), for: .normal)
        prevButton.accessibilityLabel = L("Bài trước")
        nextButton.accessibilityLabel = L("Bài tiếp theo")
        playButton.accessibilityLabel = L("Phát/Tạm dừng")
        heartButton.accessibilityLabel = L("Yêu thích")
        for b in [heartButton, prevButton, playButton, nextButton] { Press3D.attach(to: b, maxTilt: 0, pressedScale: 0.86) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    // Chỉ nhận chạm ở lời và các nút; phần còn lại xuyên xuống cho bìa/thanh tua.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let v = super.hitTest(point, with: event)
        return v === self ? nil : v
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        let side = w * 0.07
        // Cột viên thuốc: rộng 59, cao 42, cách nhau 11, cách mép phải 22; viên cuối nằm ở 0,95 chiều cao.
        let pillW: CGFloat = 59, pillH: CGFloat = 42, gap: CGFloat = 11
        let colX = w - 22 - pillW / 2
        let lastY = h * 0.95
        for (i, b) in [heartButton, prevButton, playButton, nextButton].enumerated() {
            b.bounds = CGRect(x: 0, y: 0, width: pillW, height: pillH)
            b.center = CGPoint(x: colX, y: lastY - CGFloat(3 - i) * (pillH + gap))
        }
        let u = unit > 0 ? unit : w
        let artistY = h * 0.914 - 9
        // Lời bắt đầu dưới cung tròn (cung chạm mép trái ở 1,19 đơn vị), nhưng luôn chừa ít nhất 92pt cho lời trước khối tên bài.
        let lyricTop = min(u * 1.24 + visualizerRoom, artistY - 92)
        lyricRoom = max(60, artistY - 10 - lyricTop)
        let lyricWidth = w - 22 - pillW - 16 - side
        lyricLabel.frame = CGRect(x: side, y: lyricTop, width: lyricWidth, height: lyricRoom)
        artistLabel.frame = CGRect(x: side, y: artistY, width: lyricWidth, height: 18)
        titleLabel.frame = CGRect(x: side, y: h * 0.945 - 10, width: lyricWidth, height: 20)
        sizeLyricToFit()
    }

    private func sizeLyricToFit() {
        let fit = lyricLabel.sizeThatFits(CGSize(width: lyricLabel.bounds.width, height: .greatestFiniteMagnitude))
        lyricLabel.frame.size.height = min(max(fit.height, 40), lyricRoom)
    }

    private var heartLiked = false
    private var heartHeld = false

    func set(title: String, artist: String, liked: Bool) {
        titleLabel.text = title
        artistLabel.text = artist
        heartLiked = liked
        if !heartHeld { applyHeart() }
    }

    private func applyHeart() {
        heartButton.setImage(Icons.heart(20, filled: heartLiked).withRenderingMode(.alwaysTemplate), for: .normal)
        heartButton.tintColor = heartLiked ? UIColor(red: 1, green: 0.1, blue: 0.27, alpha: 1) : .white
    }

    /// Trong lúc trái tim totem bay, giữ nguyên hình tim cũ trong nút; thả ra thì hiện trạng thái mới.
    func holdHeart(_ on: Bool) {
        heartHeld = on
        if !on { applyHeart() }
    }

    func setPlaying(_ playing: Bool) {
        playButton.setImage((playing ? Icons.pause(24) : Icons.play(24)).withRenderingMode(.alwaysTemplate), for: .normal)
    }

    @objc private func lyricTapped() { onLyricsTap?() }

    /// Cập nhật lời: `line` là dòng đang hát (nil = chưa có/không lời), `index` để biết khi nào đổi dòng, `time` là giây hiện tại.
    func update(line: LyricLine?, index: Int, time: Double) {
        guard let line = line, !line.text.isEmpty else {
            if shownLine != -1 { shownLine = -1; lastKey = ""; fade(to: nil) }
            return
        }
        // Chữ chỉ dựng lại khi từ đang hát đổi (hoặc khi đổi dòng) để khỏi vẽ lại mỗi khung hình.
        var activeWord = -1
        if !line.words.isEmpty {
            for (i, w) in line.words.enumerated() where time >= w.start { activeWord = i }
        }
        let key = "\(index)/\(activeWord)"
        guard key != lastKey else { return }
        lastKey = key
        let text = attributed(line: line, activeWord: activeWord, time: time)
        if shownLine != index {
            shownLine = index
            fade(to: text)
        } else {
            lyricLabel.attributedText = text
            sizeLyricToFit()
        }
    }

    private func fade(to text: NSAttributedString?) {
        UIView.transition(with: lyricLabel, duration: 0.25, options: [.transitionCrossDissolve, .allowUserInteraction], animations: {
            self.lyricLabel.attributedText = text
        }, completion: nil)
        sizeLyricToFit()
    }

    private func attributed(line: LyricLine, activeWord: Int, time: Double) -> NSAttributedString {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 2
        let out = NSMutableAttributedString()
        if line.words.isEmpty {
            out.append(NSAttributedString(string: line.text, attributes: [
                .font: AppFont.font(22, .bold), .foregroundColor: UIColor.white, .paragraphStyle: para]))
            return out
        }
        for (i, w) in line.words.enumerated() {
            let sung = i < activeWord || (i == activeWord && time >= w.end)
            let active = i == activeWord && !sung
            let font = active ? AppFont.font(activeSize, .bold) : AppFont.font(baseSize, .semibold)
            let color = (sung || active) ? UIColor.white : UIColor(white: 1, alpha: 0.38)
            let piece = w.text
            out.append(NSAttributedString(string: piece, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para]))
        }
        return out
    }
}
