import UIKit

/// Nút kính dùng trên thanh điều hướng: viên thuốc chữ, nút tròn icon và nút quay lại (mũi tên + tên màn trước).
/// Mọi nút đều có nền kính + viền mảnh và kéo giãn, nảy khi chạm (GlassPillButton / GlassBackdrop).
enum GlassBar {
    static let height: CGFloat = 36

    /// Khung cố định cho nút trên thanh điều hướng: có kích thước nội tại nên iOS không bóp nút lại khi chuyển màn
    /// (nếu chỉ dùng ràng buộc, lúc đẩy/lùi màn nút bị cắt mất nửa trên như trong video).
    final class Box: UIView {
        var size: CGSize { didSet { invalidateIntrinsicContentSize(); superview?.setNeedsLayout() } }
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

/// View không nhận chạm ở vùng trống, chỉ chuyển chạm cho nút con.
final class PassthroughView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let v = super.hitTest(point, with: event)
        return v === self ? nil : v
    }
}

/// Hàng nút kính của một màn hình: nằm trong lớp phủ của GlassNavigationController, ngoài UINavigationBar
/// nên không bao giờ bị thanh điều hướng cắt khi đẩy/lùi màn.
final class GlassBarContainer: PassthroughView {
    weak var owner: UIViewController?
    var left: [UIView] = [] { didSet { reload(old: oldValue, new: left) } }
    var right: [UIView] = [] { didSet { reload(old: oldValue, new: right) } }

    private func reload(old: [UIView], new: [UIView]) {
        old.forEach { $0.removeFromSuperview() }
        new.forEach { addSubview($0) }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap: CGFloat = 8
        var x = 16 + safeAreaInsets.left
        for v in left {
            let s = v.intrinsicContentSize
            v.frame = CGRect(x: x, y: ((bounds.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            x += s.width + gap
        }
        var r = bounds.width - 16 - safeAreaInsets.right
        for v in right {
            let s = v.intrinsicContentSize
            v.frame = CGRect(x: r - s.width, y: ((bounds.height - s.height) / 2).rounded(), width: s.width, height: s.height)
            r -= s.width + gap
        }
    }
}

private var glassLeftKey = 0
private var glassRightKey = 0

extension UIViewController {
    var glassLeft: [UIBarButtonItem]? { return objc_getAssociatedObject(self, &glassLeftKey) as? [UIBarButtonItem] }
    var glassRight: [UIBarButtonItem]? { return objc_getAssociatedObject(self, &glassRightKey) as? [UIBarButtonItem] }

    /// Đặt nút kính cho thanh trên: nil = giữ nguyên, [] = xoá. Nút kính hiển thị ở lớp phủ ngoài thanh điều hướng;
    /// chế độ Material 3 dùng nút thanh chuẩn.
    func setGlassBar(left: [UIBarButtonItem]? = nil, right: [UIBarButtonItem]? = nil) {
        if let l = left { apply(l, left: true) }
        if let r = right { apply(r, left: false) }
        (navigationController as? GlassNavigationController)?.syncGlassButtons(for: self)
    }

    private func apply(_ items: [UIBarButtonItem], left: Bool) {
        let glass = !items.isEmpty && items.allSatisfy { $0.customView is GlassBar.Box }
        let stored: [UIBarButtonItem]? = glass ? items : (items.isEmpty ? [] : nil)
        if left { objc_setAssociatedObject(self, &glassLeftKey, stored, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
        else { objc_setAssociatedObject(self, &glassRightKey, stored, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
        if left { navigationItem.leftBarButtonItems = glass ? nil : items }
        else { navigationItem.rightBarButtonItems = glass ? nil : items }
    }

    /// Gắn popover vào nút bên phải đầu tiên (nút kính hoặc nút thanh chuẩn).
    func anchorPopover(_ p: UIPopoverPresentationController?) {
        guard let p = p else { return }
        if let box = glassRight?.first?.customView {
            p.sourceView = box
            p.sourceRect = box.bounds
        } else {
            p.barButtonItem = navigationItem.rightBarButtonItems?.first
        }
    }
}
