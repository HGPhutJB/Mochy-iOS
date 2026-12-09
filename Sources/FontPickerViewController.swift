import UIKit

/// Chọn phông chữ: mặc định, 10 font có sẵn, và font .ttf/.otf do người dùng thêm. Mỗi dòng hiện bằng chính font đó kèm dòng xem trước.
final class FontPickerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private let table = UITableView(frame: .zero, style: .grouped)
    private var selected = AppFont.selectedId
    private let previewText = "Mochy · Bài hát yêu thích 123"

    private var customs: [AppFont.Custom] { return AppFont.customs }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Phông chữ")
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = Theme.background
        table.translatesAutoresizingMaskIntoConstraints = false
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.separatorColor = Theme.separator
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
    }

    // MARK: - Bảng

    private func ids(in section: Int) -> [String] {
        switch section {
        case 0: return [AppFont.systemId] + AppFont.families.map { $0.id }
        case 1: return customs.map { "custom:" + $0.postScript }
        default: return []
        }
    }

    func numberOfSections(in tableView: UITableView) -> Int { return 3 }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return section == 2 ? 1 : ids(in: section).count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return L("Có sẵn")
        case 1: return customs.isEmpty ? nil : L("Font của bạn")
        default: return nil
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch section {
        case 2: return L("Thêm tệp .ttf hoặc .otf từ ứng dụng Tệp. Phông chữ áp dụng đầy đủ sau khi mở lại app. Ký tự tiếng Việt mà font không có sẽ dùng font hệ thống.")
        default: return nil
        }
    }

    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = Theme.secondaryText
    }

    func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {
        (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = Theme.secondaryText
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.backgroundColor = Theme.cellBackground
        cell.textLabel?.textColor = Theme.primaryText
        cell.detailTextLabel?.textColor = Theme.secondaryText
        if indexPath.section == 2 {
            cell.textLabel?.text = L("Thêm font…")
            cell.textLabel?.font = Theme.bold(16)
            cell.textLabel?.textColor = Theme.accent
            cell.detailTextLabel?.text = nil
            return cell
        }
        let id = ids(in: indexPath.section)[indexPath.row]
        cell.textLabel?.text = AppFont.title(for: id)
        cell.textLabel?.font = AppFont.sample(id: id, size: 18)
        cell.detailTextLabel?.text = previewText
        cell.detailTextLabel?.font = AppFont.sample(id: id, size: 14)
        cell.accessoryType = id == selected ? .checkmark : .none
        cell.tintColor = Theme.accent
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 2 { pickFile(); return }
        let id = ids(in: indexPath.section)[indexPath.row]
        selected = id
        AppFont.selectedId = id
        Haptics.tap()
        tableView.reloadData()
        Toast.show(L("Đã chọn. Mở lại app để áp dụng toàn bộ."))
    }

    func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool { return indexPath.section == 1 }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.section == 1 else { return }
        let item = customs[indexPath.row]
        AppFont.removeCustom(item)
        selected = AppFont.selectedId
        tableView.reloadData()
    }

    // MARK: - Thêm font

    private func pickFile() {
        let picker = UIDocumentPickerViewController(documentTypes: ["public.truetype-ttf-font", "public.opentype-font", "public.font", "public.truetype-font"], in: .import)
        picker.delegate = self
        present(picker, animated: true, completion: nil)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        var last: AppFont.Custom?
        var failed = 0
        for url in urls {
            do { last = try AppFont.importFont(from: url) } catch { failed += 1 }
        }
        if let item = last {
            selected = "custom:" + item.postScript
            AppFont.selectedId = selected
            Toast.show(Lf("Đã thêm font: %@. Mở lại app để áp dụng.", item.title))
        }
        if failed > 0 { Toast.show(L("Không đọc được tệp font này.")) }
        table.reloadData()
    }
}
