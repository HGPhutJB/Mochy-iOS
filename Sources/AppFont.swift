import UIKit
import CoreText

/// Phông chữ của app: mặc định (SF), 10 font có sẵn trong iOS và các font .ttf/.otf do người dùng thêm.
/// Mọi chữ đi qua `Theme.regular/bold/heavy` và `AppFont.system` nên đổi ở đây là đổi cả app (áp dụng đầy đủ sau khi mở lại app).
enum AppFont {
    struct Family {
        let id: String
        let title: String
        let regular: String
        let bold: String
        let heavy: String?
    }

    /// 10 font có sẵn trong iOS (không tăng dung lượng app). Ký tự tiếng Việt thiếu trong font nào thì iOS tự mượn từ font hệ thống.
    static let families: [Family] = [
        Family(id: "avenirnext", title: "Avenir Next", regular: "AvenirNext-Regular", bold: "AvenirNext-Bold", heavy: "AvenirNext-Heavy"),
        Family(id: "helveticaneue", title: "Helvetica Neue", regular: "HelveticaNeue", bold: "HelveticaNeue-Bold", heavy: nil),
        Family(id: "futura", title: "Futura", regular: "Futura-Medium", bold: "Futura-Bold", heavy: "Futura-CondensedExtraBold"),
        Family(id: "gillsans", title: "Gill Sans", regular: "GillSans", bold: "GillSans-Bold", heavy: nil),
        Family(id: "optima", title: "Optima", regular: "Optima-Regular", bold: "Optima-Bold", heavy: "Optima-ExtraBlack"),
        Family(id: "trebuchet", title: "Trebuchet MS", regular: "TrebuchetMS", bold: "TrebuchetMS-Bold", heavy: nil),
        Family(id: "georgia", title: "Georgia", regular: "Georgia", bold: "Georgia-Bold", heavy: nil),
        Family(id: "palatino", title: "Palatino", regular: "Palatino-Roman", bold: "Palatino-Bold", heavy: nil),
        Family(id: "didot", title: "Didot", regular: "Didot", bold: "Didot-Bold", heavy: nil),
        Family(id: "menlo", title: "Menlo", regular: "Menlo-Regular", bold: "Menlo-Bold", heavy: nil)
    ]

    struct Custom: Codable, Equatable {
        var file: String
        var postScript: String
        var title: String
    }

    static let systemId = "system"
    private static let idKey = "font.id"
    private static let customsKey = "font.customs"

    /// Đọc một lần ở lần dùng đầu tiên (đồng thời nạp các font người dùng đã thêm) rồi nhớ lại: `font` được gọi hàng trăm lần mỗi màn hình.
    private static var current: String = {
        registerAll()
        return UserDefaults.standard.string(forKey: idKey) ?? systemId
    }()

    /// Id đang chọn; đổi chỉ có hiệu lực đầy đủ sau khi mở lại app (các màn hình đã dựng giữ font cũ).
    static var selectedId: String {
        get { return UserDefaults.standard.string(forKey: idKey) ?? systemId }
        set { UserDefaults.standard.set(newValue, forKey: idKey) }
    }

    static var customs: [Custom] {
        get {
            guard let data = UserDefaults.standard.data(forKey: customsKey),
                  let list = try? JSONDecoder().decode([Custom].self, from: data) else { return [] }
            return list
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: customsKey) }
    }

    // MARK: - Lấy font

    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        let id = current
        // Kiểu Android: Inter, mọi kiểu chữ đều SemiBold như Typography của bản Android (đậm hơn thì Bold).
        if id == systemId, UIStyle.android,
           let inter = UIFont(name: weight >= .bold ? "Inter24pt-Bold" : "Inter24pt-SemiBold", size: size) { return inter }
        if id == systemId { return UIFont.systemFont(ofSize: size, weight: weight) }
        if let f = families.first(where: { $0.id == id }) {
            var name = weight >= .semibold ? f.bold : f.regular
            if weight >= .heavy, let h = f.heavy { name = h }
            return UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size, weight: weight)
        }
        if id.hasPrefix("custom:"), let base = UIFont(name: String(id.dropFirst(7)), size: size) {
            if weight >= .semibold,
               let d = base.fontDescriptor.withSymbolicTraits(.traitBold) { return UIFont(descriptor: d, size: size) }
            return base
        }
        return UIFont.systemFont(ofSize: size, weight: weight)
    }

    /// Thay cho `UIFont.systemFont(ofSize:weight:)` ở các màn hình dựng tay.
    static func system(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont { return font(size, weight) }

    /// Font để hiển thị mẫu trong danh sách chọn (không phụ thuộc font đang chọn).
    static func sample(id: String, size: CGFloat) -> UIFont {
        if let f = families.first(where: { $0.id == id }), let font = UIFont(name: f.regular, size: size) { return font }
        if id.hasPrefix("custom:"), let font = UIFont(name: String(id.dropFirst(7)), size: size) { return font }
        return UIFont.systemFont(ofSize: size)
    }

    static func title(for id: String) -> String {
        if id == systemId { return L("Mặc định (SF Pro)") }
        if let f = families.first(where: { $0.id == id }) { return f.title }
        if id.hasPrefix("custom:") { return customs.first { "custom:" + $0.postScript == id }?.title ?? L("Font tuỳ chỉnh") }
        return L("Mặc định (SF Pro)")
    }

    // MARK: - Font tuỳ chỉnh (.ttf / .otf)

    private static var directory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("CustomFonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func registerAll() {
        let dir = directory
        for c in customs { register(dir.appendingPathComponent(c.file)) }
    }

    @discardableResult
    private static func register(_ url: URL) -> Bool {
        var error: Unmanaged<CFError>?
        if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) { return true }
        // Đã đăng ký rồi (nạp lại cùng tệp) cũng coi là được.
        if let e = error?.takeRetainedValue(), CFErrorGetCode(e) == CTFontManagerError.alreadyRegistered.rawValue { return true }
        return false
    }

    enum ImportError: Error { case unreadable, invalid }

    /// Chép tệp vào thư mục của app, đăng ký và lưu vào danh sách. Trả về font vừa thêm.
    static func importFont(from source: URL) throws -> Custom {
        let secured = source.startAccessingSecurityScopedResource()
        defer { if secured { source.stopAccessingSecurityScopedResource() } }
        let name = source.lastPathComponent
        let dest = directory.appendingPathComponent(name)
        do {
            if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
            try FileManager.default.copyItem(at: source, to: dest)
        } catch { throw ImportError.unreadable }
        guard let provider = CGDataProvider(url: dest as CFURL), let cg = CGFont(provider),
              let ps = cg.postScriptName as String? else {
            try? FileManager.default.removeItem(at: dest)
            throw ImportError.invalid
        }
        guard register(dest), UIFont(name: ps, size: 12) != nil else {
            try? FileManager.default.removeItem(at: dest)
            throw ImportError.invalid
        }
        let full = (cg.fullName as String?) ?? ps
        let item = Custom(file: name, postScript: ps, title: full)
        var list = customs.filter { $0.postScript != ps }
        list.append(item)
        customs = list
        return item
    }

    static func removeCustom(_ item: Custom) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(item.file))
        customs = customs.filter { $0 != item }
        if selectedId == "custom:" + item.postScript { selectedId = systemId }
    }
}
