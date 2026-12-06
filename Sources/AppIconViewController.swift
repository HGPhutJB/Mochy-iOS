import UIKit

/// Chọn biểu tượng ứng dụng: biểu tượng gốc và 10 biểu tượng Giáng sinh (khai báo trong Info.plist, tệp XmasXxx@2x/@3x.png).
final class AppIconViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private struct Option { let key: String?; let file: String; let title: String }

    private let options: [Option] = [
        Option(key: nil, file: "AppIcon60x60", title: L("Mặc định")),
        Option(key: "XmasRed", file: "XmasRed", title: L("Đỏ truyền thống")),
        Option(key: "XmasPine", file: "XmasPine", title: L("Xanh thông")),
        Option(key: "XmasGold", file: "XmasGold", title: L("Vàng kim")),
        Option(key: "XmasNight", file: "XmasNight", title: L("Đêm sao")),
        Option(key: "XmasLights", file: "XmasLights", title: L("Đèn đêm")),
        Option(key: "XmasIce", file: "XmasIce", title: L("Băng giá")),
        Option(key: "XmasSnow", file: "XmasSnow", title: L("Tuyết trắng")),
        Option(key: "XmasCandy", file: "XmasCandy", title: L("Kẹo gậy")),
        Option(key: "XmasAccent", file: "XmasAccent", title: L("Màu nhấn")),
        Option(key: "XmasTree", file: "XmasTree", title: L("Cây thông"))
    ]

    private let tableView = UITableView(frame: .zero, style: .plain)

    /// Tên biểu tượng đang dùng ("Mặc định" nếu chưa đổi) để hiện ở màn Cài đặt.
    static var currentName: String {
        let key = UIApplication.shared.alternateIconName
        return AppIconViewController().options.first { $0.key == key }?.title ?? L("Mặc định")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("Biểu tượng ứng dụng")
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = Theme.background
        tableView.frame = view.bounds
        tableView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 76
        tableView.dataSource = self
        tableView.delegate = self
        view.addSubview(tableView)
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { return options.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let option = options[indexPath.row]
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        cell.backgroundColor = .clear
        cell.selectionStyle = .none
        cell.textLabel?.text = option.title
        cell.textLabel?.font = Theme.bold(16)
        cell.textLabel?.textColor = Theme.primaryText
        let size = CGSize(width: 56, height: 56)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        let rect = CGRect(origin: .zero, size: size)
        UIBezierPath(roundedRect: rect, cornerRadius: 13).addClip()
        UIImage(named: option.file)?.draw(in: rect)
        let thumb = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        cell.imageView?.image = thumb
        let selected = option.key == UIApplication.shared.alternateIconName
        cell.accessoryType = selected ? .checkmark : .none
        cell.tintColor = Theme.accent
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let option = options[indexPath.row]
        guard UIApplication.shared.supportsAlternateIcons else {
            Toast.show(L("Thiết bị không hỗ trợ đổi biểu tượng."))
            return
        }
        guard option.key != UIApplication.shared.alternateIconName else { return }
        UIApplication.shared.setAlternateIconName(option.key) { [weak self] error in
            DispatchQueue.main.async {
                if let error = error {
                    Toast.show(error.localizedDescription)
                } else {
                    Haptics.tap()
                }
                self?.tableView.reloadData()
            }
        }
    }
}
