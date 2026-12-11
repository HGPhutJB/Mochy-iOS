import UIKit

/// Khối "Lịch sử" kiểu Android ở Trang chủ (HomeTrackRow của bản gốc): 3 hàng cao 54, ảnh vuông bo 14,
/// tên 15 đậm + nghệ sĩ mờ 50%, và nút ⋯ tròn (nền trắng 14%) ở cuối hàng.
final class HistoryListCell: UITableViewCell {
    static let reuseId = "HistoryListCell"
    static let rowHeight: CGFloat = 54
    static let maxRows = 3
    static var totalHeight: CGFloat { return rowHeight * CGFloat(maxRows) + 8 }

    var onSelect: ((Int) -> Void)?
    var onMore: ((Song, UIView) -> Void)?
    var revealKey = ""
    private var songs: [Song] = []
    private var rows: [RowView] = []

    private final class RowView: UIControl {
        let art = UIImageView()
        let title = UILabel()
        let sub = UILabel()
        let more = UIButton(type: .custom)
        var imageURL: URL?

        override init(frame: CGRect) {
            super.init(frame: frame)
            art.backgroundColor = Theme.isDark ? UIColor(white: 1, alpha: 0.08) : UIColor(white: 0, alpha: 0.06)
            art.contentMode = .scaleAspectFill
            art.clipsToBounds = true
            art.isUserInteractionEnabled = false
            addSubview(art)
            title.isUserInteractionEnabled = false
            sub.isUserInteractionEnabled = false
            addSubview(title)
            addSubview(sub)
            more.backgroundColor = Theme.primaryText.withAlphaComponent(0.14)
            more.setImage(Icons.more(15).withRenderingMode(.alwaysTemplate), for: .normal)
            more.tintColor = Theme.primaryText.withAlphaComponent(0.85)
            more.layer.cornerRadius = 12
            more.accessibilityLabel = L("Thêm")
            addSubview(more)
            Press3D.attach(to: self)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

        override func layoutSubviews() {
            super.layoutSubviews()
            let h = bounds.height
            art.frame = CGRect(x: 0, y: 0, width: h, height: h)
            art.applyCorner(14)
            more.frame = CGRect(x: bounds.width - 38 + 7, y: (h - 24) / 2, width: 24, height: 24)
            let textX = h + 13
            let w = max(0, more.frame.minX - 8 - textX)
            title.frame = CGRect(x: textX, y: h / 2 - 19, width: w, height: 20)
            sub.frame = CGRect(x: textX, y: h / 2 + 1, width: w, height: 16)
        }

        func configure(song: Song) {
            title.attributedText = Theme.tracked(song.title, font: AppFont.font(15, .semibold), em: -0.03, color: Theme.primaryText.withAlphaComponent(0.92))
            sub.attributedText = Theme.tracked(song.artist, font: AppFont.font(12, .semibold), em: -0.02, color: Theme.primaryText.withAlphaComponent(0.5))
            art.image = nil
            imageURL = song.thumbnailURL
            if let url = song.thumbnailURL {
                ImageLoader.shared.load(url) { [weak self] image in
                    guard let self = self, self.imageURL == url else { return }
                    self.art.image = image
                }
            }
        }
    }

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        for i in 0..<HistoryListCell.maxRows {
            let row = RowView()
            row.tag = i
            row.addTarget(self, action: #selector(rowTapped(_:)), for: .touchUpInside)
            row.more.tag = i
            row.more.addTarget(self, action: #selector(moreTapped(_:)), for: .touchUpInside)
            contentView.addSubview(row)
            rows.append(row)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func configure(songs: [Song]) {
        self.songs = songs
        for (i, row) in rows.enumerated() {
            if i < songs.count { row.configure(song: songs[i]); row.isHidden = false } else { row.isHidden = true }
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset: CGFloat = 36
        for (i, row) in rows.enumerated() {
            row.frame = CGRect(x: inset, y: CGFloat(i) * HistoryListCell.rowHeight, width: contentView.bounds.width - inset * 2, height: HistoryListCell.rowHeight)
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        guard newWindow != nil, !revealKey.isEmpty else { return }
        for (i, row) in rows.enumerated() where !row.isHidden {
            AndroidReveal.run(row, key: revealKey + "/" + String(i), delay: Double(i) * 0.06)
        }
    }

    @objc private func rowTapped(_ sender: UIControl) {
        Haptics.tap()
        onSelect?(sender.tag)
    }

    @objc private func moreTapped(_ sender: UIButton) {
        guard sender.tag < songs.count else { return }
        onMore?(songs[sender.tag], sender)
    }
}
