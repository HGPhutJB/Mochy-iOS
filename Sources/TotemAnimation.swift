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
    /// Đang có một trái tim bay: bấm thích lại trong lúc đó thì không chồng thêm hiệu ứng.
    private(set) static var isPlaying = false

    /// `button` là nút đang chứa trái tim; `hover` là chỗ trái tim dừng lại ở giữa. `onLand` chạy lúc tim vừa về tới nút.
    enum Kind { case like, unlike }

    static func play(in host: UIView, from button: UIView, hover: CGPoint, kind: Kind = .like, onLand: @escaping () -> Void) {
        guard !UIAccessibility.isReduceMotionEnabled, !isPlaying, let parent = button.superview else { onLand(); return }
        let start = parent.convert(button.center, to: host)
        isPlaying = true
        let v = HeartTotemView(covering: host.bounds)
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(v)
        // Chốt an toàn: nếu hoạt ảnh bị cắt giữa chừng (đổi màn, hệ thống huỷ) mà không báo xong thì vẫn dọn và cho phép bấm lại.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak v] in
            guard let v = v, v.superview != nil else { return }
            v.removeFromSuperview()
            HeartTotemView.isPlaying = false
            onLand()
        }
        if kind == .like {
            v.run(start: start, hover: hover, host: host, onLand: onLand)
        } else {
            v.runBreak(start: start, hover: hover, host: host, onLand: onLand)
        }
    }

    private init(covering frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) chưa được hỗ trợ") }

    // MARK: - Ảnh tim (nét + mờ) và đường cong độ mờ

    private static let imageBase: CGFloat = 100
    private static let blurPad: CGFloat = 26

    /// Ảnh trái tim đã vẽ sẵn: `white` (tim trắng) hoặc đỏ viền trắng; `blur` > 0 thì làm mờ (Gaussian) kèm vầng sáng.
    private static func heartImage(white: Bool, blur: CGFloat) -> UIImage {
        let pad = blur > 0 ? blurPad : 0
        let size = CGSize(width: imageBase + pad * 2, height: imageBase + pad * 2)
        let scale = UIScreen.main.scale
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let flat = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let box = CGRect(x: pad, y: pad, width: imageBase, height: imageBase)
            let path = HeartShape.path(in: box)
            (white ? UIColor.white : red).setFill()
            path.fill()
            if !white {
                UIColor.white.setStroke()
                path.lineWidth = 3
                path.lineJoinStyle = .round
                path.stroke()
            }
        }
        guard blur > 0, let input = CIImage(image: flat), let filter = CIFilter(name: "CIGaussianBlur") else { return flat }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(Double(blur * scale), forKey: kCIInputRadiusKey)
        let context = CIContext(options: nil)
        guard let output = filter.outputImage, let cg = context.createCGImage(output, from: input.extent) else { return flat }
        return UIImage(cgImage: cg, scale: scale, orientation: .up)
    }

    /// Độ mờ 0…1 theo tiến độ: mờ khi tim đang bay (đầu và cuối, lúc nhỏ và đang chuyển động), nét khi dừng ở giữa.
    private static func flightBlur(_ u: CGFloat) -> CGFloat {
        let l = Totem.lift(u)
        return 1 - Totem.smooth(min(1, l / 0.55))
    }

    /// Gán hoạt ảnh độ mờ/đục lấy mẫu 60 lần/giây (cùng nhịp với Totem.run) cho `layer`.
    private static func animateOpacity(_ layer: CALayer, duration: CFTimeInterval, value: (CGFloat) -> CGFloat) {
        let n = max(2, Int(duration * 60))
        var values: [NSNumber] = []
        values.reserveCapacity(n + 1)
        for i in 0...n { values.append(NSNumber(value: Float(min(1, max(0, value(CGFloat(i) / CGFloat(n))))))) }
        layer.opacity = values.last?.floatValue ?? 0
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = values
        a.calculationMode = .linear
        a.duration = duration
        layer.add(a, forKey: "blurMix")
    }

    /// Thích: tim TRẮNG bay ra (mờ khi chuyển động, nét dần), đập một nhịp ở giữa, rồi vừa mờ lại vừa chuyển sang ĐỎ (đã thích), sau đó bay về nút.
    private func run(start: CGPoint, hover: CGPoint, host: UIView, onLand: @escaping () -> Void) {
        let base = HeartTotemView.imageBase
        let pad = HeartTotemView.blurPad
        let box = CGRect(x: 0, y: 0, width: base, height: base)
        let container = CALayer()
        container.bounds = box
        layer.addSublayer(container)
        let scaleFactor = UIScreen.main.scale
        func make(white: Bool, blur: CGFloat) -> CALayer {
            let l = CALayer()
            let extra = blur > 0 ? pad : 0
            l.bounds = CGRect(x: 0, y: 0, width: base + extra * 2, height: base + extra * 2)
            l.position = CGPoint(x: base / 2, y: base / 2)
            l.contents = HeartTotemView.heartImage(white: white, blur: blur).cgImage
            l.contentsScale = scaleFactor
            container.addSublayer(l)
            return l
        }
        let whiteSharp = make(white: true, blur: 0)
        let whiteBlur = make(white: true, blur: 9)
        let redSharp = make(white: false, blur: 0)
        let redBlur = make(white: false, blur: 9)

        let s0: CGFloat = 22 / base                                   // bằng cỡ trái tim trong nút
        let peak: CGFloat = max(110, min(150, host.bounds.width * 0.34)) / base
        let dur = HeartTotemView.duration
        let beatStart: CGFloat = 0.44, beatLen: CGFloat = 0.13       // một nhịp đập ở cao nguyên giữa
        let colorStart: CGFloat = 0.57, colorLen: CGFloat = 0.2      // chuyển trắng → đỏ kèm mờ

        // Độ đỏ r(u) và độ mờ b(u) (mờ khi bay, và mờ thêm giữa lúc đổi màu rồi nét lại).
        func red(_ u: CGFloat) -> CGFloat { return Totem.smooth(min(1, max(0, (u - colorStart) / colorLen))) }
        func blur(_ u: CGFloat) -> CGFloat {
            let t = min(1, max(0, (u - colorStart) / colorLen))
            return max(HeartTotemView.flightBlur(u), 0.9 * sin(.pi * t))
        }
        let d = dur
        HeartTotemView.animateOpacity(whiteSharp, duration: d) { (1 - red($0)) * (1 - blur($0)) }
        HeartTotemView.animateOpacity(whiteBlur, duration: d) { (1 - red($0)) * blur($0) }
        HeartTotemView.animateOpacity(redSharp, duration: d) { red($0) * (1 - blur($0)) }
        HeartTotemView.animateOpacity(redBlur, duration: d) { red($0) * blur($0) }

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.removeFromSuperview()
            HeartTotemView.isPlaying = false
            onLand()
        }
        Totem.run(on: container, duration: dur, key: "totem") { u in
            let lift = Totem.lift(u)
            // Nhịp đập: thu nhỏ 20% rồi về lại trong beatLen.
            let b = min(1, max(0, (u - beatStart) / beatLen))
            let beat = 1 - 0.2 * sin(.pi * b)
            let scale = (s0 + (peak - s0) * lift) * beat
            let pos = CGPoint(x: start.x + (hover.x - start.x) * lift, y: start.y + (hover.y - start.y) * lift)
            return (pos, Totem.transform(scale: scale, spin: 4 * .pi * lift, tilt: Totem.wobble(u, amount: lift)))
        }
        CATransaction.commit()
    }

    /// Bỏ thích: trái tim bay lên giữa màn hình như totem, nứt theo đường zíc zắc ở giữa, hai nửa tách ra, xoay, rơi xuống và mờ đi.
    private func runBreak(start: CGPoint, hover: CGPoint, host: UIView, onLand: @escaping () -> Void) {
        let base: CGFloat = 100
        let box = CGRect(x: 0, y: 0, width: base, height: base)
        let container = CALayer()
        container.bounds = box
        layer.addSublayer(container)
        // Bản mờ của trái tim đỏ: hiện khi tim đang bay (trước lúc nứt), cùng chuyển động với bản nét.
        let twin = CALayer()
        let twinSize = base + HeartTotemView.blurPad * 2
        twin.bounds = CGRect(x: 0, y: 0, width: twinSize, height: twinSize)
        twin.contents = HeartTotemView.heartImage(white: false, blur: 9).cgImage
        twin.contentsScale = UIScreen.main.scale
        layer.addSublayer(twin)

        // Đường nứt chạy từ trên xuống dưới qua giữa trái tim (các điểm theo tỉ lệ 0…1 của khung tim).
        let crack: [CGPoint] = [CGPoint(x: 0.52, y: 0.08), CGPoint(x: 0.44, y: 0.3), CGPoint(x: 0.57, y: 0.46),
                                CGPoint(x: 0.45, y: 0.63), CGPoint(x: 0.55, y: 0.78), CGPoint(x: 0.5, y: 0.96)]
        func pt(_ p: CGPoint) -> CGPoint { return CGPoint(x: p.x * base, y: p.y * base) }
        func half(left: Bool) -> CAShapeLayer {
            let h = CAShapeLayer()
            h.bounds = box
            let anchor = CGPoint(x: left ? 0.32 : 0.68, y: 0.55)
            h.anchorPoint = anchor
            h.position = CGPoint(x: anchor.x * base, y: anchor.y * base)
            h.path = HeartShape.path(in: box).cgPath
            h.fillColor = HeartTotemView.red.cgColor
            h.strokeColor = UIColor.white.cgColor
            h.lineWidth = 3
            h.lineJoin = .round
            // Mặt nạ: nửa trái hoặc nửa phải của khung, cắt theo đường nứt.
            let poly = UIBezierPath()
            let edge: CGFloat = left ? -20 : base + 20
            poly.move(to: CGPoint(x: edge, y: -20))
            for p in crack { poly.addLine(to: pt(p)) }
            poly.addLine(to: CGPoint(x: edge, y: base + 20))
            poly.close()
            let m = CAShapeLayer()
            m.path = poly.cgPath
            h.mask = m
            return h
        }
        let leftHalf = half(left: true)
        let rightHalf = half(left: false)
        container.addSublayer(leftHalf)
        container.addSublayer(rightHalf)
        container.shadowColor = HeartTotemView.red.cgColor
        container.shadowOpacity = 0.45
        container.shadowRadius = 16
        container.shadowOffset = .zero

        let line = CAShapeLayer()
        line.bounds = box
        line.position = CGPoint(x: base / 2, y: base / 2)
        let path = UIBezierPath()
        path.move(to: pt(crack[0]))
        for p in crack.dropFirst() { path.addLine(to: pt(p)) }
        line.path = path.cgPath
        line.fillColor = nil
        line.strokeColor = UIColor(white: 0.1, alpha: 0.9).cgColor
        line.lineWidth = 3.5
        line.lineCap = .round
        line.lineJoin = .round
        line.strokeEnd = 0
        container.addSublayer(line)

        // Bỏ thích: tim bay lên → đập một nhịp (thu nhỏ 20% rồi về) → nứt → vỡ làm đôi, kèm các mảnh vụn bắn ra rồi rơi.
        let dur: CFTimeInterval = 2.2
        let s0: CGFloat = 22 / base
        let peak: CGFloat = max(110, min(150, host.bounds.width * 0.34)) / base
        let now = CACurrentMediaTime()
        let tBeat: CFTimeInterval = 0.62, beatDur: CFTimeInterval = 0.22
        let tCrack: CFTimeInterval = 0.92, crackDraw: CFTimeInterval = 0.14
        let tSplit = tCrack + crackDraw, splitDur: CFTimeInterval = 0.8

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.removeFromSuperview()
            HeartTotemView.isPlaying = false
            onLand()
        }
        let flight: (CGFloat) -> (CGPoint, CATransform3D) = { u in
            let lift = Totem.lift(u)
            let b = min(1, max(0, (CFTimeInterval(u) * dur - tBeat) / beatDur))
            let beat = 1 - 0.2 * sin(.pi * CGFloat(b))
            let scale = (s0 + (peak - s0) * lift) * beat
            let pos = CGPoint(x: start.x + (hover.x - start.x) * lift, y: start.y + (hover.y - start.y) * lift)
            return (pos, Totem.transform(scale: scale, spin: 4 * .pi * lift, tilt: Totem.wobble(u, amount: lift)))
        }
        Totem.run(on: container, duration: dur, key: "totem", frame: flight)
        Totem.run(on: twin, duration: dur, key: "totem", frame: flight)
        let crackAt = CGFloat(tCrack / dur)
        let mix: (CGFloat) -> CGFloat = { u in u >= crackAt ? 0 : HeartTotemView.flightBlur(u) }
        HeartTotemView.animateOpacity(twin, duration: dur) { mix($0) }
        HeartTotemView.animateOpacity(container, duration: dur) { 1 - mix($0) }

        // Vết nứt vẽ dần từ trên xuống.
        let draw = CABasicAnimation(keyPath: "strokeEnd")
        draw.fromValue = 0
        draw.toValue = 1
        draw.duration = crackDraw
        draw.beginTime = now + tCrack
        draw.fillMode = .both
        draw.timingFunction = CAMediaTimingFunction(name: .easeIn)
        line.strokeEnd = 1
        line.add(draw, forKey: "draw")
        let lineFade = CABasicAnimation(keyPath: "opacity")
        lineFade.fromValue = 1
        lineFade.toValue = 0
        lineFade.duration = 0.12
        lineFade.beginTime = now + tSplit
        lineFade.fillMode = .both
        line.opacity = 0
        line.add(lineFade, forKey: "lineFade")

        // Hai nửa tách ra: trượt ngang ra hai bên, rơi xuống nhanh dần, xoay ngược chiều nhau và mờ đi.
        func fall(_ h: CALayer, dir: CGFloat) {
            let dx = CABasicAnimation(keyPath: "transform.translation.x")
            dx.fromValue = 0
            dx.toValue = dir * 34
            dx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            let dy = CABasicAnimation(keyPath: "transform.translation.y")
            dy.fromValue = 0
            dy.toValue = 120
            dy.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.9, 0.6)
            let rot = CABasicAnimation(keyPath: "transform.rotation.z")
            rot.fromValue = 0
            rot.toValue = dir * 0.6
            rot.timingFunction = CAMediaTimingFunction(name: .easeIn)
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.beginTime = splitDur * 0.45
            fade.duration = splitDur * 0.55
            fade.fillMode = .both
            let g = CAAnimationGroup()
            g.animations = [dx, dy, rot, fade]
            g.duration = splitDur
            g.beginTime = now + tSplit
            g.fillMode = .both
            g.isRemovedOnCompletion = false
            h.opacity = 0
            h.add(g, forKey: "split")
        }
        fall(leftHalf, dir: -1)
        fall(rightHalf, dir: 1)
        spawnDebris(crack: crack.map(pt), base: base, scale: peak, hover: hover, at: now + tSplit)
        DispatchQueue.main.asyncAfter(deadline: .now() + tCrack) { Haptics.tap() }
        CATransaction.commit()
    }

    /// Mảnh vụn của trái tim vỡ: các mảnh đỏ viền trắng bắn ra từ đường nứt, rơi theo trọng lực, xoay và mờ dần.
    private func spawnDebris(crack: [CGPoint], base: CGFloat, scale: CGFloat, hover: CGPoint, at begin: CFTimeInterval) {
        var rng = SystemRandomNumberGenerator()
        let count = 18
        let gravity: CGFloat = 1100
        for i in 0..<count {
            // Điểm xuất phát nằm dọc đường nứt (đổi từ toạ độ khung tim sang toạ độ màn hình).
            let seg = Int.random(in: 0..<(crack.count - 1), using: &rng)
            let t = CGFloat.random(in: 0...1, using: &rng)
            let a = crack[seg], b = crack[seg + 1]
            let local = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            let start = CGPoint(x: hover.x + (local.x - base / 2) * scale, y: hover.y + (local.y - base / 2) * scale)
            // Mảnh nhỏ hình tam giác/tứ giác lệch, cỡ 4–11pt.
            let size = CGFloat.random(in: 4...11, using: &rng)
            let poly = UIBezierPath()
            let sides = i % 3 == 0 ? 4 : 3
            for k in 0..<sides {
                let ang = CGFloat(k) / CGFloat(sides) * 2 * .pi + CGFloat.random(in: -0.4...0.4, using: &rng)
                let r = size * CGFloat.random(in: 0.55...1, using: &rng)
                let pt = CGPoint(x: cos(ang) * r, y: sin(ang) * r)
                if k == 0 { poly.move(to: pt) } else { poly.addLine(to: pt) }
            }
            poly.close()
            let shard = CAShapeLayer()
            shard.path = poly.cgPath
            shard.fillColor = i % 4 == 0 ? UIColor.white.cgColor : HeartTotemView.red.cgColor
            shard.strokeColor = UIColor.white.cgColor
            shard.lineWidth = 1
            shard.lineJoin = .round
            shard.position = start
            shard.opacity = 0
            layer.addSublayer(shard)

            // Vận tốc ban đầu: bắn ra hai bên (theo phía của điểm nứt) và hơi lên trên, rồi rơi xuống.
            let side: CGFloat = local.x < base / 2 ? -1 : 1
            let vx = side * CGFloat.random(in: 30...210, using: &rng) + CGFloat.random(in: -40...40, using: &rng)
            let vy = -CGFloat.random(in: 60...300, using: &rng)
            let life = CFTimeInterval.random(in: 0.85...1.25, using: &rng)
            let n = max(2, Int(life * 60))
            var positions: [NSValue] = []
            for f in 0...n {
                let tt = CGFloat(f) / CGFloat(n) * CGFloat(life)
                positions.append(NSValue(cgPoint: CGPoint(x: start.x + vx * tt, y: start.y + vy * tt + 0.5 * gravity * tt * tt)))
            }
            let move = CAKeyframeAnimation(keyPath: "position")
            move.values = positions
            move.calculationMode = .linear
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = CGFloat.random(in: -9...9, using: &rng)
            let shrink = CABasicAnimation(keyPath: "transform.scale")
            shrink.fromValue = 1
            shrink.toValue = CGFloat.random(in: 0.4...0.8, using: &rng)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.55, 1]
            let g = CAAnimationGroup()
            g.animations = [move, spin, shrink, fade]
            g.duration = life
            g.beginTime = begin
            g.fillMode = .forwards
            g.isRemovedOnCompletion = false
            g.timingFunction = CAMediaTimingFunction(name: .linear)
            shard.add(g, forKey: "debris")
        }
    }
}
