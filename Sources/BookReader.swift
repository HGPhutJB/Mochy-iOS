import UIKit
import WebKit
import PDFKit

// MARK: - Tùy chọn đọc

enum ReaderPrefs {
    private static let d = UserDefaults.standard
    static var size: Int {
        get { let v = d.integer(forKey: "reader.size"); return v == 0 ? 88 : min(220, max(60, v)) }   // mặc định nhỏ gọn hơn (88%) để mỗi trang chứa được nhiều chữ
        set { d.set(min(220, max(60, newValue)), forKey: "reader.size") }
    }
    /// Lật trang ngang (vuốt phải→trái để sang trang) hay cuộn dọc kiểu cũ.
    static var paged: Bool {
        get { return d.object(forKey: "reader.paged") as? Bool ?? true }
        set { d.set(newValue, forKey: "reader.paged") }
    }
    static var family: Int {
        get { return min(families.count - 1, max(0, d.integer(forKey: "reader.family"))) }
        set { d.set(newValue, forKey: "reader.family") }
    }
    /// 0 tự động theo giao diện, 1 sáng, 2 sepia, 3 tối.
    static var theme: Int {
        get { return min(3, max(0, d.integer(forKey: "reader.theme"))) }
        set { d.set(newValue, forKey: "reader.theme") }
    }
    /// Ngôn ngữ đích của nút Dịch (mặc định tiếng Việt).
    static var lang: String {
        get { return d.string(forKey: "reader.lang") ?? "vi" }
        set { d.set(newValue, forKey: "reader.lang") }
    }
    static var langName: String { return TranslateSettings.languages.first { $0.code == lang }?.name ?? lang }
    static let families: [(name: String, css: String)] = [
        ("Hệ thống", "-apple-system, Helvetica, sans-serif"),
        ("Georgia", "Georgia, 'Times New Roman', serif"),
        ("Palatino", "Palatino, 'Palatino Linotype', serif"),
        ("Courier", "Courier, monospace")
    ]
    static let themeNames = ["Tự động", "Sáng", "Sepia", "Tối"]

    struct Palette { let bg: String; let fg: String; let link: String; let dark: Bool }
    static var palette: Palette {
        switch theme {
        case 1: return Palette(bg: "#ffffff", fg: "#111111", link: "#0a60d0", dark: false)
        case 2: return Palette(bg: "#f4ecd8", fg: "#5b4636", link: "#8a4b12", dark: false)
        case 3: return Palette(bg: "#121212", fg: "#d0d0d0", link: "#6aa9ff", dark: true)
        default: return Theme.isDark ? Palette(bg: "#121212", fg: "#d0d0d0", link: "#6aa9ff", dark: true)
                                     : Palette(bg: "#ffffff", fg: "#111111", link: "#0a60d0", dark: false)
        }
    }

    static func color(_ hex: String) -> UIColor {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return UIColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static var css: String {
        let p = palette
        let fam = families[family].css
        let common = """
        html{-webkit-text-size-adjust:\(size)% !important;background:\(p.bg) !important;}
        body *{color:inherit !important;background-color:transparent !important;font-family:inherit !important;}
        a,a *{color:\(p.link) !important;}
        """
        if !paged {
            return common + """
            body{background:\(p.bg) !important;color:\(p.fg) !important;font-family:\(fam) !important;line-height:1.5 !important;\
            padding:12px 18px 40px 18px !important;margin:0 auto !important;max-width:42em !important;word-wrap:break-word;}
            img,svg,video{max-width:100% !important;height:auto !important;}
            """
        }
        // Lật trang: chia nội dung thành các cột rộng đúng bằng màn hình (mỗi cột = một trang), cuộn ngang từng trang.
        return common + """
        html{height:100% !important;}
        body{background:\(p.bg) !important;color:\(p.fg) !important;font-family:\(fam) !important;line-height:1.5 !important;\
        box-sizing:border-box !important;margin:0 0 0 18px !important;padding:10px 0 !important;max-width:none !important;\
        width:calc(100vw - 36px) !important;height:100vh !important;\
        -webkit-column-width:calc(100vw - 36px) !important;column-width:calc(100vw - 36px) !important;\
        -webkit-column-gap:36px !important;column-gap:36px !important;-webkit-column-fill:auto !important;column-fill:auto !important;\
        text-align:justify !important;-webkit-hyphens:auto !important;hyphens:auto !important;word-spacing:-0.04em !important;word-wrap:break-word;}
        p{margin:0 0 .6em !important;orphans:2;widows:2;}
        img,svg,video{max-width:100% !important;max-height:calc(100vh - 30px) !important;width:auto !important;height:auto !important;\
        object-fit:contain;-webkit-column-break-inside:avoid;break-inside:avoid;}
        h1,h2,h3,h4,h5,h6{-webkit-column-break-after:avoid;break-after:avoid;}
        """
    }
}

private func jsString(_ s: String) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: [s], options: []),
          let text = String(data: data, encoding: .utf8) else { return "\"\"" }
    return String(text.dropFirst().dropLast())
}

private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

// MARK: - Mở sách

/// Khung chứa trình đọc: thanh điều hướng thường (không phải kính) để màu theo nền sách.
final class ReaderNavigationController: UINavigationController {
    override var childForStatusBarStyle: UIViewController? { return topViewController }
}

enum BookReader {
    private static var opening = false

    static func open(_ record: BookRecord, from presenter: UIViewController) {
        guard !opening else { return }
        let store = BookStore.shared
        switch record.format {
        case .pdf:
            guard let doc = PDFDocument(url: store.fileURL(record)), !doc.isLocked else {
                Toast.show(L("Không mở được sách này")); return
            }
            show(PDFReaderViewController(record: record, document: doc), from: presenter, id: record.id)
        case .epub, .txt:
            opening = true
            Toast.show(L("Đang mở sách…"))
            DispatchQueue.global(qos: .userInitiated).async {
                let book = record.format == .epub ? EPUBLoader.load(record: record, store: store)
                                                  : TextLoader.load(record: record, store: store)
                DispatchQueue.main.async {
                    opening = false
                    guard let book = book else { Toast.show(L("Không mở được sách này")); return }
                    store.setChapters(id: record.id, count: book.spine.count)
                    let fresh = store.book(id: record.id) ?? record
                    show(WebReaderViewController(record: fresh, book: book), from: presenter, id: record.id)
                }
            }
        }
    }

    private static func show(_ vc: UIViewController, from presenter: UIViewController, id: String) {
        BookStore.shared.touch(id: id)
        let nav = ReaderNavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .fullScreen
        presenter.present(nav, animated: true, completion: nil)
    }

    static func styleBars(of nav: UINavigationController?, bg: UIColor, fg: UIColor, dark: Bool) {
        guard let nav = nav else { return }
        nav.navigationBar.isTranslucent = false
        nav.navigationBar.barTintColor = bg
        nav.navigationBar.tintColor = Theme.accent
        nav.navigationBar.titleTextAttributes = [.foregroundColor: fg]
        nav.navigationBar.barStyle = dark ? .black : .default
        nav.toolbar.isTranslucent = false
        nav.toolbar.barTintColor = bg
        nav.toolbar.tintColor = Theme.accent
        nav.toolbar.barStyle = dark ? .black : .default
    }

    /// Nút thanh công cụ dạng icon (iOS 12 không có SF Symbols nên dùng bộ icon của app).
    static func iconItem(_ image: UIImage, label: String, target: Any?, action: Selector) -> UIBarButtonItem {
        let item = UIBarButtonItem(image: image, style: .plain, target: target, action: action)
        item.accessibilityLabel = label
        return item
    }

    /// Mã băm ổn định (khác `hashValue`, không đổi giữa các lần mở app) để đặt tên bộ nhớ đệm bản dịch.
    static func stableHash(_ s: String) -> String {
        var h: UInt64 = 5381
        for u in s.unicodeScalars { h = (h &* 33) &+ UInt64(u.value) }
        return String(h, radix: 16)
    }

    static func hex(_ c: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02x%02x%02x", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

/// Thanh "đang nghe" ở giữa thanh dưới: ảnh bìa, tên bài, ca sĩ và nút phát/tạm dừng.
final class ReaderNowPlayingView: UIView {
    private let art = UIImageView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let playButton = UIButton(type: .system)
    private var fg = UIColor.black

    override init(frame: CGRect) {
        super.init(frame: frame)
        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        art.layer.cornerRadius = 6
        titleLabel.font = Theme.bold(13)
        artistLabel.font = Theme.regular(11)
        playButton.addTarget(self, action: #selector(toggle), for: .touchUpInside)
        for v in [art, titleLabel, artistLabel, playButton] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            art.leadingAnchor.constraint(equalTo: leadingAnchor),
            art.centerYAnchor.constraint(equalTo: centerYAnchor),
            art.widthAnchor.constraint(equalToConstant: 34),
            art.heightAnchor.constraint(equalToConstant: 34),
            playButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            playButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            playButton.widthAnchor.constraint(equalToConstant: 40),
            playButton.heightAnchor.constraint(equalToConstant: 40),
            titleLabel.leadingAnchor.constraint(equalTo: art.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: playButton.leadingAnchor, constant: -6),
            titleLabel.bottomAnchor.constraint(equalTo: centerYAnchor, constant: 1),
            artistLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            artistLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            artistLabel.topAnchor.constraint(equalTo: centerYAnchor, constant: 1),
            heightAnchor.constraint(equalToConstant: 44)
        ])
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: .playerStateChanged, object: nil)
        update()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    deinit { NotificationCenter.default.removeObserver(self) }

    func apply(fg: UIColor) {
        self.fg = fg
        titleLabel.textColor = fg
        artistLabel.textColor = fg.withAlphaComponent(0.6)
        update()
    }

    @objc private func toggle() {
        guard PlayerEngine.shared.currentSong != nil else { return }
        Haptics.tap()
        PlayerEngine.shared.togglePlayPause()
    }

    @objc private func update() {
        let engine = PlayerEngine.shared
        guard let song = engine.currentSong else {
            art.image = Icons.music(20)
            art.tintColor = fg.withAlphaComponent(0.5)
            art.contentMode = .center
            art.backgroundColor = fg.withAlphaComponent(0.1)
            titleLabel.text = L("Chưa phát nhạc")
            artistLabel.text = ""
            playButton.isHidden = true
            return
        }
        playButton.isHidden = false
        titleLabel.text = song.title
        artistLabel.text = engine.isLoading ? L("Đang tải…") : song.artist
        art.contentMode = .scaleAspectFill
        art.backgroundColor = fg.withAlphaComponent(0.1)
        art.image = engine.artwork
        playButton.setImage(engine.isPlaying ? Icons.pause(22) : Icons.play(22), for: .normal)
        playButton.tintColor = Theme.accent
    }
}

// MARK: - Mục lục + đánh dấu trang

final class ReaderListViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let toc: [TOCItem]
    private var marks: [BookBookmark]
    private let onToc: (TOCItem) -> Void
    private let onMark: (BookBookmark) -> Void
    private let onDeleteMark: (Int) -> Void
    private let segment = UISegmentedControl(items: [L("Mục lục"), L("Đánh dấu")])
    private let table = UITableView(frame: .zero, style: .plain)
    private let empty = UILabel()

    init(toc: [TOCItem], marks: [BookBookmark], onToc: @escaping (TOCItem) -> Void,
         onMark: @escaping (BookBookmark) -> Void, onDeleteMark: @escaping (Int) -> Void) {
        self.toc = toc; self.marks = marks
        self.onToc = onToc; self.onMark = onMark; self.onDeleteMark = onDeleteMark
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        segment.selectedSegmentIndex = 0
        segment.tintColor = Theme.accent
        segment.addTarget(self, action: #selector(reload), for: .valueChanged)
        navigationItem.titleView = segment
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L("Đóng"), style: .done, target: self, action: #selector(close))
        table.frame = view.bounds
        table.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        table.backgroundColor = .clear
        table.separatorColor = Theme.separator
        table.dataSource = self
        table.delegate = self
        table.tableFooterView = UIView()
        view.addSubview(table)
        empty.frame = view.bounds.insetBy(dx: 30, dy: 0)
        empty.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        empty.textAlignment = .center
        empty.numberOfLines = 0
        empty.font = Theme.regular(15)
        empty.textColor = Theme.secondaryText
        view.addSubview(empty)
        reload()
    }

    @objc private func close() { dismiss(animated: true, completion: nil) }

    @objc private func reload() {
        let showingToc = segment.selectedSegmentIndex == 0
        let count = showingToc ? toc.count : marks.count
        empty.text = showingToc ? L("Sách này không có mục lục") : L("Chưa có đánh dấu trang. Bấm \"Đánh dấu\" ở thanh dưới khi đang đọc.")
        empty.isHidden = count > 0
        table.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return segment.selectedSegmentIndex == 0 ? toc.count : marks.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "c") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "c")
        Theme.style(cell: cell, grouped: false)
        cell.backgroundColor = .clear
        cell.textLabel?.numberOfLines = 2
        if segment.selectedSegmentIndex == 0 {
            cell.textLabel?.text = toc[indexPath.row].title
            cell.detailTextLabel?.text = nil
        } else {
            let m = marks[indexPath.row]
            cell.textLabel?.text = m.label
            let f = DateFormatter()
            f.dateStyle = .medium
            f.timeStyle = .short
            cell.detailTextLabel?.text = f.string(from: m.date)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if segment.selectedSegmentIndex == 0 {
            let item = toc[indexPath.row]
            dismiss(animated: true) { self.onToc(item) }
        } else {
            let m = marks[indexPath.row]
            dismiss(animated: true) { self.onMark(m) }
        }
    }

    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return segment.selectedSegmentIndex == 1
    }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, segment.selectedSegmentIndex == 1 else { return }
        marks.remove(at: indexPath.row)
        onDeleteMark(indexPath.row)
        tableView.deleteRows(at: [indexPath], with: .automatic)
        empty.isHidden = !marks.isEmpty
    }
}

// MARK: - Cỡ chữ, phông, nền

final class ReaderSettingsViewController: UIViewController {
    var onChange: (() -> Void)?
    private let sizeLabel = UILabel()
    private let langButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.cellBackground
        preferredContentSize = CGSize(width: 300, height: 310)

        let theme = UISegmentedControl(items: ReaderPrefs.themeNames.map { L($0) })
        theme.selectedSegmentIndex = ReaderPrefs.theme
        theme.tintColor = Theme.accent
        theme.addTarget(self, action: #selector(themeChanged(_:)), for: .valueChanged)

        let family = UISegmentedControl(items: ReaderPrefs.families.map { L($0.name) })
        family.selectedSegmentIndex = ReaderPrefs.family
        family.tintColor = Theme.accent
        family.addTarget(self, action: #selector(familyChanged(_:)), for: .valueChanged)

        let smaller = UIButton(type: .system)
        smaller.setTitle("A−", for: .normal)
        smaller.titleLabel?.font = Theme.bold(18)
        smaller.tintColor = Theme.accent
        smaller.addTarget(self, action: #selector(smallerTapped), for: .touchUpInside)
        let bigger = UIButton(type: .system)
        bigger.setTitle("A+", for: .normal)
        bigger.titleLabel?.font = Theme.bold(24)
        bigger.tintColor = Theme.accent
        bigger.addTarget(self, action: #selector(biggerTapped), for: .touchUpInside)
        sizeLabel.textAlignment = .center
        sizeLabel.font = Theme.regular(16)
        sizeLabel.textColor = Theme.primaryText
        updateSize()
        let sizeRow = UIStackView(arrangedSubviews: [smaller, sizeLabel, bigger])
        sizeRow.distribution = .fillEqually

        langButton.titleLabel?.font = Theme.bold(15)
        langButton.tintColor = Theme.accent
        langButton.addTarget(self, action: #selector(pickLanguage), for: .touchUpInside)
        updateLang()

        let pagedLabel = UILabel()
        pagedLabel.text = L("Lật trang (vuốt ngang)")
        pagedLabel.font = Theme.bold(15)
        pagedLabel.textColor = Theme.primaryText
        let pagedSwitch = UISwitch()
        pagedSwitch.isOn = ReaderPrefs.paged
        pagedSwitch.onTintColor = Theme.accent
        pagedSwitch.addTarget(self, action: #selector(pagedChanged(_:)), for: .valueChanged)
        let pagedRow = UIStackView(arrangedSubviews: [pagedLabel, UIView(), pagedSwitch])
        pagedRow.alignment = .center

        let stack = UIStackView(arrangedSubviews: [theme, family, sizeRow, pagedRow, langButton])
        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func updateSize() { sizeLabel.text = "\(ReaderPrefs.size)%" }
    private func updateLang() { langButton.setTitle(Lf("Dịch sang: %@", ReaderPrefs.langName), for: .normal) }

    @objc private func pickLanguage() {
        let sheet = UIAlertController(title: L("Dịch sang"), message: nil, preferredStyle: .actionSheet)
        for l in TranslateSettings.languages {
            sheet.addAction(UIAlertAction(title: l.name, style: .default) { [weak self] _ in
                ReaderPrefs.lang = l.code
                self?.updateLang()
            })
        }
        sheet.addAction(UIAlertAction(title: L("Huỷ"), style: .cancel, handler: nil))
        sheet.popoverPresentationController?.sourceView = langButton
        sheet.popoverPresentationController?.sourceRect = langButton.bounds
        present(sheet, animated: true, completion: nil)
    }

    @objc private func pagedChanged(_ s: UISwitch) { ReaderPrefs.paged = s.isOn; onChange?() }
    @objc private func themeChanged(_ s: UISegmentedControl) { ReaderPrefs.theme = s.selectedSegmentIndex; onChange?() }
    @objc private func familyChanged(_ s: UISegmentedControl) { ReaderPrefs.family = s.selectedSegmentIndex; onChange?() }
    @objc private func smallerTapped() { ReaderPrefs.size -= 10; updateSize(); onChange?() }
    @objc private func biggerTapped() { ReaderPrefs.size += 10; updateSize(); onChange?() }
}

// MARK: - Trình đọc EPUB / TXT

final class WebReaderViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler, UIPopoverPresentationControllerDelegate {
    private let recordID: String
    private let book: WebBook
    private var chapter: Int
    private var fraction: Double
    private var pendingFraction: Double?
    private var pendingAnchor: String?
    private var webView: WKWebView!
    private var settingsButton: UIBarButtonItem!
    private var saveItem: UIBarButtonItem?
    private var isTemporary: Bool
    private let nowPlaying = ReaderNowPlayingView()
    private var nowPlayingWidth: NSLayoutConstraint?
    private var translateMode = false
    private var translating = false

    init(record: BookRecord, book: WebBook) {
        recordID = record.id
        isTemporary = record.temporary
        self.book = book
        chapter = min(max(0, record.chapter), book.spine.count - 1)
        fraction = record.fraction
        pendingFraction = record.fraction
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override var preferredStatusBarStyle: UIStatusBarStyle { return ReaderPrefs.palette.dark ? .lightContent : .default }

    override func viewDidLoad() {
        super.viewDidLoad()
        let config = WKWebViewConfiguration()
        config.userContentController.add(WeakScriptHandler(self), name: "prog")
        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        // Khung đọc nằm gọn giữa hai thanh (không để nội dung chui xuống dưới), để mỗi trang cao đúng bằng khung nhìn.
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: g.topAnchor),
            webView.bottomAnchor.constraint(equalTo: g.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.panGestureRecognizer.addTarget(self, action: #selector(pageSwipe(_:)))
        configurePaging()

        let closeItem = BookReader.iconItem(Icons.close(22), label: L("Đóng"), target: self, action: #selector(close))
        let markItem = BookReader.iconItem(Icons.bookmark(22), label: L("Đánh dấu"), target: self, action: #selector(addMark))
        navigationItem.leftBarButtonItems = [closeItem, markItem]
        settingsButton = BookReader.iconItem(Icons.textSize(24), label: L("Cỡ chữ và giao diện"), target: self, action: #selector(showSettings))
        let listItem = BookReader.iconItem(Icons.queue(22), label: L("Mục lục"), target: self, action: #selector(showList))
        let translateItem = BookReader.iconItem(Icons.translate(24), label: L("Dịch"), target: self, action: #selector(translateTapped))
        var right = [listItem, settingsButton!, translateItem]
        if isTemporary {
            let save = BookReader.iconItem(Icons.download(22), label: L("Lưu"), target: self, action: #selector(keepBook))
            saveItem = save
            right.append(save)
        }
        navigationItem.rightBarButtonItems = right
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let npItem = UIBarButtonItem(customView: nowPlaying)
        nowPlayingWidth = nowPlaying.widthAnchor.constraint(equalToConstant: 200)
        nowPlayingWidth?.isActive = true
        toolbarItems = [BookReader.iconItem(Icons.back(22), label: L("Trước"), target: self, action: #selector(prevChapter)), flex,
                        npItem, flex,
                        BookReader.iconItem(Icons.forward(22), label: L("Sau"), target: self, action: #selector(nextChapter))]
        applyTheme()
        installScripts()
        loadChapter()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(false, animated: false)
        applyTheme()
    }

    // MARK: Lật trang

    private var swipeStart: (atStart: Bool, atEnd: Bool)?

    private func configurePaging() {
        let sv = webView.scrollView
        let paged = ReaderPrefs.paged
        sv.isPagingEnabled = paged
        sv.alwaysBounceVertical = !paged
        sv.alwaysBounceHorizontal = paged
        sv.showsHorizontalScrollIndicator = false
        sv.showsVerticalScrollIndicator = !paged
        sv.isDirectionalLockEnabled = paged
    }

    /// Vuốt ngang quá mép chương: sang chương kế (vuốt phải→trái ở trang cuối) hoặc chương trước (vuốt trái→phải ở trang đầu).
    @objc private func pageSwipe(_ g: UIPanGestureRecognizer) {
        guard ReaderPrefs.paged else { return }
        let sv = webView.scrollView
        switch g.state {
        case .began:
            swipeStart = (sv.contentOffset.x <= 2, sv.contentOffset.x >= sv.contentSize.width - sv.bounds.width - 2)
        case .ended:
            defer { swipeStart = nil }
            guard let st = swipeStart else { return }
            let dx = g.translation(in: view).x, vx = g.velocity(in: view).x
            if st.atEnd, dx < -50 || vx < -450 { go(to: chapter + 1) }
            else if st.atStart, dx > 50 || vx > 450 { go(to: chapter - 1, fraction: 1) }
        default: break
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isBeingDismissed || navigationController?.isBeingDismissed == true { BookStore.shared.saveNow() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        nowPlayingWidth?.constant = max(140, view.bounds.width - 150)
    }

    deinit { webView?.configuration.userContentController.removeScriptMessageHandler(forName: "prog") }

    // MARK: Giao diện

    private func applyTheme() {
        let p = ReaderPrefs.palette
        let bg = ReaderPrefs.color(p.bg), fg = ReaderPrefs.color(p.fg)
        view.backgroundColor = bg
        webView?.backgroundColor = bg
        webView?.scrollView.backgroundColor = bg
        BookReader.styleBars(of: navigationController, bg: bg, fg: fg, dark: p.dark)
        nowPlaying.apply(fg: fg)
        setNeedsStatusBarAppearanceUpdate()
        updateTitle()
    }

    private func installScripts() {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        let start = """
        (function(){
          window.mochyPaged=\(ReaderPrefs.paged ? "true" : "false");
          window.mochyApply=function(css){var s=document.getElementById('mochy-style');
            if(!s){s=document.createElement('style');s.id='mochy-style';(document.head||document.documentElement).appendChild(s);}
            s.textContent=css;};
          window.mochyApply(\(jsString(ReaderPrefs.css)));
          window.mochyTrStyle=function(c){var s=document.getElementById('mochy-tr-style');
            if(!s){s=document.createElement('style');s.id='mochy-tr-style';(document.head||document.documentElement).appendChild(s);}
            s.textContent='.mochy-tr{color:'+c+' !important;font-size:.92em;margin:.35em 0 .9em;opacity:.95;text-indent:0;}';};
          window.mochyTrStyle(\(jsString(BookReader.hex(Theme.accent))));
          window.mochyShowAll=function(a){var els=document.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li,blockquote,dd,dt,figcaption');
            a.forEach(function(x){var e=els[x[0]];if(!e||!x[1])return;
              var d=document.createElement('div');d.className='mochy-tr';d.textContent=x[1];
              if(e.tagName==='LI'){e.appendChild(d);}else{e.parentNode.insertBefore(d,e.nextSibling);}
              e.setAttribute('data-tr','1');});};
          window.mochyDone=function(a){var els=document.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li,blockquote,dd,dt,figcaption');
            a.forEach(function(i){if(els[i])els[i].setAttribute('data-tr','1');});};
          window.mochyReset=function(a){var els=document.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li,blockquote,dd,dt,figcaption');
            a.forEach(function(i){if(els[i])els[i].removeAttribute('data-tr');});};
          window.mochyClear=function(){var n=document.querySelectorAll('.mochy-tr');
            for(var i=0;i<n.length;i++){n[i].parentNode.removeChild(n[i]);}
            var m=document.querySelectorAll('[data-tr]');for(var j=0;j<m.length;j++){m[j].removeAttribute('data-tr');}};
          var t=null;
          function rep(){
            if(window.mochyPaged){var m=document.documentElement.scrollWidth-window.innerWidth;
              window.webkit.messageHandlers.prog.postMessage(m>0?Math.min(1,Math.max(0,window.scrollX/m)):0);return;}
            var h=document.documentElement.scrollHeight-window.innerHeight;
            window.webkit.messageHandlers.prog.postMessage(h>0?Math.min(1,Math.max(0,window.scrollY/h)):0);}
          window.addEventListener('scroll',function(){if(t)return;t=setTimeout(function(){t=null;rep();},250);},{passive:true});
          // Chạm mép trái/phải trang để lật; ở trang đầu/cuối thì sang chương trước/sau.
          document.addEventListener('click',function(e){
            if(!window.mochyPaged)return;
            if(window.getSelection&&String(window.getSelection()).length)return;
            var n=e.target;while(n&&n!==document){if(n.tagName==='A')return;n=n.parentNode;}
            var w=window.innerWidth,x=e.clientX,cur=Math.round(window.scrollX/w),pages=Math.max(1,Math.round(document.documentElement.scrollWidth/w));
            if(x>w*0.72){if(cur<pages-1)window.scrollTo((cur+1)*w,0);else window.webkit.messageHandlers.prog.postMessage('next');}
            else if(x<w*0.28){if(cur>0)window.scrollTo((cur-1)*w,0);else window.webkit.messageHandlers.prog.postMessage('prev');}
          },false);
        })();
        """
        let end = """
        (function(){if(!document.querySelector('meta[name=viewport]')){var m=document.createElement('meta');
          m.name='viewport';m.content='width=device-width, initial-scale=1';
          (document.head||document.documentElement).appendChild(m);}})();
        """
        ucc.addUserScript(WKUserScript(source: start, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.addUserScript(WKUserScript(source: end, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    }

    private func settingsChanged() {
        installScripts()
        applyTheme()
        configurePaging()
        let f = fraction
        webView.evaluateJavaScript("window.mochyPaged=\(ReaderPrefs.paged ? "true" : "false");window.mochyApply && window.mochyApply(\(jsString(ReaderPrefs.css)))", completionHandler: nil)
        // Đổi cỡ chữ/kiểu làm số trang thay đổi: giữ nguyên vị trí đang đọc theo tỉ lệ.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.scrollToFraction(f) }
    }

    private func updateTitle() {
        let total = Double(book.spine.count)
        let pct = Int(min(1, (Double(chapter) + fraction) / max(1, total)) * 100)
        navigationItem.title = "\(pct)%"
    }

    // MARK: Điều hướng

    private func loadChapter() {
        webView.loadFileURL(book.spine[chapter], allowingReadAccessTo: book.root)
    }

    private func go(to index: Int, fraction f: Double = 0, anchor: String? = nil) {
        guard index >= 0, index < book.spine.count else { return }
        if index == chapter, webView.url != nil {
            if let a = anchor { scrollToAnchor(a) } else { scrollToFraction(f) }
            return
        }
        chapter = index
        fraction = f
        pendingFraction = anchor == nil ? f : nil
        pendingAnchor = anchor
        BookStore.shared.setProgress(id: recordID, chapter: chapter, fraction: fraction)
        updateTitle()
        loadChapter()
    }

    private func scrollToAnchor(_ a: String) {
        webView.evaluateJavaScript("(function(a){var e=document.getElementById(a)||document.getElementsByName(a)[0];if(!e)return;if(window.mochyPaged){var w=window.innerWidth,r=e.getBoundingClientRect();window.scrollTo(Math.floor((r.left+window.scrollX)/w)*w,0);}else{e.scrollIntoView();}})(\(jsString(a)))", completionHandler: nil)
    }

    private func scrollToFraction(_ f: Double) {
        webView.evaluateJavaScript("(function(f){if(window.mochyPaged){var w=window.innerWidth,n=Math.max(1,Math.round(document.documentElement.scrollWidth/w)),p=Math.min(n-1,Math.max(0,Math.round(f*(n-1))));window.scrollTo(p*w,0);return;}var h=document.documentElement.scrollHeight-window.innerHeight;window.scrollTo(0,h>0?h*f:0);})(\(f))", completionHandler: nil)
    }

    @objc private func close() {
        BookStore.shared.saveNow()
        let id = recordID
        dismiss(animated: true) { BookStore.shared.discardTemporary(id: id) }
    }

    @objc private func keepBook() {
        BookStore.shared.keep(id: recordID)
        isTemporary = false
        navigationItem.rightBarButtonItems = navigationItem.rightBarButtonItems?.filter { $0 !== saveItem }
        Toast.show(L("Đã thêm vào Sách"))
    }

    // MARK: Dịch

    @objc private func translateTapped() {
        webView.evaluateJavaScript("window.getSelection().toString()") { [weak self] result, _ in
            guard let self = self else { return }
            let selected = ((result as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !selected.isEmpty { self.translateSelection(selected); return }
            if self.translateMode {
                self.translateMode = false
                self.webView.evaluateJavaScript("window.mochyClear && window.mochyClear()", completionHandler: nil)
                Toast.show(L("Đã tắt dịch"))
            } else {
                self.translateMode = true
                Toast.show(Lf("Đang dịch sang %@…", ReaderPrefs.langName))
                self.translateVisible()
            }
        }
    }

    private func translateSelection(_ text: String) {
        Toast.show(Lf("Đang dịch sang %@…", ReaderPrefs.langName))
        let limited = String(text.prefix(2000))
        LyricTranslator.shared.translate(videoId: "bsel-" + BookReader.stableHash(limited), lines: [limited], target: ReaderPrefs.lang) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let out = (result?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if out.isEmpty {
                    Toast.show(result == nil ? (error ?? L("Không dịch được.")) : Lf("Đoạn này đã là %@", ReaderPrefs.langName))
                    return
                }
                let alert = UIAlertController(title: ReaderPrefs.langName, message: out, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: L("Sao chép"), style: .default) { _ in
                    UIPasteboard.general.string = out
                    Toast.show(L("Đã sao chép"))
                })
                alert.addAction(UIAlertAction(title: L("Đóng"), style: .cancel, handler: nil))
                self.present(alert, animated: true, completion: nil)
            }
        }
    }

    /// Dịch các đoạn đang hiện trên màn hình và khoảng hai màn hình phía dưới; cuộn tới đâu dịch tiếp tới đó.
    private func translateVisible() {
        guard translateMode, !translating else { return }
        let js = """
        (function(){
          var els=document.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li,blockquote,dd,dt,figcaption');
          var out=[],H=window.innerHeight;
          for(var i=0;i<els.length&&out.length<30;i++){var e=els[i];
            if(e.getAttribute('data-tr'))continue;
            if(e.querySelector('p,li,blockquote,h1,h2,h3,h4,h5,h6'))continue;
            var t=(e.innerText||'').replace(/\\s+/g,' ').trim();
            if(t.length<2)continue;
            var r=e.getBoundingClientRect();
            if(window.mochyPaged){if(r.right<0||r.left>window.innerWidth*2.5)continue;}
            else if(r.bottom<0||r.top>H*2.5)continue;
            e.setAttribute('data-tr','p');out.push([i,t]);}
          return JSON.stringify(out);})()
        """
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self, self.translateMode,
                  let text = result as? String, let data = text.data(using: .utf8),
                  let arr = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [[Any]], !arr.isEmpty else { return }
            let indices = arr.compactMap { ($0.first as? NSNumber)?.intValue }
            let lines = arr.compactMap { $0.count > 1 ? $0[1] as? String : nil }
            guard indices.count == lines.count else { return }
            self.translating = true
            let id = "bk-" + BookReader.stableHash(lines.joined(separator: "\n"))
            LyricTranslator.shared.translate(videoId: id, lines: lines, target: ReaderPrefs.lang) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.translating = false
                    guard self.translateMode else { return }
                    guard let result = result, result.count == lines.count else {
                        // Lỗi mạng/dịch vụ: bỏ dấu "đang dịch" để lần cuộn sau thử lại, và tắt chế độ để khỏi lặp vô hạn.
                        self.webView.evaluateJavaScript("window.mochyReset && window.mochyReset(\(self.jsArray(indices)))", completionHandler: nil)
                        self.translateMode = false
                        Toast.show(error ?? L("Không dịch được."))
                        return
                    }
                    var shown: [[Any]] = []
                    var empty: [Int] = []
                    for (k, idx) in indices.enumerated() {
                        let t = result[k].trimmingCharacters(in: .whitespacesAndNewlines)
                        if t.isEmpty { empty.append(idx) } else { shown.append([idx, t]) }
                    }
                    if !shown.isEmpty, let d = try? JSONSerialization.data(withJSONObject: shown, options: []), let j = String(data: d, encoding: .utf8) {
                        self.webView.evaluateJavaScript("window.mochyShowAll && window.mochyShowAll(\(j))", completionHandler: nil)
                    }
                    if !empty.isEmpty { self.webView.evaluateJavaScript("window.mochyDone && window.mochyDone(\(self.jsArray(empty)))", completionHandler: nil) }
                    if shown.isEmpty {
                        Toast.show(Lf("Đoạn này đã là %@", ReaderPrefs.langName))
                    } else {
                        self.translateVisible()
                    }
                }
            }
        }
    }

    private func jsArray(_ a: [Int]) -> String { return "[" + a.map { String($0) }.joined(separator: ",") + "]" }

    @objc private func prevChapter() {
        if chapter == 0 { Toast.show(L("Đây là đầu sách")); return }
        go(to: chapter - 1)
    }

    @objc private func nextChapter() {
        if chapter >= book.spine.count - 1 { Toast.show(L("Đã hết sách")); return }
        go(to: chapter + 1)
    }

    @objc private func addMark() {
        let title = book.toc.last(where: { $0.chapter <= chapter })?.title ?? Lf("Phần %@", chapter + 1)
        let label = "\(title) · \(Int(fraction * 100))%"
        BookStore.shared.addBookmark(id: recordID, BookBookmark(chapter: chapter, fraction: fraction, label: label, date: Date()))
        Haptics.tap()
        Toast.show(L("Đã đánh dấu trang"))
    }

    @objc private func showList() {
        let marks = BookStore.shared.book(id: recordID)?.bookmarks ?? []
        let list = ReaderListViewController(
            toc: book.toc, marks: marks,
            onToc: { [weak self] item in self?.go(to: item.chapter, anchor: item.anchor) },
            onMark: { [weak self] m in self?.go(to: m.chapter, fraction: m.fraction) },
            onDeleteMark: { [weak self] i in
                guard let self = self else { return }
                BookStore.shared.removeBookmark(id: self.recordID, at: i)
            })
        let nav = UINavigationController(rootViewController: list)
        Theme.style(navigationBar: nav.navigationBar)
        present(nav, animated: true, completion: nil)
    }

    @objc private func showSettings() {
        let vc = ReaderSettingsViewController()
        vc.onChange = { [weak self] in self?.settingsChanged() }
        vc.modalPresentationStyle = .popover
        vc.popoverPresentationController?.barButtonItem = settingsButton
        vc.popoverPresentationController?.delegate = self
        present(vc, animated: true, completion: nil)
    }

    func adaptivePresentationStyle(for controller: UIPresentationController) -> UIModalPresentationStyle { return .none }

    // MARK: WebKit

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "prog", let edge = message.body as? String {
            if edge == "next" { go(to: chapter + 1) } else if edge == "prev" { go(to: chapter - 1, fraction: 1) }
            return
        }
        guard message.name == "prog", let f = (message.body as? NSNumber)?.doubleValue else { return }
        fraction = f
        BookStore.shared.setProgress(id: recordID, chapter: chapter, fraction: f)
        updateTitle()
        if translateMode { translateVisible() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let anchor = pendingAnchor, frac = pendingFraction
        pendingAnchor = nil
        pendingFraction = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            if let a = anchor { self?.scrollToAnchor(a) } else if let f = frac, f > 0 { self?.scrollToFraction(f) }
            if self?.translateMode == true { self?.translateVisible() }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url else {
            decisionHandler(.allow); return
        }
        if url.isFileURL {
            let path = url.standardizedFileURL.path
            if let idx = book.spine.firstIndex(where: { $0.standardizedFileURL.path == path }) {
                decisionHandler(.cancel)
                if idx == chapter, url.fragment == nil { return }
                go(to: idx, anchor: url.fragment)
                return
            }
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if url.scheme == "http" || url.scheme == "https" { UIApplication.shared.open(url, options: [:], completionHandler: nil) }
        }
    }
}

// MARK: - Trình đọc PDF

final class PDFReaderViewController: UIViewController {
    private let recordID: String
    private let document: PDFDocument
    private let pdfView = PDFView()
    private let startPage: Int
    private var isTemporary: Bool
    private var saveItem: UIBarButtonItem?
    private let nowPlaying = ReaderNowPlayingView()
    private var nowPlayingWidth: NSLayoutConstraint?

    init(record: BookRecord, document: PDFDocument) {
        recordID = record.id
        isTemporary = record.temporary
        self.document = document
        startPage = min(max(0, record.chapter), max(0, document.pageCount - 1))
        super.init(nibName: nil, bundle: nil)
        title = record.title
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override var preferredStatusBarStyle: UIStatusBarStyle { return Theme.isDark ? .lightContent : .default }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        pdfView.frame = view.bounds
        pdfView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = Theme.isDark ? UIColor(white: 0.08, alpha: 1) : UIColor(white: 0.9, alpha: 1)
        pdfView.document = document
        view.addSubview(pdfView)
        if let page = document.page(at: startPage) { pdfView.go(to: page) }

        navigationItem.leftBarButtonItems = [
            BookReader.iconItem(Icons.close(22), label: L("Đóng"), target: self, action: #selector(close)),
            BookReader.iconItem(Icons.bookmark(22), label: L("Đánh dấu"), target: self, action: #selector(addMark))]
        var right = [BookReader.iconItem(Icons.queue(22), label: L("Mục lục"), target: self, action: #selector(showList))]
        if isTemporary {
            let save = BookReader.iconItem(Icons.download(22), label: L("Lưu"), target: self, action: #selector(keepBook))
            saveItem = save
            right.append(save)
        }
        navigationItem.rightBarButtonItems = right
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        nowPlayingWidth = nowPlaying.widthAnchor.constraint(equalToConstant: 240)
        nowPlayingWidth?.isActive = true
        nowPlaying.apply(fg: Theme.primaryText)
        toolbarItems = [flex, UIBarButtonItem(customView: nowPlaying), flex]
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: pdfView)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setToolbarHidden(false, animated: false)
        BookReader.styleBars(of: navigationController, bg: Theme.background, fg: Theme.primaryText, dark: Theme.isDark)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        nowPlayingWidth?.constant = max(160, view.bounds.width - 60)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    private var currentPage: Int {
        guard let p = pdfView.currentPage else { return startPage }
        return max(0, document.index(for: p))
    }

    @objc private func pageChanged() {
        BookStore.shared.setProgress(id: recordID, chapter: currentPage, fraction: 0)
        navigationItem.title = "\(currentPage + 1)/\(document.pageCount) · \(title ?? "")"
    }

    @objc private func close() {
        BookStore.shared.saveNow()
        let id = recordID
        dismiss(animated: true) { BookStore.shared.discardTemporary(id: id) }
    }

    @objc private func keepBook() {
        BookStore.shared.keep(id: recordID)
        isTemporary = false
        navigationItem.rightBarButtonItems = navigationItem.rightBarButtonItems?.filter { $0 !== saveItem }
        Toast.show(L("Đã thêm vào Sách"))
    }

    @objc private func addMark() {
        let page = currentPage
        BookStore.shared.addBookmark(id: recordID, BookBookmark(chapter: page, fraction: 0, label: Lf("Trang %@", page + 1), date: Date()))
        Haptics.tap()
        Toast.show(L("Đã đánh dấu trang"))
    }

    private func outlineItems(_ node: PDFOutline?, into out: inout [TOCItem], depth: Int) {
        guard let node = node else { return }
        for i in 0..<node.numberOfChildren {
            guard let child = node.child(at: i) else { continue }
            if let page = child.destination?.page {
                let indent = String(repeating: "   ", count: depth)
                out.append(TOCItem(title: indent + (child.label ?? ""), chapter: max(0, document.index(for: page)), anchor: nil))
            }
            outlineItems(child, into: &out, depth: depth + 1)
        }
    }

    @objc private func showList() {
        var items: [TOCItem] = []
        outlineItems(document.outlineRoot, into: &items, depth: 0)
        let marks = BookStore.shared.book(id: recordID)?.bookmarks ?? []
        let list = ReaderListViewController(
            toc: items, marks: marks,
            onToc: { [weak self] item in self?.goTo(page: item.chapter) },
            onMark: { [weak self] m in self?.goTo(page: m.chapter) },
            onDeleteMark: { [weak self] i in
                guard let self = self else { return }
                BookStore.shared.removeBookmark(id: self.recordID, at: i)
            })
        let nav = UINavigationController(rootViewController: list)
        Theme.style(navigationBar: nav.navigationBar)
        present(nav, animated: true, completion: nil)
    }

    private func goTo(page: Int) {
        if let p = document.page(at: page) { pdfView.go(to: p) }
    }
}
