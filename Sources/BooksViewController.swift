import UIKit

/// Một mục trên kệ sách: sách của bạn hoặc sách đề xuất trên mạng.
enum BookItem {
    case mine(BookRecord)
    case online(OnlineBook)
}

/// Thẻ sách trong hàng ngang: bìa + tên + tác giả (hoặc % đã đọc).
final class BookCardCell: UICollectionViewCell {
    static let reuseId = "BookCardCell"
    /// iPad: bìa 118×177 như demo, tên một dòng 13 và nguồn 12.
    static var size: CGSize { return PadLayout.styled ? CGSize(width: 118, height: 220) : CGSize(width: 118, height: 250) }

    private let art = UIImageView()
    private let fallback = UILabel()
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private var representedURL: URL?

    private static func hue(_ s: String) -> CGFloat {
        return CGFloat(s.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        art.translatesAutoresizingMaskIntoConstraints = false
        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        art.layer.cornerRadius = Mat.active ? 18 : 8
        contentView.addSubview(art)
        fallback.translatesAutoresizingMaskIntoConstraints = false
        fallback.numberOfLines = 5
        fallback.textAlignment = .center
        fallback.font = Theme.bold(14)
        fallback.textColor = .white
        art.addSubview(fallback)
        titleLabel.font = Theme.bold(14)
        titleLabel.textColor = Theme.primaryText
        titleLabel.numberOfLines = 2
        detailLabel.font = Theme.regular(12)
        detailLabel.textColor = Theme.secondaryText
        detailLabel.numberOfLines = 1
        if PadLayout.styled {
            titleLabel.font = AppFont.font(13, .bold)
            titleLabel.numberOfLines = 1
            detailLabel.font = AppFont.font(12, .medium)
            detailLabel.textColor = Theme.primaryText.withAlphaComponent(0.66)
        }
        let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel])
        stack.axis = .vertical
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            art.topAnchor.constraint(equalTo: contentView.topAnchor),
            art.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            art.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            art.heightAnchor.constraint(equalTo: art.widthAnchor, multiplier: 1.5),
            fallback.leadingAnchor.constraint(equalTo: art.leadingAnchor, constant: 8),
            fallback.trailingAnchor.constraint(equalTo: art.trailingAnchor, constant: -8),
            fallback.centerYAnchor.constraint(equalTo: art.centerYAnchor),
            stack.topAnchor.constraint(equalTo: art.bottomAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func prepareForReuse() {
        super.prepareForReuse()
        representedURL = nil
        art.image = nil
    }

    private func showFallback(title: String) {
        art.image = nil
        art.backgroundColor = UIColor(hue: BookCardCell.hue(title), saturation: 0.5, brightness: Theme.isDark ? 0.5 : 0.65, alpha: 1)
        fallback.text = title
        fallback.isHidden = false
    }

    func configure(_ item: BookItem) {
        switch item {
        case .mine(let b):
            titleLabel.text = b.title
            detailLabel.text = b.progress > 0 ? Lf("Đã đọc %@%", Int(b.progress * 100)) : (b.author.isEmpty ? b.format.label : b.author)
            if let image = BookStore.shared.coverImage(b) {
                art.image = image
                fallback.isHidden = true
            } else {
                showFallback(title: b.title)
            }
        case .online(let b):
            titleLabel.text = b.title
            detailLabel.text = b.author.isEmpty ? b.source : b.author
            showFallback(title: b.title)
            representedURL = b.cover
            if let url = b.cover {
                ImageLoader.shared.load(url) { [weak self] image in
                    guard let self = self, self.representedURL == url, let image = image else { return }
                    self.fallback.isHidden = true
                    self.art.alpha = 0
                    self.art.image = image
                    UIView.animate(withDuration: 0.3) { self.art.alpha = 1 }
                }
            }
        }
    }

    override var isHighlighted: Bool {
        didSet {
            let pressed = isHighlighted
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.6, initialSpringVelocity: 4,
                           options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                self.transform = pressed ? CGAffineTransform(scaleX: 0.94, y: 0.94) : CGAffineTransform.identity
            }, completion: nil)
        }
    }
}

/// Một dòng của bảng chứa hàng ngang sách (giống kệ bài hát ở Trang chủ).
final class BookShelfCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegate {
    static let reuseId = "BookShelfCell"

    private let collectionView: UICollectionView
    private var items: [BookItem] = []
    var onSelect: ((Int) -> Void)?
    var onHold: ((Int) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = BookCardCell.size
        layout.minimumLineSpacing = PadLayout.styled ? 18 : 14
        let inset: CGFloat = PadLayout.styled ? PadLayout.margin : 16
        layout.sectionInset = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(BookCardCell.self, forCellWithReuseIdentifier: BookCardCell.reuseId)
        contentView.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: contentView.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        collectionView.addGestureRecognizer(hold)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func configure(items: [BookItem]) {
        self.items = items
        collectionView.setContentOffset(.zero, animated: false)
        collectionView.reloadData()
    }

    @objc private func held(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let path = collectionView.indexPathForItem(at: g.location(in: collectionView)) else { return }
        Haptics.tap()
        onHold?(path.item)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { return items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: BookCardCell.reuseId, for: indexPath) as! BookCardCell
        cell.configure(items[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        Haptics.tap()
        onSelect?(indexPath.item)
    }
}

/// Ảnh bìa dùng chung: ảnh thật (cục bộ hoặc tải về) hoặc bìa màu có chữ tên sách.
final class CoverView: UIView {
    private let imageView = UIImageView()
    private let fallback = UILabel()
    private var representedURL: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = Mat.active ? 14 : 6
        clipsToBounds = true
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        addSubview(imageView)
        fallback.numberOfLines = 5
        fallback.textAlignment = .center
        fallback.font = Theme.bold(13)
        fallback.textColor = .white
        addSubview(fallback)
    }

    private var spine: UIView?

    /// Bìa lớn ở "Bộ sưu tập nổi bật" trên iPad: bo 10, tên 17 và gáy sách tối bên trái.
    func useFeaturedStyle() {
        layer.cornerRadius = 10
        fallback.font = Theme.bold(17)
        let view = UIView()
        view.backgroundColor = UIColor(white: 0, alpha: 0.18)
        view.isUserInteractionEnabled = false
        insertSubview(view, aboveSubview: imageView)
        spine = view
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView.frame = bounds
        spine?.frame = CGRect(x: 0, y: 0, width: 6, height: bounds.height)
        // Khung quá nhỏ (trước khi có cỡ thật) thì insetBy trả về khung rỗng vô hạn.
        fallback.frame = bounds.width > 16 && bounds.height > 16 ? bounds.insetBy(dx: 6, dy: 6) : .zero
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    static func hue(_ s: String) -> CGFloat {
        return CGFloat(s.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
    }

    func show(title: String, local: UIImage? = nil, url: URL? = nil) {
        representedURL = url
        backgroundColor = UIColor(hue: CoverView.hue(title), saturation: 0.5, brightness: Theme.isDark ? 0.5 : 0.65, alpha: 1)
        imageView.image = local
        fallback.text = title
        fallback.isHidden = local != nil
        guard local == nil, let url = url else { return }
        ImageLoader.shared.load(url) { [weak self] image in
            guard let self = self, self.representedURL == url, let image = image else { return }
            self.fallback.isHidden = true
            self.imageView.alpha = 0
            self.imageView.image = image
            UIView.animate(withDuration: 0.3) { self.imageView.alpha = 1 }
        }
    }

    func clear() {
        representedURL = nil
        imageView.image = nil
    }
}

/// Thẻ "Bộ sưu tập nổi bật": nhãn nhỏ, tên thể loại, hàng bìa sách.
final class FeaturedCardCell: UICollectionViewCell {
    static let reuseId = "FeaturedCardCell"
    static var coverCount: Int { return PadLayout.styled ? 6 : 4 }
    private let kicker = UILabel()
    private let titleLabel = UILabel()
    private let panel = UIView()
    private var covers: [CoverView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        let pad = PadLayout.styled
        kicker.font = AppFont.system(13, .semibold)
        kicker.textColor = Theme.secondaryText
        kicker.text = L("BỘ SƯU TẬP NỔI BẬT")
        titleLabel.font = UIFont(name: "Georgia-Bold", size: 27) ?? Theme.heavy(27)
        titleLabel.textColor = Theme.primaryText
        titleLabel.numberOfLines = 2
        if pad {
            kicker.attributedText = Theme.tracked(L("BỘ SƯU TẬP NỔI BẬT"), font: AppFont.font(13, .bold), em: 0.04,
                                                  color: Theme.primaryText.withAlphaComponent(0.66))
            titleLabel.font = UIFont(name: "Georgia-Bold", size: 32) ?? Theme.heavy(32)
            titleLabel.numberOfLines = 1
        }
        let corner: CGFloat = pad ? 22 : (Mat.active ? 24 : 16)
        panel.layer.cornerRadius = corner
        panel.clipsToBounds = true
        panel.backgroundColor = Theme.isDark ? UIColor(white: 1, alpha: pad ? 0.09 : 0.10) : UIColor(white: 0, alpha: 0.06)
        for v in [kicker, titleLabel, panel] { contentView.addSubview(v) }
        for _ in 0..<FeaturedCardCell.coverCount {
            let c = CoverView(frame: .zero)
            if pad { c.useFeaturedStyle() }
            panel.addSubview(c)
            covers.append(c)
        }
        panel.addGlassBorder(.radius(corner))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let isPad = PadLayout.styled
        kicker.frame = CGRect(x: 0, y: 0, width: w, height: isPad ? 16 : 18)
        titleLabel.frame = CGRect(x: 0, y: isPad ? 24 : 22, width: w, height: isPad ? 42 : 66)
        let top: CGFloat = isPad ? 80 : 96
        panel.frame = CGRect(x: 0, y: top, width: w, height: max(0, contentView.bounds.height - top))
        let gap: CGFloat = isPad ? 16 : 12, pad: CGFloat = isPad ? 16 : 14
        let count = CGFloat(covers.count)
        let cw = max(0, (w - pad * 2 - gap * (count - 1)) / count)
        let maxHeight = max(0, panel.bounds.height - pad * 2)
        for (i, c) in covers.enumerated() {
            c.frame = CGRect(x: pad + CGFloat(i) * (cw + gap), y: pad, width: cw, height: isPad ? min(200, maxHeight) : min(cw * 1.5, maxHeight))
        }
    }

    func configure(title: String, books: [OnlineBook]) {
        titleLabel.text = title
        for (i, c) in covers.enumerated() {
            c.clear()
            if i < books.count { c.isHidden = false; c.show(title: books[i].title, url: books[i].cover) } else { c.isHidden = true }
        }
    }
}

/// Dòng bảng chứa hàng ngang các thẻ nổi bật (cuộn từng thẻ).
final class FeaturedShelfCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegate {
    static let reuseId = "FeaturedShelfCell"
    /// iPad: thẻ 312 (nhãn + tên + khung 232) cộng đệm dưới 12.
    static var height: CGFloat { return PadLayout.styled ? 324 : 330 }

    private let collectionView: UICollectionView
    private var items: [(category: BookSources.Category, books: [OnlineBook])] = []
    var onSelect: ((BookSources.Category) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 16
        let inset: CGFloat = PadLayout.styled ? PadLayout.margin : 16
        layout.sectionInset = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.decelerationRate = .fast
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(FeaturedCardCell.self, forCellWithReuseIdentifier: FeaturedCardCell.reuseId)
        contentView.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: contentView.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func configure(items: [(category: BookSources.Category, books: [OnlineBook])]) {
        self.items = items
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        if PadLayout.styled {
            return CGSize(width: max(240, collectionView.bounds.width - PadLayout.margin * 2), height: FeaturedShelfCell.height - 12)
        }
        return CGSize(width: max(240, collectionView.bounds.width - 56), height: FeaturedShelfCell.height - 20)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { return items.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: FeaturedCardCell.reuseId, for: indexPath) as! FeaturedCardCell
        let item = items[indexPath.item]
        cell.configure(title: item.category.title, books: item.books)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        Haptics.tap()
        onSelect?(items[indexPath.item].category)
    }
}

extension FeaturedShelfCell: UICollectionViewDelegateFlowLayout {}

/// Lưới 2 cột của một thể loại: bìa, tên, tác giả và nút "ĐỌC".
final class BookGridCell: UICollectionViewCell {
    static let reuseId = "BookGridCell"
    private let cover = CoverView(frame: .zero)
    private let titleLabel = UILabel()
    private let authorLabel = UILabel()
    private let pill = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = Theme.bold(16)
        titleLabel.textColor = Theme.primaryText
        authorLabel.font = Theme.regular(14)
        authorLabel.textColor = Theme.secondaryText
        pill.text = L("ĐỌC")
        pill.font = AppFont.system(13, .heavy)
        pill.textAlignment = .center
        pill.layer.cornerRadius = 13
        pill.layer.borderWidth = 1.6
        for v in [cover, titleLabel, authorLabel, pill] { contentView.addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        cover.frame = CGRect(x: 0, y: 0, width: w, height: w * 1.5)
        titleLabel.frame = CGRect(x: 0, y: w * 1.5 + 10, width: w, height: 20)
        authorLabel.frame = CGRect(x: 0, y: w * 1.5 + 32, width: w, height: 18)
        pill.frame = CGRect(x: 0, y: w * 1.5 + 56, width: 56, height: 26)
    }

    func configure(_ b: OnlineBook) {
        cover.clear()
        cover.show(title: b.title, url: b.cover)
        titleLabel.text = b.title
        authorLabel.text = b.author.isEmpty ? b.source : b.author
        pill.textColor = Theme.accent
        pill.layer.borderColor = Theme.accent.cgColor
    }
}

/// Trang một thể loại: lưới các sách, bấm để đọc ngay, giữ lâu để chọn Đọc/Lưu.
final class BookGridViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private let books: [OnlineBook]
    private let collectionView: UICollectionView

    init(title: String, books: [OnlineBook]) {
        self.books = books
        let layout = UICollectionViewFlowLayout()
        let isPad = PadLayout.styled
        layout.minimumInteritemSpacing = isPad ? 18 : 16
        layout.minimumLineSpacing = isPad ? 26 : 22
        let side: CGFloat = isPad ? PadLayout.margin : 16
        layout.sectionInset = UIEdgeInsets(top: 12, left: side, bottom: 120, right: side)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        if PadLayout.styled { navigationItem.largeTitleDisplayMode = .always }
        collectionView.frame = view.bounds
        collectionView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(BookGridCell.self, forCellWithReuseIdentifier: BookGridCell.reuseId)
        view.addSubview(collectionView)
        collectionView.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held(_:))))
    }

    // Lúc trượt vào/ra nền phải đặc, trượt xong mới lộ gradient phía sau (giống các màn danh sách khác).
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        view.backgroundColor = Theme.background
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIView.animate(withDuration: 0.3) { self.view.backgroundColor = .clear }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        view.backgroundColor = Theme.background
    }

    @objc private func held(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let path = collectionView.indexPathForItem(at: g.location(in: collectionView)) else { return }
        Haptics.tap()
        BookDownloader.present(books[path.item], from: self)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { return books.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: BookGridCell.reuseId, for: indexPath) as! BookGridCell
        cell.configure(books[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        if PadLayout.styled {
            let columns: CGFloat = collectionView.bounds.width >= 1200 ? 6 : 5
            let w = max(1, floor((collectionView.bounds.width - PadLayout.margin * 2 - 18 * (columns - 1)) / columns))
            return CGSize(width: w, height: w * 1.5 + 90)
        }
        let w = floor((collectionView.bounds.width - 16 * 2 - 16) / 2)
        return CGSize(width: w, height: w * 1.5 + 90)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        Haptics.tap()
        BookDownloader.read(books[indexPath.item], from: self)
    }
}

/// Tab Sách kiểu Book Store: kệ của bạn, bộ sưu tập nổi bật, đề xuất hôm nay và các kệ theo thể loại (Việt Nam trước, quốc tế sau).
final class BooksViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private enum Shelf: Equatable { case reading, mine, featured, recommended, category(String) }

    private static let featuredIDs = ["vn-novel", "w-biography", "w-scifi"]

    // iPad dùng kiểu nhóm để tiêu đề mục cuộn theo nội dung (không dính ở đỉnh).
    private let tableView = UITableView(frame: .zero, style: PadLayout.styled ? .grouped : .plain)
    private let padHeader = UIView()
    private let padTitle = UILabel()
    private var recommended: [OnlineBook] = []
    private var recommendedState = L("Đang tải đề xuất…")
    private var categoryBooks: [String: [OnlineBook]] = [:]
    private var shelves: [Shelf] = [.recommended]

    private var reading: [BookRecord] { return BookStore.shared.books.filter { $0.progress > 0 && $0.progress < 0.99 } }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Sách")
        view.backgroundColor = .clear
        if PadLayout.styled {
            glassSideInset = PadLayout.margin
            navigationItem.largeTitleDisplayMode = .never
            navigationItem.titleView = UIView()   // tiêu đề 40 nằm ngay trong trang
        }
        setGlassBar(right: [
            Mat.active ? UIBarButtonItem(title: L("Mục"), style: .plain, target: self, action: #selector(showCategories))
                       : GlassBar.pill(title: L("Mục"), target: self, action: #selector(showCategories)),
            Mat.active ? UIBarButtonItem(title: L("Thêm sách"), style: .plain, target: self, action: #selector(pickBook))
                       : GlassBar.circle(icon: Icons.plus(20), accent: true, target: self, action: #selector(pickBook))
        ])

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(BookShelfCell.self, forCellReuseIdentifier: BookShelfCell.reuseId)
        tableView.register(FeaturedShelfCell.self, forCellReuseIdentifier: FeaturedShelfCell.reuseId)
        tableView.separatorStyle = .none
        tableView.tableFooterView = UIView()
        if PadLayout.styled {
            tableView.register(PadBookSkeletonCell.self, forCellReuseIdentifier: PadBookSkeletonCell.reuseId)
            tableView.estimatedRowHeight = 0
            tableView.estimatedSectionHeaderHeight = 0
            tableView.estimatedSectionFooterHeight = 0
            padHeader.addSubview(padTitle)
        }
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .booksChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .accentChanged, object: nil)
        loadRecommended()
        loadCategory(at: 0)
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutPadHeader()
    }

    private func layoutPadHeader() {
        let width = tableView.bounds.width
        guard PadLayout.styled, width > 1 else { return }
        padTitle.attributedText = Theme.tracked(L("Sách"), font: Theme.heavy(40), em: -0.04, color: Theme.primaryText)
        padTitle.frame = CGRect(x: PadLayout.margin, y: 12, width: width - PadLayout.margin * 2, height: 48)
        guard padHeader.frame.width != width || tableView.tableHeaderView !== padHeader else { return }
        padHeader.frame = CGRect(x: 0, y: 0, width: width, height: 72)
        tableView.tableHeaderView = padHeader
    }

    private var recommendedLoading: Bool { return recommendedState == L("Đang tải đề xuất…") }

    private func loadRecommended() {
        recommendedState = L("Đang tải đề xuất…")
        BookSources.recommended { [weak self] list in
            guard let self = self else { return }
            self.recommended = list
            if list.isEmpty { self.recommendedState = L("Không tải được đề xuất. Bấm vào đây để thử lại.") }
            self.reload()
        }
    }

    /// Tải lần lượt từng thể loại (không dồn một lúc) để không làm nghẽn mạng và các kệ hiện dần.
    private func loadCategory(at index: Int) {
        guard index < BookSources.categories.count else { return }
        let c = BookSources.categories[index]
        BookSources.books(in: c) { [weak self] list in
            guard let self = self else { return }
            self.categoryBooks[c.id] = list
            self.reload()
            self.loadCategory(at: index + 1)
        }
    }

    @objc private func reload() {
        var list: [Shelf] = []
        if !reading.isEmpty { list.append(.reading) }
        if !BookStore.shared.books.isEmpty { list.append(.mine) }
        if BooksViewController.featuredIDs.contains(where: { !(categoryBooks[$0] ?? []).isEmpty }) { list.append(.featured) }
        list.append(.recommended)
        for c in BookSources.categories where !(categoryBooks[c.id] ?? []).isEmpty { list.append(.category(c.id)) }
        shelves = list
        layoutPadHeader()
        tableView.reloadData()
    }

    @objc private func pickBook() {
        let picker = UIDocumentPickerViewController(documentTypes: ["org.idpf.epub-container", "com.adobe.pdf", "public.plain-text", "public.data"], in: .import)
        picker.delegate = self
        present(picker, animated: true, completion: nil)
    }

    @objc private func showCategories() {
        let sheet = UIAlertController(title: L("Mục"), message: nil, preferredStyle: .actionSheet)
        for c in BookSources.categories {
            sheet.addAction(UIAlertAction(title: c.title, style: .default) { [weak self] _ in self?.openGrid(c) })
        }
        sheet.addAction(UIAlertAction(title: L("Huỷ"), style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.maxX - 40, y: 60, width: 1, height: 1)
        present(sheet, animated: true, completion: nil)
    }

    private func openGrid(_ c: BookSources.Category) {
        guard let list = categoryBooks[c.id], !list.isEmpty else {
            Toast.show(L("Mục này đang tải, thử lại sau giây lát"))
            return
        }
        navigationController?.pushViewController(BookGridViewController(title: c.title, books: list), animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        var added = 0
        var failure: BookError?
        for url in urls {
            do { try BookStore.shared.add(from: url); added += 1 } catch let e as BookError { failure = e } catch { failure = .unreadable }
        }
        if added > 0 { Toast.show(Lf("Đã thêm %@ sách", added)) } else if let f = failure { Toast.show(f.message) }
    }

    private func records(for shelf: Shelf) -> [BookRecord] {
        return shelf == .reading ? reading : BookStore.shared.books
    }

    private func confirmDelete(_ book: BookRecord) {
        let sheet = UIAlertController(title: book.title, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: L("Mở để đọc"), style: .default) { [weak self] _ in
            guard let self = self else { return }
            BookReader.open(book, from: self)
        })
        sheet.addAction(UIAlertAction(title: L("Xoá sách"), style: .destructive) { _ in BookStore.shared.remove(book) })
        sheet.addAction(UIAlertAction(title: L("Huỷ"), style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(sheet, animated: true, completion: nil)
    }

    // MARK: - Bảng

    func numberOfSections(in tableView: UITableView) -> Int { return shelves.count }
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { return 1 }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        switch shelves[indexPath.section] {
        case .featured: return FeaturedShelfCell.height
        case .recommended where recommended.isEmpty:
            return PadLayout.styled && recommendedLoading ? PadBookSkeletonCell.height : 64
        default: return BookCardCell.size.height + (PadLayout.styled ? 12 : 8)
        }
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        if shelves[section] == .featured { return 0.01 }
        return PadLayout.styled ? 54 : 48
    }
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { return 0.01 }
    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { return UIView() }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let shelf = shelves[section]
        if shelf == .featured { return UIView() }
        if PadLayout.styled { return padSectionHeader(section) }
        let container = UIView()
        container.backgroundColor = .clear
        let label = UILabel()
        label.font = UIFont(name: "Georgia-Bold", size: 22) ?? Theme.heavy(22)
        label.textColor = Theme.primaryText
        label.frame = CGRect(x: 16, y: 12, width: tableView.bounds.width - 32, height: 30)
        label.autoresizingMask = [.flexibleWidth]
        switch shelf {
        case .reading: label.text = L("Đang đọc")
        case .mine: label.text = L("Sách của bạn")
        case .recommended: label.text = L("Đề xuất hôm nay")
        case .category(let id):
            let title = BookSources.categories.first { $0.id == id }?.title ?? ""
            let text = NSMutableAttributedString(string: title + "  ", attributes: [.foregroundColor: Theme.primaryText])
            text.append(NSAttributedString(string: "›", attributes: [.foregroundColor: Theme.secondaryText]))
            label.attributedText = text
            container.tag = section + 1
            container.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(headerTapped(_:))))
        case .featured: break
        }
        container.addSubview(label)
        return container
    }

    /// Tiêu đề mục iPad: chữ serif 24 ở lề 32, mũi tên cho thể loại, "Đang tải đề xuất…" ở bên phải.
    private func padSectionHeader(_ section: Int) -> UIView {
        let shelf = shelves[section]
        let width = tableView.bounds.width
        let margin = PadLayout.margin
        let container = UIView()
        container.backgroundColor = .clear
        let label = UILabel()
        label.font = UIFont(name: "Georgia-Bold", size: 24) ?? Theme.heavy(24)
        label.textColor = Theme.primaryText
        switch shelf {
        case .reading: label.text = L("Đang đọc")
        case .mine: label.text = L("Sách của bạn")
        case .recommended: label.text = L("Đề xuất hôm nay")
        case .category(let id): label.text = BookSources.categories.first { $0.id == id }?.title ?? ""
        case .featured: break
        }
        let labelWidth = min(ceil(label.sizeThatFits(CGSize(width: width, height: 30)).width), max(0, width - margin * 2 - 30))
        label.frame = CGRect(x: margin, y: 12, width: labelWidth, height: 30)
        container.addSubview(label)
        if case .category = shelf {
            let chevron = UIImageView(image: AndroidSectionHeader.chevronImage(color: Theme.primaryText))
            chevron.frame = CGRect(x: margin + labelWidth + 8, y: 18, width: 18, height: 18)
            container.addSubview(chevron)
            container.tag = section + 1
            container.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(headerTapped(_:))))
        }
        if shelf == .recommended && recommended.isEmpty && recommendedLoading {
            let state = UILabel()
            state.text = recommendedState
            state.font = AppFont.font(14, .semibold)
            state.textColor = Theme.primaryText.withAlphaComponent(0.66)
            state.textAlignment = .right
            let x = margin + labelWidth + 16
            state.frame = CGRect(x: x, y: 18, width: max(0, width - margin - x), height: 20)
            state.autoresizingMask = [.flexibleWidth]
            container.addSubview(state)
        }
        return container
    }

    @objc private func headerTapped(_ g: UITapGestureRecognizer) {
        guard let tag = g.view?.tag, tag >= 1, tag - 1 < shelves.count, case .category(let id) = shelves[tag - 1],
              let c = BookSources.categories.first(where: { $0.id == id }) else { return }
        openGrid(c)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let shelf = shelves[indexPath.section]
        switch shelf {
        case .featured:
            let cell = tableView.dequeueReusableCell(withIdentifier: FeaturedShelfCell.reuseId, for: indexPath) as! FeaturedShelfCell
            let items = BooksViewController.featuredIDs.compactMap { id -> (category: BookSources.Category, books: [OnlineBook])? in
                guard let c = BookSources.categories.first(where: { $0.id == id }), let list = categoryBooks[id], !list.isEmpty else { return nil }
                return (c, Array(list.prefix(FeaturedCardCell.coverCount)))
            }
            cell.configure(items: items)
            cell.onSelect = { [weak self] c in self?.openGrid(c) }
            return cell
        case .recommended where recommended.isEmpty:
            if PadLayout.styled && recommendedLoading {
                return tableView.dequeueReusableCell(withIdentifier: PadBookSkeletonCell.reuseId, for: indexPath)
            }
            let cell = tableView.dequeueReusableCell(withIdentifier: "state") ?? UITableViewCell(style: .default, reuseIdentifier: "state")
            cell.backgroundColor = .clear
            if PadLayout.styled { cell.indentationWidth = 16; cell.indentationLevel = 1 }
            cell.textLabel?.text = recommendedState
            cell.textLabel?.numberOfLines = 0
            cell.textLabel?.font = Theme.regular(15)
            cell.textLabel?.textColor = Theme.secondaryText
            return cell
        case .recommended, .category:
            let list: [OnlineBook]
            if case .category(let id) = shelf { list = Array((categoryBooks[id] ?? []).prefix(12)) } else { list = recommended }
            let cell = tableView.dequeueReusableCell(withIdentifier: BookShelfCell.reuseId, for: indexPath) as! BookShelfCell
            cell.configure(items: list.map { BookItem.online($0) })
            cell.onSelect = { [weak self] i in
                guard let self = self, i < list.count else { return }
                BookDownloader.read(list[i], from: self)
            }
            cell.onHold = { [weak self] i in
                guard let self = self, i < list.count else { return }
                BookDownloader.present(list[i], from: self)
            }
            return cell
        case .reading, .mine:
            let list = records(for: shelf)
            let cell = tableView.dequeueReusableCell(withIdentifier: BookShelfCell.reuseId, for: indexPath) as! BookShelfCell
            cell.configure(items: list.map { BookItem.mine($0) })
            cell.onSelect = { [weak self] i in
                guard let self = self, i < list.count else { return }
                BookReader.open(list[i], from: self)
            }
            cell.onHold = { [weak self] i in
                guard let self = self, i < list.count else { return }
                self.confirmDelete(list[i])
            }
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard shelves[indexPath.section] == .recommended, recommended.isEmpty,
              recommendedState != L("Đang tải đề xuất…") else { return }
        loadRecommended()
        reload()
    }
}

/// iPad: ba khung xám trong lúc tải "Đề xuất hôm nay" (đúng bản demo).
final class PadBookSkeletonCell: UITableViewCell {
    static let reuseId = "PadBookSkeletonCell"
    static let height: CGFloat = 120

    private var cards: [UIView] = []
    private var parts: [[UIView]] = []

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        for _ in 0..<3 {
            let card = UIView()
            card.backgroundColor = Theme.primaryText.withAlphaComponent(0.07)
            card.layer.cornerRadius = 14
            contentView.addSubview(card)
            let cover = UIView(), line1 = UIView(), line2 = UIView()
            cover.backgroundColor = Theme.primaryText.withAlphaComponent(0.12)
            cover.layer.cornerRadius = 8
            line1.backgroundColor = Theme.primaryText.withAlphaComponent(0.14)
            line1.layer.cornerRadius = 7
            line2.backgroundColor = Theme.primaryText.withAlphaComponent(0.10)
            line2.layer.cornerRadius = 6
            for v in [cover, line1, line2] { card.addSubview(v) }
            cards.append(card)
            parts.append([cover, line1, line2])
        }
        isAccessibilityElement = true
        accessibilityLabel = L("Đang tải đề xuất…")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let margin = PadLayout.margin, gap: CGFloat = 16
        let width = max(0, (contentView.bounds.width - margin * 2 - gap * 2) / 3)
        for (i, card) in cards.enumerated() {
            card.frame = CGRect(x: margin + CGFloat(i) * (width + gap), y: 0, width: width, height: 108)
            let cover = parts[i][0], line1 = parts[i][1], line2 = parts[i][2]
            cover.frame = CGRect(x: 6, y: 6, width: 64, height: 96)
            let x: CGFloat = 82
            let room = max(0, width - x - 6)
            line1.frame = CGRect(x: x, y: 36, width: room * 0.82, height: 14)
            line2.frame = CGRect(x: x, y: 60, width: room * 0.54, height: 12)
        }
    }
}
