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

/// Tab Sách: các kệ ngang giống Trang chủ — Đang đọc, Sách của bạn, Đề xuất hôm nay.
final class BooksViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private enum Shelf { case reading, mine, recommended }

    private let tableView = UITableView(frame: .zero, style: .plain)
    private var recommended: [OnlineBook] = []
    private var recommendedState = L("Đang tải đề xuất…")   // hiện khi chưa có danh sách
    private var shelves: [Shelf] = [.recommended]

    private var reading: [BookRecord] { return BookStore.shared.books.filter { $0.progress > 0 && $0.progress < 0.99 } }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Sách")
        view.backgroundColor = .clear
        setGlassBar(left: [Mat.active
            ? UIBarButtonItem(title: L("Tìm sách"), style: .plain, target: self, action: #selector(findBooks))
            : GlassBar.pill(title: L("Tìm sách"), target: self, action: #selector(findBooks))],
        right: [Mat.active
            ? UIBarButtonItem(title: L("Thêm sách"), style: .plain, target: self, action: #selector(pickBook))
            : GlassBar.circle(icon: Icons.plus(20), accent: true, target: self, action: #selector(pickBook))])

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(BookShelfCell.self, forCellReuseIdentifier: BookShelfCell.reuseId)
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

    @objc private func reload() {
        var list: [Shelf] = []
        if !reading.isEmpty { list.append(.reading) }
        if !BookStore.shared.books.isEmpty { list.append(.mine) }
        list.append(.recommended)
        shelves = list
        tableView.reloadData()
    }

    @objc private func findBooks() {
        RootViewController.shared?.openBookSearch()
    }

    @objc private func pickBook() {
        let picker = UIDocumentPickerViewController(documentTypes: ["org.idpf.epub-container", "com.adobe.pdf", "public.plain-text", "public.data"], in: .import)
        picker.delegate = self
        present(picker, animated: true, completion: nil)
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
        return shelves[indexPath.section] == .recommended && recommended.isEmpty ? 64 : BookCardCell.size.height + 8
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat { return 48 }
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { return 0.01 }
    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { return UIView() }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let container = UIView()
        container.backgroundColor = .clear
        let label = UILabel()
        label.font = Theme.heavy(22)
        label.textColor = Theme.primaryText
        switch shelves[section] {
        case .reading: label.text = L("Đang đọc")
        case .mine: label.text = L("Sách của bạn")
        case .recommended: label.text = L("Đề xuất hôm nay")
        }
        label.frame = CGRect(x: 16, y: 12, width: tableView.bounds.width - 32, height: 28)
        label.autoresizingMask = [.flexibleWidth]
        container.addSubview(label)
        return container
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let shelf = shelves[indexPath.section]
        if shelf == .recommended && recommended.isEmpty {
            let cell = tableView.dequeueReusableCell(withIdentifier: "state") ?? UITableViewCell(style: .default, reuseIdentifier: "state")
            cell.backgroundColor = .clear
            cell.textLabel?.text = recommendedState
            cell.textLabel?.numberOfLines = 0
            cell.textLabel?.font = Theme.regular(15)
            cell.textLabel?.textColor = Theme.secondaryText
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: BookShelfCell.reuseId, for: indexPath) as! BookShelfCell
        if shelf == .recommended {
            let list = recommended
            cell.configure(items: list.map { BookItem.online($0) })
            cell.onSelect = { [weak self] i in
                guard let self = self, i < list.count else { return }
                BookDownloader.confirm(list[i], from: self)
            }
            cell.onHold = nil
        } else {
            let list = records(for: shelf)
            cell.configure(items: list.map { BookItem.mine($0) })
            cell.onSelect = { [weak self] i in
                guard let self = self, i < list.count else { return }
                BookReader.open(list[i], from: self)
            }
            cell.onHold = { [weak self] i in
                guard let self = self, i < list.count else { return }
                self.confirmDelete(list[i])
            }
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard shelves[indexPath.section] == .recommended, recommended.isEmpty,
              recommendedState != L("Đang tải đề xuất…") else { return }
        loadRecommended()
        reload()
    }
}
