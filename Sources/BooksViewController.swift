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

    private static func hue(_ s: String) -> CGFloat {
        return CGFloat(s.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 360 }) / 360
    }

    /// Dòng sách đề xuất trên mạng: bấm để tải về.
    func configure(online b: OnlineBook) {
        titleLabel.text = b.title
        detailLabel.text = [b.author, b.source].filter { !$0.isEmpty }.joined(separator: " · ")
        tile.backgroundColor = UIColor(hue: BookRowCell.hue(b.title), saturation: 0.5, brightness: Theme.isDark ? 0.55 : 0.7, alpha: 1)
        bar.isHidden = true
        let icon = UIImageView(image: Icons.download(20).withRenderingMode(.alwaysTemplate))
        icon.tintColor = Theme.accent
        icon.frame = CGRect(x: 0, y: 0, width: 24, height: 24)
        accessoryView = icon
    }

    func configure(_ b: BookRecord) {
        accessoryView = nil
        titleLabel.text = b.title
        var parts = [b.format.label]
        if !b.author.isEmpty { parts.append(b.author) }
        if let s = b.source { parts.append(s) }
        detailLabel.text = parts.joined(separator: " · ")
        tile.backgroundColor = UIColor(hue: BookRowCell.hue(b.id), saturation: 0.5, brightness: Theme.isDark ? 0.55 : 0.7, alpha: 1)
        bar.progressTintColor = Theme.accent
        bar.isHidden = b.progress <= 0
        bar.progress = Float(b.progress)
    }
}

/// Tab Sách: sách của bạn + "Đề xuất hôm nay" (sách công cộng miễn phí, bấm để tải).
final class BooksViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private enum Section { case mine, recommended }

    private let tableView = UITableView(frame: .zero, style: .plain)
    private var recommended: [OnlineBook] = []
    private var recommendedState = L("Đang tải đề xuất…")   // hiện khi chưa có danh sách
    private var sections: [Section] = [.recommended]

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
        sections = BookStore.shared.books.isEmpty ? [.recommended] : [.mine, .recommended]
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

    // MARK: - Bảng

    func numberOfSections(in tableView: UITableView) -> Int { return sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch sections[section] {
        case .mine: return BookStore.shared.books.count
        case .recommended: return recommended.isEmpty ? 1 : recommended.count
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return sections[indexPath.section] == .recommended && recommended.isEmpty ? 64 : 84
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let box = UIView()
        box.backgroundColor = .clear
        let label = UILabel()
        label.font = Theme.heavy(20)
        label.textColor = Theme.primaryText
        label.text = sections[section] == .mine ? L("Sách của bạn") : L("Đề xuất hôm nay")
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -6)
        ])
        return box
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat { return 46 }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        switch sections[indexPath.section] {
        case .mine:
            let cell = tableView.dequeueReusableCell(withIdentifier: BookRowCell.reuseId, for: indexPath) as! BookRowCell
            cell.configure(BookStore.shared.books[indexPath.row])
            return cell
        case .recommended:
            if recommended.isEmpty {
                let cell = tableView.dequeueReusableCell(withIdentifier: "state") ?? UITableViewCell(style: .default, reuseIdentifier: "state")
                cell.backgroundColor = .clear
                cell.textLabel?.text = recommendedState
                cell.textLabel?.numberOfLines = 0
                cell.textLabel?.font = Theme.regular(15)
                cell.textLabel?.textColor = Theme.secondaryText
                cell.accessoryView = nil
                return cell
            }
            let cell = tableView.dequeueReusableCell(withIdentifier: BookRowCell.reuseId, for: indexPath) as! BookRowCell
            cell.configure(online: recommended[indexPath.row])
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section] {
        case .mine:
            BookReader.open(BookStore.shared.books[indexPath.row], from: self)
        case .recommended:
            if recommended.isEmpty {
                guard recommendedState != L("Đang tải đề xuất…") else { return }
                loadRecommended()
                reload()
            } else {
                BookDownloader.confirm(recommended[indexPath.row], from: self)
            }
        }
    }

    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return sections[indexPath.section] == .mine
    }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, sections[indexPath.section] == .mine else { return }
        BookStore.shared.remove(BookStore.shared.books[indexPath.row])
    }
}
