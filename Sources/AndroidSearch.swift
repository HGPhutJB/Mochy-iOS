import UIKit

/// Một ô "tâm trạng & thể loại" của YouTube Music (như MoodAndGenres của bản Android).
struct MoodItem {
    let title: String
    let stripe: UIColor
}

struct MoodSection {
    let title: String
    let items: [MoodItem]
}

/// Lấy danh sách "Tâm trạng & thể loại" từ YouTube Music (browseId FEmusic_moods_and_genres), lưu tạm trong bộ nhớ.
enum MoodGenres {
    private(set) static var sections: [MoodSection] = []
    private static var loading = false

    static func load(completion: @escaping () -> Void) {
        if !sections.isEmpty { completion(); return }
        guard !loading else { return }
        loading = true
        InnerTube.shared.music("browse", extra: ["browseId": "FEmusic_moods_and_genres"]) { result in
            loading = false
            guard case .success(let json) = result else { return }
            let parsed = parse(json)
            if !parsed.isEmpty { sections = parsed; completion() }
        }
    }

    private static func color(_ any: Any?) -> UIColor {
        let raw = (any as? NSNumber)?.int64Value ?? 0
        let v = UInt32(truncatingIfNeeded: raw)
        let r = CGFloat((v >> 16) & 0xFF) / 255, g = CGFloat((v >> 8) & 0xFF) / 255, b = CGFloat(v & 0xFF) / 255
        if raw == 0 { return UIColor(white: 0.5, alpha: 1) }
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    static func parse(_ json: [String: Any]) -> [MoodSection] {
        var grids: [[String: Any]] = []
        func walk(_ node: Any) {
            if let d = node as? [String: Any] {
                if let g = d["gridRenderer"] as? [String: Any] { grids.append(g); return }
                for (_, v) in d { walk(v) }
            } else if let a = node as? [Any] {
                a.forEach(walk)
            }
        }
        walk(json["contents"] as Any)
        var out: [MoodSection] = []
        for g in grids {
            let header = (((g["header"] as? [String: Any])?["gridHeaderRenderer"] as? [String: Any])?["title"] as? [String: Any])
            let title = ((header?["runs"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
            var items: [MoodItem] = []
            for entry in (g["items"] as? [[String: Any]]) ?? [] {
                guard let b = entry["musicNavigationButtonRenderer"] as? [String: Any],
                      let name = ((b["buttonText"] as? [String: Any])?["runs"] as? [[String: Any]])?.first?["text"] as? String else { continue }
                let stripe = ((b["solid"] as? [String: Any])?["leftStripeColor"])
                items.append(MoodItem(title: name, stripe: color(stripe)))
            }
            if !items.isEmpty { out.append(MoodSection(title: title, items: items)) }
        }
        return out
    }
}

/// Lưới ô thể loại kiểu Android (MoodTile): 2 cột, ô cao 76, bo 16, nền #121214 pha màu vạch của thể loại, tên đậm 17 ở góc dưới trái.
final class MoodGridCell: UITableViewCell {
    static let reuseId = "MoodGridCell"
    static let tileHeight: CGFloat = 76
    static let gap: CGFloat = 10
    static let side: CGFloat = 24
    static let headerHeight: CGFloat = 62
    static let sectionGap: CGFloat = 22

    static func height(for sections: [MoodSection]) -> CGFloat {
        var h: CGFloat = 0
        for s in sections {
            let rows = (s.items.count + 1) / 2
            h += headerHeight + CGFloat(rows) * (tileHeight + gap) + sectionGap
        }
        return h + 8
    }

    var onSelect: ((String) -> Void)?
    private var sections: [MoodSection] = []
    private var content: [UIView] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func configure(sections: [MoodSection]) {
        self.sections = sections
        content.forEach { $0.removeFromSuperview() }
        content = []
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        content.forEach { $0.removeFromSuperview() }
        content = []
        let w = contentView.bounds.width
        let tileW = (w - MoodGridCell.side * 2 - MoodGridCell.gap) / 2
        var y: CGFloat = 0
        for s in sections {
            let rule = UIView(frame: CGRect(x: MoodGridCell.side, y: y, width: w - MoodGridCell.side * 2, height: 1))
            rule.backgroundColor = Theme.isDark ? UIColor(white: 0.137, alpha: 1) : UIColor(white: 0, alpha: 0.1)
            let label = UILabel(frame: CGRect(x: MoodGridCell.side, y: y + 19, width: w - MoodGridCell.side * 2, height: 28))
            label.attributedText = Theme.tracked(s.title, font: Theme.bold(22), em: -0.05, color: Theme.primaryText)
            contentView.addSubview(rule); contentView.addSubview(label)
            content += [rule, label]
            y += MoodGridCell.headerHeight
            for (i, item) in s.items.enumerated() {
                let col = CGFloat(i % 2), row = CGFloat(i / 2)
                let tile = makeTile(item)
                tile.frame = CGRect(x: MoodGridCell.side + col * (tileW + MoodGridCell.gap),
                                    y: y + row * (MoodGridCell.tileHeight + MoodGridCell.gap), width: tileW, height: MoodGridCell.tileHeight)
                contentView.addSubview(tile)
                content.append(tile)
            }
            y += CGFloat((s.items.count + 1) / 2) * (MoodGridCell.tileHeight + MoodGridCell.gap) + MoodGridCell.sectionGap
        }
    }

    private func makeTile(_ item: MoodItem) -> UIControl {
        let base = Theme.isDark ? UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1) : UIColor(white: 0.94, alpha: 1)
        let tile = CornerControl(radius: 16)
        tile.backgroundColor = base
        let tint = UIView()
        tint.isUserInteractionEnabled = false
        tint.backgroundColor = item.stripe.withAlphaComponent(Theme.isDark ? 0.38 : 0.28)
        tint.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tile.addSubview(tint)
        let stripe = UIView(frame: CGRect(x: 0, y: 0, width: 5, height: MoodGridCell.tileHeight))
        stripe.backgroundColor = item.stripe
        stripe.isUserInteractionEnabled = false
        stripe.autoresizingMask = [.flexibleHeight]
        tile.addSubview(stripe)
        let label = UILabel()
        label.numberOfLines = 2
        label.attributedText = Theme.tracked(item.title, font: Theme.bold(17), em: -0.03, color: Theme.primaryText)
        label.isUserInteractionEnabled = false
        label.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        label.frame = CGRect(x: 16, y: MoodGridCell.tileHeight - 54, width: 1000, height: 44)
        tile.addSubview(label)
        tile.addGlassBorder(.smooth(16))
        tile.accessibilityLabel = item.title
        tile.accessibilityTraits = .button
        tile.addAction(for: item.title) { [weak self] in Haptics.tap(); self?.onSelect?(item.title) }
        Press3D.attach(to: tile)
        return tile
    }
}

private final class MoodTileAction: NSObject {
    let handler: () -> Void
    init(_ h: @escaping () -> Void) { handler = h }
    @objc func fire() { handler() }
}

private extension UIControl {
    func addAction(for key: String, _ handler: @escaping () -> Void) {
        let a = MoodTileAction(handler)
        objc_setAssociatedObject(self, Unmanaged.passUnretained(a).toOpaque(), a, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        addTarget(a, action: #selector(MoodTileAction.fire), for: .touchUpInside)
    }
}
