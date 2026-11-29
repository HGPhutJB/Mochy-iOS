import UIKit

/// Nút kính dùng trên thanh điều hướng: viên thuốc chữ, nút tròn icon và nút quay lại (mũi tên + tên màn trước).
/// Mọi nút đều có nền kính + viền mảnh và kéo giãn, nảy khi chạm (GlassPillButton / GlassBackdrop).
enum GlassBar {
    static let height: CGFloat = 36

    /// Khung cố định cho nút trên thanh điều hướng: có kích thước nội tại nên iOS không bóp nút lại khi chuyển màn
    /// (nếu chỉ dùng ràng buộc, lúc đẩy/lùi màn nút bị cắt mất nửa trên như trong video).
    final class Box: UIView {
        var size: CGSize { didSet { invalidateIntrinsicContentSize() } }
        init(size: CGSize, button: UIView) {
            self.size = size
            super.init(frame: CGRect(origin: .zero, size: size))
            clipsToBounds = false
            button.frame = bounds
            button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(button)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }
        override var intrinsicContentSize: CGSize { return size }
        override func sizeThatFits(_ size: CGSize) -> CGSize { return self.size }
    }

    private static func item(_ button: UIButton, width: CGFloat, height: CGFloat) -> UIBarButtonItem {
        return UIBarButtonItem(customView: Box(size: CGSize(width: width, height: height), button: button))
    }

    /// Viên thuốc chữ ("Nhập", "Xong", "Sắp xếp"…).
    static func pill(title: String, accent: Bool = false, target: Any?, action: Selector) -> UIBarButtonItem {
        if Mat.active { return UIBarButtonItem(title: title, style: accent ? .done : .plain, target: target, action: action) }
        let b = GlassPillButton(frame: .zero)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        b.setTitleColor(accent ? Theme.accent : Theme.primaryText, for: .normal)
        b.addTarget(target, action: action, for: .touchUpInside)
        let w = ceil((title as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 15, weight: .semibold)]).width) + 32
        return item(b, width: max(54, w), height: height)
    }

    /// Nút tròn kính chỉ có icon (dấu cộng, ⋯, chia sẻ…).
    static func circle(icon: UIImage, accent: Bool = false, target: Any?, action: Selector) -> UIBarButtonItem {
        if Mat.active { return UIBarButtonItem(image: icon.withRenderingMode(.alwaysTemplate), style: .plain, target: target, action: action) }
        let b = GlassPillButton(frame: .zero)
        b.setImage(icon.withRenderingMode(.alwaysTemplate), for: .normal)
        b.tintColor = accent ? Theme.accent : Theme.primaryText
        b.addTarget(target, action: action, for: .touchUpInside)
        return item(b, width: height + 4, height: height + 4)
    }

    /// Nút quay lại: mũi tên vẽ tay + tên màn trước trong một viên thuốc kính.
    static func back(title: String?, target: Any?, action: Selector) -> UIBarButtonItem {
        let b = GlassPillButton(frame: .zero)
        b.setImage(Icons.back(18).withRenderingMode(.alwaysTemplate), for: .normal)
        b.tintColor = Theme.primaryText
        let font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        var width: CGFloat = height + 4
        if let t = title, !t.isEmpty {
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = font
            b.titleLabel?.lineBreakMode = .byTruncatingTail
            b.setTitleColor(Theme.primaryText, for: .normal)
            b.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4)
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 18)
            let textW = min(110, ceil((t as NSString).size(withAttributes: [.font: font]).width))
            width = 10 + 18 + 4 + textW + 18
        }
        b.addTarget(target, action: action, for: .touchUpInside)
        return item(b, width: width, height: height)
    }

    /// Đổi chữ của viên thuốc đã tạo (ví dụ "Sắp xếp" ↔ "Xong sắp xếp") và co giãn theo độ dài mới.
    static func setTitle(_ item: UIBarButtonItem?, _ title: String) {
        guard let box = item?.customView as? Box, let b = box.subviews.first as? UIButton else { item?.title = title; return }
        b.setTitle(title, for: .normal)
        let w = ceil((title as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 15, weight: .semibold)]).width) + 32
        box.size = CGSize(width: max(54, w), height: box.size.height)
    }
}
