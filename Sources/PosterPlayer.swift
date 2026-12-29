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
    /// Tầm với của các thanh sóng âm dưới đáy cung tròn (0 khi tắt sóng âm); lời nằm dưới mức này, cách thêm một đoạn.
    var visualizerRoom: CGFloat = 0 { didSet { if oldValue != visualizerRoom { setNeedsLayout() } } }
    private var lyricRoom: CGFloat = 120

    private let lyrics = PosterLyricsView()
    private let artistLabel = UILabel()
    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        lyrics.onTap = { [weak self] in self?.onLyricsTap?() }
        lyrics.clipsToBounds = true   // lời và bụi chỉ nằm trong khu vực giữa cung tròn, nút bên phải và tên bài
        addSubview(lyrics)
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
            b.addGlassBorder(.pill, light: false)   // viền liquid glass thay cho viền phẳng 1pt cũ (trình phát luôn tối)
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

    private static let pillSize = CGSize(width: 59, height: 42)

    /// Cột viên thuốc (tim, lùi, phát, tiến): rộng 59, cao 42, cách nhau 11; tâm ở `x`, viên cuối ở `lastY`. Trả về mép trên của cột.
    @discardableResult
    private func layoutPills(x: CGFloat, lastY: CGFloat) -> CGFloat {
        let size = PosterOverlayView.pillSize, gap: CGFloat = 11
        for (i, b) in [heartButton, prevButton, playButton, nextButton].enumerated() {
            b.bounds = CGRect(origin: .zero, size: size)
            b.center = CGPoint(x: x, y: lastY - CGFloat(3 - i) * (size.height + gap))
        }
        return lastY - 3 * (size.height + gap) - size.height / 2
    }

    /// iPad dọc theo bản demo đã chốt: lời rộng gần hết màn ngay dưới cung tròn (dòng trước, dòng đang hát, hai dòng sau),
    /// tên bài rồi nghệ sĩ cỡ lớn ở góc dưới trái, cột 4 nút như trên iPhone ở góc dưới phải.
    private func layoutPad(w: CGFloat, h: CGFloat) {
        let k = PadLayout.scale(side: w)
        let side = (56 * k).rounded()
        let pillW = PosterOverlayView.pillSize.width
        let colX = w - PadLayout.margin - pillW / 2
        let pillsTop = layoutPills(x: colX, lastY: h * 0.95)
        let textW = min((520 * k).rounded(), colX - pillW / 2 - 16 - side)
        let titleH = (44 * k).rounded(), artistH = (26 * k).rounded()
        let artistY = h - side - artistH
        let titleY = artistY - (8 * k).rounded() - titleH
        titleLabel.font = AppFont.font((36 * k).rounded(), .heavy)
        artistLabel.font = AppFont.font((20 * k).rounded(), .semibold)
        artistLabel.textColor = UIColor(white: 1, alpha: 0.78)
        titleLabel.frame = CGRect(x: side, y: titleY, width: textW, height: titleH)
        artistLabel.frame = CGRect(x: side, y: artistY, width: textW, height: artistH)

        let u = unit > 0 ? unit : w
        let circleBottom = (PosterGeometry.center.y + PosterGeometry.radius) * u
        // Dưới dải sóng âm; tắt sóng âm vẫn chừa 50pt để không che thanh thời lượng khi nó nở ra.
        let lyricTop = circleBottom + max(50, visualizerRoom + 10)
        let lyricBottom = min(pillsTop - 12, titleY - 16)
        lyricRoom = max(60, lyricBottom - lyricTop)
        let px = PosterLyricsView.padX, pt = PosterLyricsView.padTop, pb = PosterLyricsView.padBottom
        lyrics.frame = CGRect(x: side - px, y: lyricTop - pt, width: w - side * 2 + px, height: lyricRoom + pt + pb)
        lyrics.contextSize = (28 * k).rounded()
        lyrics.baseSize = min((44 * k).rounded(), max(24, lyricRoom * 0.3)) * AppSettings.lyricScale
        lyrics.dustEnabled = AppSettings.posterDust
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        if PosterGeometry.isPadPortrait(bounds.size) { layoutPad(w: w, h: h); return }
        lyrics.contextSize = 0
        let side = w * 0.07
        // Cột viên thuốc: cách mép phải 22; viên cuối nằm ở 0,95 chiều cao.
        let pillW = PosterOverlayView.pillSize.width
        let colX = w - 22 - pillW / 2
        layoutPills(x: colX, lastY: h * 0.95)
        let u = unit > 0 ? unit : w
        let artistY = h * 0.914 - 9
        // Khu vực của lời: từ đáy dải sóng âm (hoặc đáy cung tròn nếu tắt sóng) cộng một khoảng thở, tới ngay trên khối tên bài.
        // Luôn chừa ít nhất 92pt; bên trong, lời tự căn giữa theo chiều dọc (xem PosterLyricsView).
        let circleBottom = (PosterGeometry.center.y + PosterGeometry.radius) * u
        let lyricTop = min(visualizerRoom > 0 ? circleBottom + visualizerRoom + 10 : u * 1.24, artistY - 92)
        lyricRoom = max(60, artistY - 10 - lyricTop)
        let lyricWidth = w - 22 - pillW - 16 - side
        let px = PosterLyricsView.padX, pt = PosterLyricsView.padTop, pb = PosterLyricsView.padBottom
        lyrics.frame = CGRect(x: side - px, y: lyricTop - pt, width: lyricWidth + px, height: lyricRoom + pt + pb)
        // Cỡ chữ gốc của Android: 0,12 × bề ngang, kẹp 34…56 (tự thu nhỏ nếu không vừa chỗ); màn thấp thì khu vực lời nhỏ nên cỡ gốc cũng nhỏ theo.
        let wideSize: CGFloat = min(37, max(27, w * 0.088))
        let roomSize: CGFloat = max(24, lyricRoom * 0.3)
        lyrics.baseSize = min(wideSize, roomSize) * AppSettings.lyricScale
        lyrics.dustEnabled = AppSettings.posterDust
        artistLabel.frame = CGRect(x: side, y: artistY, width: lyricWidth, height: 18)
        titleLabel.frame = CGRect(x: side, y: h * 0.945 - 10, width: lyricWidth, height: 20)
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

    /// Nạp lời của bài đang phát (đã có mốc thời gian); bản vẽ tự chạy theo PlayerEngine.livePosition.
    /// Áp dụng lại font/cỡ/bụi sau khi người dùng đổi trong menu.
    func reloadLyricStyle() {
        lyrics.dustEnabled = AppSettings.posterDust
        lyrics.reloadFont()
        setNeedsLayout()
    }

    func setLines(_ lines: [LyricLine]) {
        lyrics.setLines(lines)
    }
}
