import UIKit

/// Màn Cài đặt kiểu Mochy gốc (chỉ dùng khi chọn kiểu Android): logo + tiêu đề lớn 34, ô tìm kiếm, vạch mảnh,
/// rồi các "ô nhóm" cao 64, bo 22, nền #1C1C1E, biểu tượng tròn 40 nền #333338. Chạm vào ô thì mở đúng nhóm cài đặt đang có.
final class AndroidSettingsHubViewController: UIViewController, UISearchBarDelegate {
    private struct Entry {
        let title: String
        let icon: UIImage
        let keywords: String
        let open: (AndroidSettingsHubViewController) -> Void
    }

    private let scroll = UIScrollView()
    private let back = UIButton(type: .custom)
    private let titleLabel = UILabel()
    private let searchBar = UISearchBar()
    /// Thẻ tài khoản kiểu mục Apple ID của Cài đặt iOS (thay cho nút tài khoản nhỏ ở góc trên phải trước đây).
    private lazy var banner: AccountBannerControl = {
        let fill = Theme.isDark ? AndroidSettingsHubViewController.bubbleDark : UIColor(white: 0.941, alpha: 1)
        return AccountBannerControl(cornerRadius: 22, fill: fill, border: .smooth(22))
    }()
    private static let bannerKeywords = "tài khoản account đăng nhập login premium mochy đồng bộ sync"
    private let rule = UIView()
    private let empty = UILabel()
    private var bubbles: [(entry: Entry, view: UIControl)] = []
    private var query = ""

    private static let bubbleDark = UIColor(red: 0.110, green: 0.110, blue: 0.118, alpha: 1)   // #1C1C1E
    private static let iconDark = UIColor(red: 0.200, green: 0.200, blue: 0.220, alpha: 1)     // #333338

    private func entries() -> [Entry] {
        func section(_ title: String, _ names: [String]) -> (AndroidSettingsHubViewController) -> Void {
            return { host in
                let vc = SettingsViewController()
                vc.onlySectionTitles = names
                vc.title = title
                host.navigationController?.pushViewController(vc, animated: true)
            }
        }
        return [
            Entry(title: L("Phòng âm thanh"), icon: Icons.sliders(20), keywords: "audio lab equalizer eq reverb âm thanh",
                  open: { $0.navigationController?.pushViewController(AudioLabViewController(), animated: true) }),
            Entry(title: "Mochy Premium", icon: Icons.sparkle(20), keywords: "premium key nitro huy hiệu badge banner biểu ngữ hồ sơ profile",
                  open: section("Mochy Premium", ["Mochy Premium"])),
            Entry(title: L("Phát nhạc"), icon: Icons.play(20), keywords: "playback quality crossfade chất lượng",
                  open: section(L("Phát nhạc"), [L("Âm thanh")])),
            Entry(title: L("Giao diện"), icon: Icons.reverb(20), keywords: "customisation theme skin font accent màu kiểu",
                  open: section(L("Giao diện"), [L("Giao diện")])),
            Entry(title: L("Bộ nhớ"), icon: Icons.clock(20), keywords: "storage downloads cache backup tải xuống sao lưu",
                  open: section(L("Bộ nhớ"), [L("Bộ nhớ"), L("Dữ liệu")])),
            Entry(title: L("Tính năng"), icon: Icons.account(20), keywords: "integrations account lastfm recap import tài khoản apple music lossless atmos lời bản dịch",
                  open: section(L("Tính năng"), [L("Tài khoản"), L("Tính năng")])),
            Entry(title: L("Ứng dụng"), icon: Icons.more(20), keywords: "app behaviour update about version cập nhật giới thiệu",
                  open: section(L("Ứng dụng"), [L("Cập nhật phần mềm"), L("Thông tin bản dựng"), L("Giới thiệu")]))
        ]
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Cài đặt")
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = .clear

        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .onDrag
        scroll.showsVerticalScrollIndicator = false
        view.addSubview(scroll)

        // Cài đặt không còn là mục của thanh tab (mở từ nút ở Trang chủ): nút quay lại ở góc trên trái đưa về tab đang dùng trước đó.
        back.setImage(Icons.back(16).withRenderingMode(.alwaysTemplate), for: .normal)
        back.tintColor = Theme.primaryText
        back.backgroundColor = Theme.isDark ? AndroidSettingsHubViewController.iconDark : UIColor(white: 0.9, alpha: 1)
        back.layer.cornerRadius = 19
        back.accessibilityLabel = L("Quay lại")
        back.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        scroll.addSubview(back)

        titleLabel.attributedText = Theme.tracked(L("Cài đặt"), font: AppFont.font(34, .bold), em: 0, color: Theme.primaryText)
        scroll.addSubview(titleLabel)

        banner.addTarget(self, action: #selector(accountTapped), for: .touchUpInside)
        Press3D.attach(to: banner)
        scroll.addSubview(banner)

        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = L("Tìm trong cài đặt")
        searchBar.autocapitalizationType = .none
        searchBar.delegate = self
        Theme.style(searchBar: searchBar)
        scroll.addSubview(searchBar)

        rule.backgroundColor = Theme.isDark ? UIColor(white: 1, alpha: 0.10) : UIColor(white: 0, alpha: 0.08)
        scroll.addSubview(rule)

        empty.font = AppFont.font(15, .semibold)
        empty.textColor = Theme.secondaryText
        empty.numberOfLines = 0
        empty.isHidden = true
        scroll.addSubview(empty)

        for e in entries() {
            let b = makeBubble(e)
            scroll.addSubview(b)
            bubbles.append((e, b))
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        scroll.addGestureRecognizer(tap)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func makeBubble(_ e: Entry) -> UIControl {
        let b = CornerControl(radius: 22)
        b.backgroundColor = Theme.isDark ? AndroidSettingsHubViewController.bubbleDark : UIColor(white: 0.941, alpha: 1)
        let circle = UIView(frame: CGRect(x: 16, y: 12, width: 40, height: 40))
        circle.backgroundColor = Theme.isDark ? AndroidSettingsHubViewController.iconDark : UIColor(white: 0.86, alpha: 1)
        circle.layer.cornerRadius = 20
        circle.isUserInteractionEnabled = false
        let icon = UIImageView(image: e.icon.withRenderingMode(.alwaysTemplate))
        icon.tintColor = Theme.primaryText
        icon.contentMode = .center
        icon.frame = circle.bounds
        circle.addSubview(icon)
        b.addSubview(circle)
        let label = UILabel(frame: CGRect(x: 68, y: 0, width: 200, height: 64))
        label.text = e.title
        label.font = AppFont.font(17, .semibold)
        label.textColor = Theme.primaryText
        label.tag = 7
        label.isUserInteractionEnabled = false
        b.addSubview(label)
        b.addGlassBorder(.smooth(22))
        b.accessibilityLabel = e.title
        b.accessibilityTraits = .button
        b.addTarget(self, action: #selector(bubbleTapped(_:)), for: .touchUpInside)
        Press3D.attach(to: b)
        return b
    }

    @objc private func bubbleTapped(_ b: UIControl) {
        guard let item = bubbles.first(where: { $0.view === b }) else { return }
        view.endEditing(true)
        Haptics.tap()
        item.entry.open(self)
    }

    @objc private func backTapped() {
        view.endEditing(true)
        RootViewController.shared?.closeSettings()
    }
    @objc private func accountTapped() {
        view.endEditing(true)
        Haptics.tap()
        navigationController?.pushViewController(MochyAccountViewController(), animated: true)
    }
    @objc private func dismissKeyboard() { view.endEditing(true) }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        UIView.animate(withDuration: 0.18) { self.relayout() }
    }
    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) { Theme.styleAndroid(searchBar: searchBar, focused: true) }
    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) { Theme.styleAndroid(searchBar: searchBar, focused: false) }
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scroll.frame = view.bounds
        relayout()
    }

    private func relayout() {
        let w = view.bounds.width
        let top = view.safeAreaInsets.top + 12
        let side: CGFloat = 20
        back.frame = CGRect(x: side, y: top - 2, width: 38, height: 38)
        titleLabel.frame = CGRect(x: side, y: top + 38, width: w - side * 2, height: 40)
        searchBar.frame = CGRect(x: side - 4, y: top + 90, width: w - side * 2 + 8, height: 56)
        var y = searchBar.frame.maxY + 12
        let q = query
        // Thẻ tài khoản nằm ngay dưới ô tìm kiếm; khi đang tìm thì chỉ hiện nếu từ khoá khớp (tài khoản, đăng nhập, premium…).
        let showBanner = q.isEmpty || AndroidSettingsHubViewController.bannerKeywords.contains(q)
        banner.alpha = showBanner ? 1 : 0
        banner.isUserInteractionEnabled = showBanner
        if showBanner {
            banner.frame = CGRect(x: side, y: y, width: w - side * 2, height: AccountBannerControl.height)
            y += AccountBannerControl.height + 12
        }
        let shown = bubbles.filter { q.isEmpty || $0.entry.title.lowercased().contains(q) || $0.entry.keywords.lowercased().contains(q) }
        rule.frame = CGRect(x: side, y: y, width: w - side * 2, height: 0.8)
        rule.alpha = q.isEmpty ? 1 : 0
        y += q.isEmpty ? 18 : 4
        for item in bubbles {
            let on = shown.contains { $0.view === item.view }
            item.view.alpha = on ? 1 : 0
            item.view.isUserInteractionEnabled = on
            guard on else { continue }
            item.view.frame = CGRect(x: side, y: y, width: w - side * 2, height: 64)
            item.view.viewWithTag(7)?.frame = CGRect(x: 68, y: 0, width: item.view.bounds.width - 84, height: 64)
            y += 64 + 12
        }
        empty.isHidden = !(shown.isEmpty && !(showBanner && !q.isEmpty))   // thẻ tài khoản khớp từ khoá thì không báo "không có mục nào"
        empty.text = Lf("Không có mục nào khớp \"%@\"", searchBar.text ?? "")
        empty.frame = CGRect(x: side + 4, y: rule.frame.maxY + 14, width: w - side * 2 - 8, height: 40)
        scroll.contentSize = CGSize(width: w, height: y + 160)
    }
}
