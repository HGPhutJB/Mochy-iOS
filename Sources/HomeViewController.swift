import UIKit

/// Thẻ vuông trong một hàng ngang: ảnh bìa + tên + nghệ sĩ.
final class SongCardCell: UICollectionViewCell {
    static let reuseId = "SongCardCell"
    static let size = CGSize(width: 142, height: 200)

    private let art = UIImageView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private var representedURL: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        art.translatesAutoresizingMaskIntoConstraints = false
        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        art.layer.cornerRadius = Mat.active ? 24 : 14
        art.backgroundColor = Theme.placeholder
        contentView.addSubview(art)
        titleLabel.font = Theme.bold(14)
        titleLabel.textColor = Theme.primaryText
        artistLabel.font = Theme.regular(13)
        artistLabel.textColor = Theme.secondaryText
        let stack = UIStackView(arrangedSubviews: [titleLabel, artistLabel])
        stack.axis = .vertical
        stack.spacing = 1
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            art.topAnchor.constraint(equalTo: contentView.topAnchor),
            art.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            art.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            art.heightAnchor.constraint(equalTo: art.widthAnchor),
            stack.topAnchor.constraint(equalTo: art.bottomAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        representedURL = nil
        art.image = nil
    }

    func configure(song: Song) {
        titleLabel.text = song.title
        artistLabel.text = song.artist
        representedURL = song.thumbnailURL
        art.image = nil
        if let url = song.thumbnailURL {
            ImageLoader.shared.load(url) { [weak self] image in
                guard let self = self, self.representedURL == url else { return }
                self.art.alpha = 0
                self.art.image = image
                UIView.animate(withDuration: 0.3) { self.art.alpha = 1 }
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

/// Một dòng của bảng chứa hàng ngang bài hát.
final class ShelfCell: UITableViewCell, UICollectionViewDataSource, UICollectionViewDelegate {
    static let reuseId = "ShelfCell"

    private let collectionView: UICollectionView
    private var songs: [Song] = []
    var onSelect: ((Int) -> Void)?
    var onMore: ((Song, UIView) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = SongCardCell.size
        layout.minimumLineSpacing = 14
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = Theme.background
        selectionStyle = .none
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = Theme.background
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(SongCardCell.self, forCellWithReuseIdentifier: SongCardCell.reuseId)
        contentView.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: contentView.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            collectionView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(songs: [Song]) {
        self.songs = songs
        collectionView.setContentOffset(.zero, animated: false)
        collectionView.reloadData()
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return songs.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: SongCardCell.reuseId, for: indexPath) as! SongCardCell
        cell.configure(song: songs[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        Haptics.tap()
        onSelect?(indexPath.item)
    }
}

/// Thẻ nổi bật đầu trang chủ: ảnh lớn, nhãn gợi ý, tên bài và nút Phát.
final class HeroView: UIView {
    private let art = UIImageView()
    private let shade = GradientView()
    private let kickerLabel = UILabel()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let playButton = GlassPillButton(frame: .zero)
    private var representedURL: URL?
    var onPlay: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 26
        clipsToBounds = true
        backgroundColor = Theme.placeholder

        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        addSubview(art)
        shade.gradientLayer.colors = [UIColor(white: 0, alpha: 0.0).cgColor, UIColor(white: 0, alpha: 0.78).cgColor]
        shade.gradientLayer.locations = [0.35, 1.0]
        addSubview(shade)

        kickerLabel.font = UIFont.systemFont(ofSize: 12, weight: .heavy)
        kickerLabel.textColor = UIColor(white: 1, alpha: 0.78)
        titleLabel.font = Theme.heavy(28)
        titleLabel.textColor = UIColor.white
        titleLabel.numberOfLines = 2
        artistLabel.font = Theme.bold(16)
        artistLabel.textColor = UIColor(white: 1, alpha: 0.8)
        for label in [kickerLabel, titleLabel, artistLabel] { addSubview(label) }

        playButton.setTitle(L("  Phát"), for: .normal)
        playButton.setImage(Icons.play(16), for: .normal)
        playButton.tintColor = UIColor.white
        playButton.setTitleColor(UIColor.white, for: .normal)
        playButton.titleLabel?.font = Theme.bold(16)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        addSubview(playButton)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func playTapped() {
        Haptics.tap()
        onPlay?()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        art.frame = bounds
        shade.frame = bounds
        let pad: CGFloat = 20
        let width = bounds.width - pad * 2
        playButton.frame = CGRect(x: pad, y: bounds.height - pad - 40, width: 112, height: 40)
        let artistSize = artistLabel.sizeThatFits(CGSize(width: width, height: 30))
        artistLabel.frame = CGRect(x: pad, y: playButton.frame.minY - 12 - artistSize.height, width: width, height: artistSize.height)
        let titleSize = titleLabel.sizeThatFits(CGSize(width: width, height: 80))
        titleLabel.frame = CGRect(x: pad, y: artistLabel.frame.minY - 2 - titleSize.height, width: width, height: titleSize.height)
        kickerLabel.frame = CGRect(x: pad, y: titleLabel.frame.minY - 6 - 16, width: width, height: 16)
    }

    func configure(song: Song, kicker: String) {
        kickerLabel.text = kicker
        titleLabel.text = song.title
        artistLabel.text = song.artist
        setNeedsLayout()
        let url = song.largeThumbnailURL
        if representedURL == url && art.image != nil { return }
        representedURL = url
        art.image = nil
        if let url = url {
            ImageLoader.shared.load(url) { [weak self] image in
                guard let self = self, self.representedURL == url else { return }
                UIView.transition(with: self.art, duration: 0.4, options: .transitionCrossDissolve, animations: {
                    self.art.image = image
                }, completion: nil)
            }
        }
    }
}


/// Một ô trong lưới truy cập nhanh (ảnh vuông bên trái + tên), như Trang chủ Spotify.
final class QuickCell: UIControl {
    private let art = UIImageView()
    private let label = UILabel()
    private var representedURL: URL?
    var action: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.card
        layer.cornerRadius = 8
        clipsToBounds = true
        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        art.backgroundColor = Theme.placeholder
        addSubview(art)
        label.font = Theme.bold(14)
        label.textColor = Theme.primaryText
        label.numberOfLines = 2
        addSubview(label)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tapped() { Haptics.tap(); action?() }

    override func layoutSubviews() {
        super.layoutSubviews()
        art.frame = CGRect(x: 0, y: 0, width: bounds.height, height: bounds.height)
        let x = bounds.height + 10
        label.frame = CGRect(x: x, y: 0, width: max(bounds.width - x - 8, 10), height: bounds.height)
    }

    func configure(_ item: HomeViewController.QuickItem) {
        label.text = item.title
        representedURL = item.url
        art.image = item.image
        if item.image == nil, let url = item.url {
            ImageLoader.shared.load(url) { [weak self] image in
                guard let self = self, self.representedURL == url else { return }
                self.art.image = image
            }
        }
        action = item.action
    }

    override var isHighlighted: Bool {
        didSet {
            let pressed = isHighlighted
            UIView.animate(withDuration: 0.2, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: {
                self.transform = pressed ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
                self.alpha = pressed ? 0.85 : 1
            }, completion: nil)
        }
    }
}

/// Tab "Trang chủ" kiểu Spotify: lời chào, chip lọc, lưới truy cập nhanh, thẻ nổi bật, các kệ cuộn ngang. Gợi ý chỉ từ Spotify.
final class HomeViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    struct QuickItem {
        let title: String
        let url: URL?
        let image: UIImage?
        let action: () -> Void
    }

    private enum Filter: Int, CaseIterable {
        case all, vn, global, new
        var title: String {
            switch self {
            case .all: return L("Tất cả")
            case .vn: return L("Việt Nam")
            case .global: return L("Quốc tế")
            case .new: return L("Mới")
            }
        }
        var tag: String? {
            switch self {
            case .all: return nil
            case .vn: return "vn"
            case .global: return "global"
            case .new: return "new"
            }
        }
    }

    private let tableView = UITableView(frame: .zero, style: .grouped)
    private let headerContainer = UIView()
    private let greeting = UILabel()
    private let chipScroll = UIScrollView()
    private var chipButtons: [UIButton] = []
    private let grid = UIView()
    private var quickCells: [QuickCell] = []
    private let connectCard = UIView()
    private let connectLabel = UILabel()
    private let connectButton = GlassPillButton(frame: .zero)
    private let hero = HeroView()
    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: Theme.spinnerStyle())
    private var shelves: [Shelf] = []
    private var heroSong: Song?
    private var quickItems: [QuickItem] = []
    private var filter: Filter = .all
    private var didAnimate = false
    private var wasConfigured = SpotifyCanvas.isConfigured

    @objc private func openAccount() {
        let vc = MochyAccountViewController()
        vc.setGlassBar(right: [GlassBar.pill(title: L("Xong"), accent: true, target: self, action: #selector(closeAccount))])
        let nav = GlassNavigationController(rootViewController: vc)
        Theme.style(navigationBar: nav.navigationBar)
        nav.view.backgroundColor = Theme.background
        present(nav, animated: true)
    }

    @objc private func closeAccount() {
        dismiss(animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Trang chủ")
        let avatar = AccountAvatarButton()
        avatar.addTarget(self, action: #selector(openAccount), for: .touchUpInside)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: avatar)
        // Logo app ở góc trái: màn khởi động sẽ bay xuống đây.
        let logo = UIImageView(image: SplashView.logoImage()?.withRenderingMode(.alwaysTemplate))
        logo.contentMode = .scaleAspectFit
        logo.tintColor = Theme.primaryText
        logo.translatesAutoresizingMaskIntoConstraints = false
        logo.widthAnchor.constraint(equalToConstant: 30).isActive = true
        logo.heightAnchor.constraint(equalToConstant: 30).isActive = true
        logo.alpha = SplashView.landing ? 0 : 1
        SplashView.targetView = logo
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: logo)
        view.backgroundColor = Theme.background

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.backgroundColor = Theme.background
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(ShelfCell.self, forCellReuseIdentifier: ShelfCell.reuseId)
        tableView.separatorStyle = .none
        tableView.allowsSelection = false
        tableView.tableFooterView = UIView()
        tableView.estimatedSectionHeaderHeight = 0
        tableView.estimatedSectionFooterHeight = 0
        let refresh = UIRefreshControl()
        refresh.addTarget(self, action: #selector(pulledToRefresh(_:)), for: .valueChanged)
        tableView.refreshControl = refresh
        view.addSubview(tableView)

        buildHeader()
        headerContainer.frame = CGRect(x: 0, y: 0, width: 320, height: 1)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center
        statusLabel.font = Theme.regular(15)
        statusLabel.textColor = Theme.secondaryText
        view.addSubview(statusLabel)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: 120),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -12)
        ])

        NotificationCenter.default.addObserver(self, selector: #selector(libraryChanged), name: .libraryChanged, object: nil)
        reload(animated: false)
        load(force: false)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Vừa kết nối/ngắt Spotify ở nơi khác: tải lại gợi ý theo tài khoản.
        if wasConfigured != SpotifyCanvas.isConfigured {
            wasConfigured = SpotifyCanvas.isConfigured
            load(force: true)
        }
    }

    // MARK: Phần đầu trang

    private func buildHeader() {
        greeting.font = Theme.heavy(26)
        greeting.textColor = Theme.primaryText
        greeting.adjustsFontSizeToFitWidth = true
        greeting.minimumScaleFactor = 0.7
        headerContainer.addSubview(greeting)

        chipScroll.showsHorizontalScrollIndicator = false
        chipScroll.alwaysBounceHorizontal = true
        headerContainer.addSubview(chipScroll)
        for f in Filter.allCases {
            let b = UIButton(type: .custom)
            b.tag = f.rawValue
            b.setTitle(f.title, for: .normal)
            b.titleLabel?.font = Theme.bold(14)
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
            b.layer.cornerRadius = 17
            b.clipsToBounds = true
            b.addTarget(self, action: #selector(chipTapped(_:)), for: .touchUpInside)
            chipScroll.addSubview(b)
            chipButtons.append(b)
        }
        applyChipStyle()

        headerContainer.addSubview(grid)

        connectCard.backgroundColor = Theme.card
        connectCard.layer.cornerRadius = 16
        connectLabel.font = Theme.bold(14)
        connectLabel.textColor = Theme.primaryText
        connectLabel.numberOfLines = 2
        connectLabel.text = L("Kết nối Spotify để nhận gợi ý theo gu nghe của bạn")
        connectCard.addSubview(connectLabel)
        connectButton.setTitle(L("Kết nối"), for: .normal)
        connectButton.setTitleColor(.white, for: .normal)
        connectButton.titleLabel?.font = Theme.bold(14)
        connectButton.addTarget(self, action: #selector(connectTapped), for: .touchUpInside)
        connectCard.addSubview(connectButton)
        headerContainer.addSubview(connectCard)

        hero.onPlay = { [weak self] in self?.playHero() }
        headerContainer.addSubview(hero)
    }

    @objc private func connectTapped() {
        Haptics.tap()
        AccountsSheetViewController.present(from: self)
    }

    @objc private func chipTapped(_ sender: UIButton) {
        guard let f = Filter(rawValue: sender.tag), f != filter else { return }
        Haptics.tap()
        filter = f
        applyChipStyle()
        reload(animated: false)
    }

    private func applyChipStyle() {
        for b in chipButtons {
            let on = b.tag == filter.rawValue
            b.backgroundColor = on ? Theme.accent : Theme.chip
            b.setTitleColor(on ? .white : Theme.primaryText, for: .normal)
        }
    }

    private func greetingText() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        if h < 5 { return L("Chào buổi tối") }
        if h < 12 { return L("Chào buổi sáng") }
        if h < 18 { return L("Chào buổi chiều") }
        return L("Chào buổi tối")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutHeader()
    }

    private static let rowH: CGFloat = 56, rowGap: CGFloat = 8

    private func layoutHeader() {
        let width = tableView.bounds.width
        guard width > 0 else { return }
        let pad: CGFloat = 16
        var y: CGFloat = 4
        greeting.frame = CGRect(x: pad, y: y, width: width - pad * 2, height: 34)
        y += 34 + 8
        chipScroll.frame = CGRect(x: 0, y: y, width: width, height: 34)
        var cx = pad
        for b in chipButtons {
            let w = b.sizeThatFits(CGSize(width: 200, height: 34)).width
            b.frame = CGRect(x: cx, y: 0, width: w, height: 34)
            cx += w + 8
        }
        chipScroll.contentSize = CGSize(width: cx + pad - 8, height: 34)
        y += 34 + 14

        let showGrid = !quickCells.isEmpty
        grid.isHidden = !showGrid
        if showGrid {
            let rows = quickCells.count / 2
            let gap = HomeViewController.rowGap
            let cw = (width - pad * 2 - gap) / 2
            grid.frame = CGRect(x: pad, y: y, width: width - pad * 2, height: CGFloat(rows) * HomeViewController.rowH + CGFloat(rows - 1) * gap)
            for (i, c) in quickCells.enumerated() {
                c.frame = CGRect(x: CGFloat(i % 2) * (cw + gap), y: CGFloat(i / 2) * (HomeViewController.rowH + gap), width: cw, height: HomeViewController.rowH)
            }
            y += grid.frame.height + 20
        }

        let showConnect = HomeFeed.shared.needsSpotifyLogin
        connectCard.isHidden = !showConnect
        if showConnect {
            connectCard.frame = CGRect(x: pad, y: y, width: width - pad * 2, height: 72)
            connectButton.frame = CGRect(x: connectCard.bounds.width - 12 - 96, y: 18, width: 96, height: 36)
            connectLabel.frame = CGRect(x: 16, y: 0, width: connectCard.bounds.width - 16 - 96 - 24, height: 72)
            y += 72 + 16
        }

        let showHero = heroSong != nil
        hero.isHidden = !showHero
        if showHero {
            let h = width * 0.95
            hero.frame = CGRect(x: pad, y: y, width: width - pad * 2, height: h)
            y += h + 8
        }
        if headerContainer.frame.size.width != width || headerContainer.frame.size.height != y {
            headerContainer.frame = CGRect(x: 0, y: 0, width: width, height: y)
            tableView.tableHeaderView = headerContainer
        }
    }

    // MARK: Lưới truy cập nhanh

    static func likedImage() -> UIImage {
        let size = CGSize(width: 112, height: 112)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(red: 0.27, green: 0.16, blue: 0.85, alpha: 1).cgColor, UIColor(red: 0.62, green: 0.74, blue: 0.9, alpha: 1).cgColor]
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let glyph = "\u{2665}\u{FE0E}" as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 58, weight: .bold), .foregroundColor: UIColor.white]
            let gs = glyph.size(withAttributes: attrs)
            glyph.draw(at: CGPoint(x: (size.width - gs.width) / 2, y: (size.height - gs.height) / 2), withAttributes: attrs)
        }
    }

    private func buildQuickItems() {
        var items: [QuickItem] = []
        let liked = Library.shared.liked
        if !liked.isEmpty {
            items.append(QuickItem(title: L("Bài hát đã thích"), url: nil, image: HomeViewController.likedImage(), action: { [weak self] in
                self?.navigationController?.pushViewController(SongListViewController(source: .liked), animated: true)
            }))
        }
        for pl in Library.shared.playlists.prefix(4) {
            let id = pl.id
            items.append(QuickItem(title: pl.name, url: pl.songs.first?.thumbnailURL, image: PlaylistCover.image(for: pl), action: { [weak self] in
                self?.navigationController?.pushViewController(SongListViewController(source: .playlist(id)), animated: true)
            }))
        }
        let recent = Library.shared.recentSongs(limit: 12)
        for (i, song) in recent.enumerated() where items.count < 8 {
            items.append(QuickItem(title: song.title, url: song.thumbnailURL, image: nil, action: {
                PlayerEngine.shared.play(queue: recent, index: i)
            }))
        }
        if items.count % 2 == 1 { items.removeLast() }
        quickItems = items
        for c in quickCells { c.removeFromSuperview() }
        quickCells = items.map { item in
            let c = QuickCell()
            c.configure(item)
            grid.addSubview(c)
            return c
        }
    }

    // MARK: Dữ liệu

    private func load(force: Bool) {
        if HomeFeed.shared.shelves.isEmpty {
            spinner.startAnimating()
            statusLabel.text = L("Đang tìm nhạc từ Spotify…")
        }
        HomeFeed.shared.load(force: force) { [weak self] in
            guard let self = self else { return }
            self.tableView.refreshControl?.endRefreshing()
            self.spinner.stopAnimating()
            self.reload(animated: true)
            NotificationCenter.default.post(name: .homeLoaded, object: nil)
        }
    }

    @objc private func pulledToRefresh(_ sender: UIRefreshControl) {
        load(force: true)
    }

    @objc private func libraryChanged() {
        // Cập nhật lưới truy cập nhanh khi thư viện đổi, nhưng không dựng lại cả trang khi đang cuộn.
        if !tableView.isDragging && !tableView.isDecelerating {
            reload(animated: false)
        }
    }

    private func reload(animated: Bool) {
        greeting.text = greetingText()
        let all = HomeFeed.shared.shelves
        shelves = filter.tag == nil ? all : all.filter { $0.tag == filter.tag }
        if let hero = HomeFeed.shared.heroSong(), filter == .all {
            heroSong = hero.song
            self.hero.configure(song: hero.song, kicker: hero.kicker)
        } else {
            heroSong = nil
        }
        buildQuickItems()
        if shelves.isEmpty {
            statusLabel.text = HomeFeed.shared.lastError ?? (HomeFeed.shared.isLoading ? L("Đang tìm nhạc từ Spotify…") : L("Chưa có gợi ý. Kéo xuống để tải."))
        } else {
            statusLabel.text = nil
        }
        layoutHeader()
        tableView.reloadData()
        if animated && !didAnimate && !shelves.isEmpty {
            didAnimate = true
            tableView.animateRowsIn()
        }
    }

    private func playHero() {
        guard let song = heroSong else { return }
        let pool = HomeFeed.shared.shelves.first(where: { $0.songs.contains(song) })?.songs ?? [song]
        let index = pool.firstIndex(of: song) ?? 0
        HomeFeed.shared.play(queue: pool, index: index)
    }

    // MARK: - Bảng

    func numberOfSections(in tableView: UITableView) -> Int {
        return shelves.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return 1
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        return SongCardCell.size.height + 8
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return 48
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat { return 0.01 }

    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? { return UIView() }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        let container = UIView()
        container.backgroundColor = Theme.background
        let label = UILabel()
        label.font = Theme.heavy(22)
        label.textColor = Theme.primaryText
        label.text = shelves[section].title
        label.frame = CGRect(x: 16, y: 12, width: tableView.bounds.width - 32, height: 28)
        label.autoresizingMask = [.flexibleWidth]
        container.addSubview(label)
        return container
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ShelfCell.reuseId, for: indexPath) as! ShelfCell
        let shelf = shelves[indexPath.section]
        let songs = shelf.songs
        cell.configure(songs: songs)
        cell.onSelect = { index in
            HomeFeed.shared.play(queue: songs, index: index, context: shelf.title)
        }
        return cell
    }
}
