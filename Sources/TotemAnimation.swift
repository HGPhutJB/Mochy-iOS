//
//  TotemAnimation.swift
//  Mochy Remake
//
//  Chuyển động "totem" (phóng to, xoay hai vòng, giữ lại một nhịp, rồi thu nhỏ biến mất) dựng bằng đường cong thời gian
//  tự tính và các khung hình lấy mẫu 60 lần/giây. Chỉ là chuyển động: không dùng hình, texture hay âm thanh của Minecraft.
//
//  Hình dạng đường cong lấy theo hiệu ứng "Totem of Undying" mà người dùng đưa video mẫu: ở đầu vật thể nhỏ xíu và xoay
//  nghiêng như tấm bìa, phóng to rất nhanh rồi gần như đứng yên ở kích thước lớn (chỉ lắc nhẹ), cuối cùng thu nhỏ và xoay
//  nghiêng trở lại. Hai hằng số 720° (xoay hai vòng, đỉnh quay mặt trước ra) và 6° (độ lắc) tự chọn để khớp video đó.
//

import UIKit

enum Totem {
    /// Đường cong "vút lên rồi giữ": 0 → ~0,5 (cao nguyên kéo dài ở giữa) → 1. Ở hai đầu tăng giảm rất nhanh.
    static func swoop(_ f: CGFloat) -> CGFloat {
        let f = min(1, max(0, f))
        let f2 = f * f, f3 = f2 * f, f4 = f2 * f2, f5 = f4 * f
        return 10.25 * f5 - 24.95 * f4 + 25.5 * f3 - 13.8 * f2 + 4 * f
    }

    /// 0 ở hai đầu, 1 ở cao nguyên giữa: dùng cho kích thước, độ xoay và độ dịch chuyển.
    static func lift(_ f: CGFloat) -> CGFloat {
        return max(0, sin(.pi * swoop(f)))
    }

    /// Phép biến đổi 3D: thu phóng → xoay (quanh trục dọc và hai trục lắc) → phối cảnh.
    static func transform(scale: CGFloat, spin: CGFloat, tilt: CGFloat) -> CATransform3D {
        var t = CATransform3DIdentity
        t.m34 = -1.0 / 850.0
        t = CATransform3DRotate(t, tilt, 0, 0, 1)
        t = CATransform3DRotate(t, tilt, 1, 0, 0)
        t = CATransform3DRotate(t, spin, 0, 1, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        return t
    }

    /// Độ lắc nhẹ trong lúc giữ (6° nhân biên độ).
    static func wobble(_ u: CGFloat, amount: CGFloat) -> CGFloat {
        return 6 * .pi / 180 * cos(8 * u) * amount
    }

    /// Chạy hoạt ảnh vị trí + biến đổi cho `layer`. `frame` nhận tiến độ 0…1 và trả về (vị trí, biến đổi).
    /// Giá trị cuối được gán thẳng vào layer nên không bị giật về chỗ cũ khi hoạt ảnh kết thúc.
    static func run(on layer: CALayer, duration: CFTimeInterval, key: String, frame: (CGFloat) -> (CGPoint, CATransform3D)) {
        let n = max(2, Int(duration * 60))
        var positions: [NSValue] = []
        var transforms: [NSValue] = []
        positions.reserveCapacity(n + 1)
        transforms.reserveCapacity(n + 1)
        for i in 0...n {
            let f = frame(CGFloat(i) / CGFloat(n))
            positions.append(NSValue(cgPoint: f.0))
            transforms.append(NSValue(caTransform3D: f.1))
        }
        let last = frame(1)
        layer.isDoubleSided = true
        layer.position = last.0
        layer.transform = last.1
        let p = CAKeyframeAnimation(keyPath: "position")
        p.values = positions
        p.calculationMode = .linear
        let t = CAKeyframeAnimation(keyPath: "transform")
        t.values = transforms
        t.calculationMode = .linear
        let group = CAAnimationGroup()
        group.animations = [p, t]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(group, forKey: key)
    }

    /// Làm mượt 0…1 (vào chậm, ra chậm).
    static func smooth(_ w: CGFloat) -> CGFloat {
        let w = min(1, max(0, w))
        return w * w * w * (w * (w * 6 - 15) + 10)
    }
}

/// Trái tim bay từ nút lên giữa màn hình, chạy totem rồi bay về đúng chỗ cũ.
final class HeartTotemView: UIView {
    private static let red = UIColor(red: 1, green: 0.1, blue: 0.27, alpha: 1)
    private static let duration: CFTimeInterval = 1.5
    private let heart = CAShapeLayer()
    /// Đang có một trái tim bay: bấm thích lại trong lúc đó thì không chồng thêm hiệu ứng.
    private(set) static var isPlaying = false

    /// `button` là nút đang chứa trái tim; `hover` là chỗ trái tim dừng lại ở giữa. `onLand` chạy lúc tim vừa về tới nút.
    static func play(in host: UIView, from button: UIView, hover: CGPoint, onLand: @escaping () -> Void) {
        guard !UIAccessibility.isReduceMotionEnabled, !isPlaying, let parent = button.superview else { onLand(); return }
        let start = parent.convert(button.center, to: host)
        isPlaying = true
        let v = HeartTotemView(covering: host.bounds)
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(v)
        v.run(start: start, hover: hover, host: host, onLand: onLand)
    }

    private init(covering frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    private func run(start: CGPoint, hover: CGPoint, host: UIView, onLand: @escaping () -> Void) {
        let base: CGFloat = 100
        heart.bounds = CGRect(x: 0, y: 0, width: base, height: base)
        heart.path = HeartShape.path(in: heart.bounds).cgPath
        heart.fillColor = HeartTotemView.red.cgColor
        heart.strokeColor = UIColor.white.cgColor
        heart.lineWidth = 3
        heart.lineJoin = .round
        heart.shadowColor = HeartTotemView.red.cgColor
        heart.shadowOpacity = 0.55
        heart.shadowRadius = 18
        heart.shadowOffset = .zero
        layer.addSublayer(heart)

        let s0: CGFloat = 22 / base                                   // bằng cỡ trái tim trong nút
        let peak: CGFloat = max(110, min(150, host.bounds.width * 0.34)) / base
        let dur = HeartTotemView.duration
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.removeFromSuperview()
            HeartTotemView.isPlaying = false
            onLand()
        }
        Totem.run(on: heart, duration: dur, key: "totem") { u in
            let lift = Totem.lift(u)
            let scale = s0 + (peak - s0) * lift
            let pos = CGPoint(x: start.x + (hover.x - start.x) * lift, y: start.y + (hover.y - start.y) * lift)
            return (pos, Totem.transform(scale: scale, spin: 4 * .pi * lift, tilt: Totem.wobble(u, amount: lift)))
        }
        CATransaction.commit()
    }
}
