import UIKit

/// Một mục trên kệ sách: sách của bạn hoặc sách đề xuất trên mạng.
enum BookItem {
    case mine(BookRecord)
    case online(OnlineBook)
}

/// Thẻ sách trong hàng ngang: bìa + tên + tác giả (hoặc % đã đọc).
final class BookCardCell: UICollectionViewCell {
    static let reuseId = "BookCardCell"
    static let size = CGSize(width: 118, height: 250)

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
        layout.minimumLineSpacing = 14
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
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
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(imageView)
        fallback.numberOfLines = 5
        fallback.textAlignment = .center
        fallback.font = Theme.bold(13)
        fallback.textColor = .white
        fallback.frame = bounds.insetBy(dx: 6, dy: 6)
        fallback.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(fallback)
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
    private let kicker = UILabel()
    private let titleLabel = UILabel()
    private let panel = UIView()
    private var covers: [CoverView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        kicker.font = AppFont.system(13, .semibold)
        kicker.textColor = Theme.secondaryText
        kicker.text = L("BỘ SƯU TẬP NỔI BẬT")
        titleLabel.font = UIFont(name: "Georgia-Bold", size: 27) ?? Theme.heavy(27)
        titleLabel.textColor = Theme.primaryText
        titleLabel.numberOfLines = 2
        panel.layer.cornerRadius = Mat.active ? 24 : 16
        panel.clipsToBounds = true
        panel.backgroundColor = Theme.isDark ? UIColor(white: 1, alpha: 0.10) : UIColor(white: 0, alpha: 0.06)
        for v in [kicker, titleLabel, panel] { contentView.addSubview(v) }
        for _ in 0..<4 {
            let c = CoverView(frame: .zero)
            panel.addSubview(c)
            covers.append(c)
        }
        panel.addGlassBorder(.radius(Mat.active ? 24 : 16))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        kicker.frame = CGRect(x: 0, y: 0, width: w, height: 18)
        titleLabel.frame = CGRect(x: 0, y: 22, width: w, height: 66)
        panel.frame = CGRect(x: 0, y: 96, width: w, height: contentView.bounds.height - 96)
        let gap: CGFloat = 12, pad: CGFloat = 14
        let cw = (w - pad * 2 - gap * 3) / 4
        for (i, c) in covers.enumerated() {
            c.frame = CGRect(x: pad + CGFloat(i) * (cw + gap), y: pad, width: cw, height: min(cw * 1.5, panel.bounds.height - pad * 2))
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
    static let height: CGFloat = 330

    private let collectionView: UICollectionView
    private var items: [(category: BookSources.Category, books: [OnlineBook])] = []
    var onSelect: ((BookSources.Category) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 16
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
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
        layout.minimumInteritemSpacing = 16
        layout.minimumLineSpacing = 22
        layout.sectionInset = UIEdgeInsets(top: 12, left: 16, bottom: 120, right: 16)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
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

    private let tableView = UITableView(frame: .zero, style: .plain)
    private var recommended: [OnlineBook] = []
    private var recommendedState = L("Đang tải đề xuất…")
    private var categoryBooks: [String: [OnlineBook]] = [:]
    private var shelves: [Shelf] = [.recommended]

    private var reading: [BookRecord] { return BookStore.shared.books.filter { $0.progress > 0 && $0.progress < 0.99 } }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Sách")
        view.backgroundColor = .clear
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
        case .recommended: return recommended.isEmpty ? 64 : BookCardCell.size.height + 8
        default: return BookCardCell.size.height + 8
        }
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return shelves[section] == .featured ? 0.01 : 48
    }
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { return 0.01 }
    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { return UIView() }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let shelf = shelves[section]
        if shelf == .featured { return UIView() }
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
                return (c, Array(list.prefix(4)))
            }
            cell.configure(items: items)
            cell.onSelect = { [weak self] c in self?.openGrid(c) }
            return cell
        case .recommended where recommended.isEmpty:
            let cell = tableView.dequeueReusableCell(withIdentifier: "state") ?? UITableViewCell(style: .default, reuseIdentifier: "state")
            cell.backgroundColor = .clear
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
