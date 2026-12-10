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

    private func apply() {
        NotificationCenter.default.post(name: .themeChanged, object: nil)
    }

    // MARK: - Bảng

    func numberOfSections(in tableView: UITableView) -> Int { return 3 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return skins.count
        case 1: return SkinScreen.allCases.count
        default: return 3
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
            apply()
        case 1:
            chooseOverride(for: SkinScreen.allCases[indexPath.row], from: tableView.cellForRow(at: indexPath))
        default:
            guard indexPath.row == 2 else { return }
            UIStyle.resetTweaks()
            apply()
        }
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
