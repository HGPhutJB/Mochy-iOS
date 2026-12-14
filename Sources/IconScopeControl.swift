import UIKit

/// Thanh chọn phạm vi tìm kiếm chỉ có icon (nhạc / sách / tài khoản), viên thuốc bo tròn, mục chọn tô màu nhấn.
final class IconScopeControl: UIControl {
    private var buttons: [UIButton] = []
    private let highlight = UIView()
    private let icons: [UIImage]

    var selectedSegmentIndex = 0 {
        didSet {
            guard selectedSegmentIndex != oldValue else { return }
            refresh(animated: window != nil)
        }
    }

    init(icons: [UIImage]) {
        self.icons = icons
        super.init(frame: .zero)
        backgroundColor = Theme.isDark ? UIColor(white: 1, alpha: 0.12) : UIColor(white: 0, alpha: 0.07)
        highlight.isUserInteractionEnabled = false
        addSubview(highlight)
        for (i, icon) in icons.enumerated() {
            let b = UIButton(type: .custom)
            b.setImage(icon.withRenderingMode(.alwaysTemplate), for: .normal)
            b.tag = i
            b.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            b.accessibilityLabel = [L("Nhạc"), L("Sách"), L("Tài khoản")][min(i, 2)]
            addSubview(b)
            buttons.append(b)
        }
        addGlassBorder(.pill)
        refresh(animated: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    override var tintColor: UIColor! {
        didSet { refresh(animated: false) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        let w = bounds.width / CGFloat(max(1, buttons.count))
        for (i, b) in buttons.enumerated() { b.frame = CGRect(x: CGFloat(i) * w, y: 0, width: w, height: bounds.height) }
        highlight.layer.cornerRadius = (bounds.height - 6) / 2
        highlight.frame = highlightFrame()
    }

    private func highlightFrame() -> CGRect {
        let w = bounds.width / CGFloat(max(1, buttons.count))
        return CGRect(x: CGFloat(selectedSegmentIndex) * w + 3, y: 3, width: w - 6, height: bounds.height - 6)
    }

    private func refresh(animated: Bool) {
        let apply = {
            if UIStyle.android {
                // Kiểu Android: chip chọn = trắng (sáng: đen), chip thường = #121214 (sáng: #F0F0F0).
                self.backgroundColor = Theme.isDark ? UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1) : UIColor(white: 0.94, alpha: 1)
                self.highlight.backgroundColor = Theme.isDark ? .white : .black
                self.highlight.frame = self.highlightFrame()
                for (i, b) in self.buttons.enumerated() {
                    b.tintColor = i == self.selectedSegmentIndex ? (Theme.isDark ? .black : .white) : Theme.secondaryText
                }
                return
            }
            self.highlight.backgroundColor = Theme.accent
            self.highlight.frame = self.highlightFrame()
            for (i, b) in self.buttons.enumerated() {
                b.tintColor = i == self.selectedSegmentIndex ? .white : Theme.secondaryText
            }
        }
        if animated {
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.5,
                           options: [.allowUserInteraction], animations: apply, completion: nil)
        } else {
            apply()
        }
    }

    @objc private func tapped(_ b: UIButton) {
        guard b.tag != selectedSegmentIndex else { return }
        Haptics.tap()
        selectedSegmentIndex = b.tag
        sendActions(for: .valueChanged)
    }
}
