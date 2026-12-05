import UIKit

final class BookRowCell: UITableViewCell {
    static let reuseId = "BookRowCell"
    private let tile = UIView()
    private let glyph = UIImageView(image: Icons.book(26).withRenderingMode(.alwaysTemplate))
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()
    private let bar = UIProgressView(progressViewStyle: .default)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectedBackgroundView = Theme.selectionView()
        tile.layer.cornerRadius = 8
        tile.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(tile)
        glyph.tintColor = .white
        glyph.contentMode = .scaleAspectFit
        glyph.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(glyph)
        titleLabel.font = Theme.bold(17)
        titleLabel.textColor = Theme.primaryText
        titleLabel.numberOfLines = 2
        detailLabel.font = Theme.regular(14)
        detailLabel.textColor = Theme.secondaryText
        bar.trackTintColor = Theme.separator
        let stack = UIStackView(arrangedSubviews: [titleLabel, detailLabel, bar])
        stack.axis = .vertical
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            tile.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            tile.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            tile.widthAnchor.constraint(equalToConstant: 44),
            tile.heightAnchor.constraint(equalToConstant: 60),
            glyph.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
            glyph.centerYAnchor.constraint(equalTo: tile.centerYAnchor),
            glyph.widthAnchor.constraint(equalToConstant: 26),
            glyph.heightAnchor.constraint(equalToConstant: 26),
            stack.leadingAnchor.constraint(equalTo: tile.trailingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    func configure(_ b: BookRecord) {
        titleLabel.text = b.title
        var parts = [b.format.label]
        if !b.author.isEmpty { parts.append(b.author) }
        if let s = b.source { parts.append(s) }
        detailLabel.text = parts.joined(separator: " · ")
        let hue = CGFloat(b.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
        tile.backgroundColor = UIColor(hue: hue, saturation: 0.5, brightness: Theme.isDark ? 0.55 : 0.7, alpha: 1)
        bar.progressTintColor = Theme.accent
        bar.isHidden = b.progress <= 0
        bar.progress = Float(b.progress)
    }
}

/// Tab Sách: danh sách sách đã nhập, mở để đọc, vuốt để xóa.
final class BooksViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()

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
        tableView.register(BookRowCell.self, forCellReuseIdentifier: BookRowCell.reuseId)
        tableView.rowHeight = 84
        tableView.separatorColor = Theme.separator
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 74, bottom: 0, right: 0)
        tableView.tableFooterView = UIView()
        view.addSubview(tableView)
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.text = L("Chưa có sách nào.\nBấm + để thêm tệp EPUB, TXT hoặc PDF, hoặc bấm \"Tìm sách\" để tải sách miễn phí.")
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.font = Theme.regular(16)
        emptyLabel.textColor = Theme.secondaryText
        view.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .booksChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .accentChanged, object: nil)
        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func reload() {
        emptyLabel.isHidden = !BookStore.shared.books.isEmpty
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

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return BookStore.shared.books.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: BookRowCell.reuseId, for: indexPath) as! BookRowCell
        cell.configure(BookStore.shared.books[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        BookReader.open(BookStore.shared.books[indexPath.row], from: self)
    }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        BookStore.shared.remove(BookStore.shared.books[indexPath.row])
    }
}
