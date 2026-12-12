import UIKit

// Mochy Remake — Cài đặt ▸ Giao diện nâng cao (đợt 1 của kế hoạch làm lại giao diện theo Mochy Music Android).
// Chọn kiểu chung (Gốc / Material 3 / Android), kiểu riêng cho từng màn, độ bo góc và độ đậm nền.

final class SkinStudioViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let tableView = UITableView(frame: .zero, style: .grouped)
    private let skins: [Skin] = [.original, .material, .android]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Giao diện nâng cao")
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = Theme.groupedBackground
        tableView.frame = view.bounds
        tableView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
    }

    private func apply(loading: Bool = false) {
        if loading && !UIAccessibility.isReduceMotionEnabled {
            SkinSwitchOverlay.run(title: L("Đang áp dụng giao diện…")) {
                NotificationCenter.default.post(name: .themeChanged, object: nil)
            }
        } else {
            NotificationCenter.default.post(name: .themeChanged, object: nil)
        }
    }

    // MARK: - Bảng

    func numberOfSections(in tableView: UITableView) -> Int { return 3 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return skins.count
        case 1: return SkinScreen.allCases.count
        default: return 5
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return L("Kiểu chung")
        case 1: return L("Từng màn hình")
        default: return L("Tinh chỉnh")
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 0: return L("Đổi kiểu sẽ dựng lại giao diện ngay. Kiểu Android được hoàn thiện dần qua từng đợt.")
        case 1: return L("Chọn kiểu riêng cho từng màn; các màn sẽ lần lượt nhận kiểu riêng ở những đợt tới.")
        default: return nil
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        Theme.style(cell: cell, grouped: true)
        cell.textLabel?.font = Theme.regular(16)
        cell.detailTextLabel?.font = Theme.regular(12)
        cell.selectionStyle = .default
        switch indexPath.section {
        case 0:
            let skin = skins[indexPath.row]
            cell.textLabel?.text = skin.title
            cell.detailTextLabel?.text = skin.detail
            cell.detailTextLabel?.numberOfLines = 0
            cell.accessoryType = UIStyle.skin == skin ? .checkmark : .none
            cell.tintColor = Theme.accent
        case 1:
            let screen = SkinScreen.allCases[indexPath.row]
            cell.textLabel?.text = screen.title
            cell.detailTextLabel?.text = UIStyle.override(for: screen)?.title ?? L("Theo kiểu chung")
            cell.accessoryType = .disclosureIndicator
        default:
            switch indexPath.row {
            case 0, 1:
                cell.selectionStyle = .none
                let corner = indexPath.row == 0
                cell.textLabel?.text = corner ? L("Bo góc") : L("Độ đậm nền thẻ")
                let slider = UISlider()
                slider.frame = CGRect(x: 0, y: 0, width: 150, height: 30)
                slider.minimumValue = corner ? 0.5 : 0.4
                slider.maximumValue = corner ? 1.6 : 1
                slider.value = Float(corner ? UIStyle.cornerScale : UIStyle.surfaceOpacity)
                slider.tintColor = Theme.accent
                slider.isContinuous = false   // chỉ dựng lại giao diện khi nhả tay
                slider.tag = corner ? 1 : 2
                slider.addTarget(self, action: #selector(sliderChanged(_:)), for: .valueChanged)
                cell.accessoryView = slider
            case 2:
                cell.selectionStyle = .none
                cell.textLabel?.text = L("Trình phát Poster")
                cell.detailTextLabel?.text = L("Bìa cắt tròn và thanh tua vòng cung (chỉ kiểu Android)")
                cell.detailTextLabel?.numberOfLines = 0
                let sw = UISwitch()
                sw.isOn = AppSettings.posterPlayer
                sw.onTintColor = Theme.accent
                sw.addTarget(self, action: #selector(posterToggled(_:)), for: .valueChanged)
                cell.accessoryView = sw
            case 3:
                cell.selectionStyle = .none
                cell.textLabel?.text = L("Sóng âm quanh bìa Poster")
                cell.detailTextLabel?.text = L("Các thanh chạy theo nhạc đang nghe, tần thấp ở bên trái")
                cell.detailTextLabel?.numberOfLines = 0
                let sw = UISwitch()
                sw.isOn = AppSettings.posterVisualizer
                sw.onTintColor = Theme.accent
                sw.addTarget(self, action: #selector(visualizerToggled(_:)), for: .valueChanged)
                cell.accessoryView = sw
            default:
                cell.textLabel?.text = L("Đặt lại về mặc định")
                cell.textLabel?.textColor = M3.danger
            }
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch indexPath.section {
        case 0:
            let skin = skins[indexPath.row]
            guard skin != UIStyle.skin else { return }
            UIStyle.skin = skin
            apply(loading: true)
        case 1:
            chooseOverride(for: SkinScreen.allCases[indexPath.row], from: tableView.cellForRow(at: indexPath))
        default:
            guard indexPath.row == 4 else { return }
            UIStyle.resetTweaks()
            apply()
        }
    }

    @objc private func visualizerToggled(_ sender: UISwitch) {
        AppSettings.posterVisualizer = sender.isOn
        NotificationCenter.default.post(name: .playerStyleChanged, object: nil)
    }

    @objc private func posterToggled(_ sender: UISwitch) {
        AppSettings.posterPlayer = sender.isOn
    }

    private func chooseOverride(for screen: SkinScreen, from cell: UITableViewCell?) {
        let sheet = UIAlertController(title: screen.title, message: nil, preferredStyle: .actionSheet)
        let current = UIStyle.override(for: screen)
        sheet.addAction(UIAlertAction(title: (current == nil ? "✓ " : "") + L("Theo kiểu chung"), style: .default) { [weak self] _ in
            UIStyle.setOverride(nil, for: screen)
            self?.tableView.reloadData()
        })
        for skin in skins {
            sheet.addAction(UIAlertAction(title: (current == skin ? "✓ " : "") + skin.title, style: .default) { [weak self] _ in
                UIStyle.setOverride(skin, for: screen)
                self?.tableView.reloadData()
            })
        }
        sheet.addAction(UIAlertAction(title: L("Huỷ"), style: .cancel, handler: nil))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        present(sheet, animated: true, completion: nil)
    }

    @objc private func sliderChanged(_ sender: UISlider) {
        if sender.tag == 1 { UIStyle.cornerScale = CGFloat(sender.value) } else { UIStyle.surfaceOpacity = CGFloat(sender.value) }
        apply()
    }
}

/// Màn chờ ngắn khi đổi kiểu giao diện: phủ mờ + vòng quay + chữ, dựng lại app bên dưới rồi mờ dần (có Giảm chuyển động thì chỉ mờ nhanh).
enum SkinSwitchOverlay {
    private static var running = false

    static func run(title: String, apply: @escaping () -> Void) {
        guard !running, let window = (UIApplication.shared.delegate as? AppDelegate)?.window else { apply(); return }
        running = true
        let overlay = UIView(frame: window.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.alpha = 0
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: Theme.blurStyle))
        blur.frame = overlay.bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.addSubview(blur)
        let spinner = UIActivityIndicatorView(style: Theme.spinnerStyle())
        spinner.startAnimating()
        spinner.center = CGPoint(x: overlay.bounds.midX, y: overlay.bounds.midY - 16)
        spinner.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        overlay.addSubview(spinner)
        let label = UILabel()
        label.text = title
        label.font = Theme.bold(15)
        label.textColor = Theme.primaryText
        label.textAlignment = .center
        label.frame = CGRect(x: 0, y: overlay.bounds.midY + 12, width: overlay.bounds.width, height: 22)
        label.autoresizingMask = [.flexibleWidth, .flexibleTopMargin, .flexibleBottomMargin]
        overlay.addSubview(label)
        window.addSubview(overlay)
        overlay.isUserInteractionEnabled = true

        // Zoom cả màn hình như iOS gốc: lúc đầu màn cũ lùi nhẹ ra sau lớp mờ, lúc lộ ra màn mới phóng từ lớn về vừa khít.
        let rootView = { window.rootViewController?.view }
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut], animations: {
            overlay.alpha = 1
            rootView()?.transform = CGAffineTransform(scaleX: 0.93, y: 0.93)
        }, completion: { _ in
            rootView()?.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
            apply()
            // Giữ lớp phủ trên cùng (apply chèn ảnh chụp cũ lên trên).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { window.bringSubviewToFront(overlay) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                window.bringSubviewToFront(overlay)
                UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0, options: [], animations: {
                    rootView()?.transform = .identity
                }, completion: nil)
                UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut], animations: { overlay.alpha = 0 }, completion: { _ in
                    rootView()?.transform = .identity
                    overlay.removeFromSuperview()
                    running = false
                })
            }
        })
    }
}
