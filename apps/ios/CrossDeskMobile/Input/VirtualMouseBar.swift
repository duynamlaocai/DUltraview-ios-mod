import SwiftUI
import UIKit

/// The arrow tip and the video pixel underneath it share one normalized target.
struct VirtualMouseLayout {
    let target: CGPoint
    let center: CGPoint
    let pan: CGSize

    init(video: CGRect, controls: CGSize, keyboard: CGRect?, target preferred: CGPoint?) {
        let size = VirtualMouseBar.size
        let height = VirtualMouseBar.pointerLift + size.height
        let maxX = max(0, controls.width - size.width - 8)
        let maxY = max(0, controls.height - height - 8)
        target = preferred ?? CGPoint(x: min(max((maxX - 8 - video.minX) / video.width, 0), 1),
                                      y: min(max((maxY - 16 - video.minY) / video.height, 0), 1))
        let projected = CGPoint(x: video.minX + target.x * video.width, y: video.minY + target.y * video.height)
        var tip = CGPoint(x: min(max(projected.x, 0), maxX), y: min(max(projected.y, 0), maxY))
        if let keyboard, keyboard.intersects(CGRect(origin: tip, size: CGSize(width: size.width, height: height))) {
            tip.y = keyboard.minY >= height + 6 ? keyboard.minY - height - 6 : min(maxY, keyboard.maxY + 6)
        }
        center = CGPoint(x: tip.x + size.width / 2, y: tip.y + VirtualMouseBar.pointerLift + size.height / 2)
        pan = CGSize(width: tip.x - projected.x, height: tip.y - projected.y)
    }
}

private struct PCMouseBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var p = Path()
        // Ergonomic PC mouse silhouette: slightly tapered top, smooth curved palm base
        p.move(to: CGPoint(x: w * 0.5, y: 0))
        p.addCurve(
            to: CGPoint(x: w * 0.96, y: h * 0.34),
            control1: CGPoint(x: w * 0.84, y: 0),
            control2: CGPoint(x: w * 0.96, y: h * 0.14)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.92, y: h * 0.78),
            control1: CGPoint(x: w * 0.97, y: h * 0.54),
            control2: CGPoint(x: w * 0.97, y: h * 0.68)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.5, y: h),
            control1: CGPoint(x: w * 0.86, y: h * 0.93),
            control2: CGPoint(x: w * 0.7, y: h)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.08, y: h * 0.78),
            control1: CGPoint(x: w * 0.3, y: h),
            control2: CGPoint(x: w * 0.14, y: h * 0.93)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.04, y: h * 0.34),
            control1: CGPoint(x: w * 0.03, y: h * 0.68),
            control2: CGPoint(x: w * 0.03, y: h * 0.54)
        )
        p.addCurve(
            to: CGPoint(x: w * 0.5, y: 0),
            control1: CGPoint(x: w * 0.04, y: h * 0.14),
            control2: CGPoint(x: w * 0.16, y: 0)
        )
        p.closeSubpath()
        return p
    }
}

struct VirtualMouseBar: View {
    static let size = CGSize(width: 96, height: 136)
    static let pointerLift: CGFloat = 22
    let input: RemoteMouseInput
    let center: CGPoint
    @GestureState private var lastTranslation = CGSize.zero
    @State private var isIdle = false
    @State private var idleWorkItem: DispatchWorkItem?

    private func wakeImmediate() {
        idleWorkItem?.cancel()
        idleWorkItem = nil
        if isIdle {
            withAnimation(.easeOut(duration: 0.15)) {
                isIdle = false
            }
        }
    }

    private func scheduleIdle() {
        idleWorkItem?.cancel()
        let item = DispatchWorkItem {
            withAnimation(.spring(response: 0.65, dampingFraction: 0.88)) {
                isIdle = true
            }
        }
        idleWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: item)
    }

    private func shrinkImmediate() {
        idleWorkItem?.cancel()
        idleWorkItem = nil
        if !isIdle {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                isIdle = true
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top half: Left button, Scroll wheel, Right button
            VirtualMouseKeys(
                input: input,
                onTouchDown: wakeImmediate,
                onTouchUp: scheduleIdle
            )
            .frame(width: Self.size.width, height: 64)

            // Divider seam like a real PC mouse
            Rectangle()
                .fill(Color.white.opacity(0.18))
                .frame(width: Self.size.width - 14, height: 1)

            // Bottom palm rest: large, instant-response drag surface
            VStack(spacing: 5) {
                Capsule()
                    .fill(Color.cyan.opacity(0.65))
                    .frame(width: 24, height: 3)
                Circle()
                    .fill(Color.cyan.opacity(0.28))
                    .frame(width: 8, height: 8)
            }
            .frame(width: Self.size.width, height: Self.size.height - 65)
            .contentShape(Rectangle())
            .accessibilityLabel(NSLocalizedString("拖动虚拟鼠标", comment: ""))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .updating($lastTranslation) { value, previous, _ in
                        let dx = value.translation.width - previous.width
                        let dy = value.translation.height - previous.height
                        if dx != 0 || dy != 0 {
                            input.moveVirtualPointer(by: CGSize(width: dx, height: dy))
                        }
                        previous = value.translation
                    }
                    .onChanged { _ in
                        if isIdle || idleWorkItem != nil { wakeImmediate() }
                    }
                    .onEnded { _ in
                        scheduleIdle()
                    }
            )
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            PCMouseBodyShape()
                .fill(.ultraThinMaterial)
                .overlay(
                    PCMouseBodyShape()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 28 / 255, green: 36 / 255, blue: 54 / 255).opacity(0.84),
                                    Color(red: 14 / 255, green: 19 / 255, blue: 30 / 255).opacity(0.9)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
        }
        .clipShape(PCMouseBodyShape())
        .overlay(
            PCMouseBodyShape()
                .stroke(
                    LinearGradient(
                        colors: [Color.cyan.opacity(0.75), Color.white.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.2
                )
                .allowsHitTesting(false)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 12, y: 5)
        .scaleEffect(isIdle ? 0.62 : 1.0, anchor: .topLeading)
        .opacity(isIdle ? 0.58 : 1.0)
        .overlay(alignment: .topLeading) {
            let arrow = RemoteCursorArrowShape()
            arrow.fill(.white)
                .overlay(arrow.stroke(Color(red: 14 / 255, green: 165 / 255, blue: 233 / 255), lineWidth: 1.4))
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .frame(width: 19, height: 21)
                .offset(x: -19 * 0.08, y: -Self.pointerLift - 21 * 0.04)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .position(center)
        .transaction { $0.animation = nil }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { scheduleIdle() }
        .onDisappear { idleWorkItem?.cancel() }
        .onReceive(input.screenDidTap) { shrinkImmediate() }
    }
}

private struct VirtualMouseKeys: UIViewRepresentable {
    let input: RemoteMouseInput
    let onTouchDown: () -> Void
    let onTouchUp: () -> Void

    func makeUIView(context: Context) -> VirtualMouseBarView {
        VirtualMouseBarView(input: input, onTouchDown: onTouchDown, onTouchUp: onTouchUp)
    }

    func updateUIView(_ view: VirtualMouseBarView, context: Context) {
        view.onTouchDown = onTouchDown
        view.onTouchUp = onTouchUp
    }

    static func dismantleUIView(_ view: VirtualMouseBarView, coordinator: ()) {
        view.input.releaseAll()
    }
}

final class VirtualMouseBarView: UIView {
    let input: RemoteMouseInput
    var onTouchDown: (() -> Void)?
    var onTouchUp: (() -> Void)?
    private let keys: [VirtualMouseKey]

    init(input: RemoteMouseInput,
         onTouchDown: (() -> Void)? = nil,
         onTouchUp: (() -> Void)? = nil) {
        self.input = input
        self.onTouchDown = onTouchDown
        self.onTouchUp = onTouchUp
        keys = [VirtualMouseKey(kind: .left, input: input),
                VirtualMouseKey(kind: .wheel, input: input),
                VirtualMouseKey(kind: .right, input: input)]
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        keys.forEach {
            $0.onTouchDown = { [weak self] in self?.onTouchDown?() }
            $0.onTouchUp = { [weak self] in self?.onTouchUp?() }
            addSubview($0)
        }
        input.didCancel = { [weak self] in self?.keys.forEach { $0.cancelTracking() } }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let wheelWidth: CGFloat = 22
        let sideWidth = max(0, (bounds.width - wheelWidth - 8) / 2)
        keys[0].frame = CGRect(x: 4, y: 6, width: sideWidth, height: max(0, bounds.height - 8))
        keys[1].frame = CGRect(x: 4 + sideWidth, y: 6, width: wheelWidth, height: max(0, bounds.height - 8))
        keys[2].frame = CGRect(x: 4 + sideWidth + wheelWidth, y: 6, width: sideWidth, height: max(0, bounds.height - 8))
    }
}

private final class VirtualMouseKey: UIView {
    enum Kind { case left, wheel, right }
    private let kind: Kind
    private let input: RemoteMouseInput
    var onTouchDown: (() -> Void)?
    var onTouchUp: (() -> Void)?
    private let face = UIView()
    private let faceMask = CAShapeLayer()
    private let wheelIcon = VirtualMouseWheelView()
    private var trackedTouch: UITouch?
    private var lastPoint = CGPoint.zero
    private var remainder: CGFloat = 0

    init(kind: Kind, input: RemoteMouseInput) {
        self.kind = kind
        self.input = input
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = kind == .wheel ? [.adjustable] : [.button]
        accessibilityLabel = kind == .left ? NSLocalizedString("鼠标左键", comment: "") : kind == .right ? NSLocalizedString("鼠标右键", comment: "") : NSLocalizedString("鼠标滚轮", comment: "")
        accessibilityHint = kind == .wheel ? NSLocalizedString("上下滑动，可滑出按键范围", comment: "") : NSLocalizedString("按住并拖动，可滑出按键范围，松开结束拖拽", comment: "")
        face.isUserInteractionEnabled = false
        face.layer.mask = faceMask
        addSubview(face)
        wheelIcon.isHidden = kind != .wheel
        wheelIcon.isUserInteractionEnabled = false
        addSubview(wheelIcon)
        highlight(false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        face.frame = kind == .wheel
            ? CGRect(x: (bounds.width - 14) / 2, y: (bounds.height - 34) / 2, width: 14, height: 34)
            : bounds.insetBy(dx: 1, dy: 2)
        let leftRadius: CGFloat = kind == .left ? 20 : 6
        let rightRadius: CGFloat = kind == .right ? 20 : 6
        faceMask.frame = face.bounds
        faceMask.path = facePath(in: face.bounds, leftRadius: leftRadius, rightRadius: rightRadius).cgPath
        wheelIcon.frame = face.frame.insetBy(dx: 2, dy: 4)
    }

    private func facePath(in rect: CGRect, leftRadius: CGFloat, rightRadius: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        let left = min(leftRadius, rect.height / 2, rect.width / 2)
        let right = min(rightRadius, rect.height / 2, rect.width / 2)
        path.move(to: CGPoint(x: rect.minX + left, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - right, y: rect.minY))
        path.addArc(withCenter: CGPoint(x: rect.maxX - right, y: rect.minY + right),
                    radius: right, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 6))
        path.addArc(withCenter: CGPoint(x: rect.maxX - 6, y: rect.maxY - 6),
                    radius: 6, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX + 6, y: rect.maxY))
        path.addArc(withCenter: CGPoint(x: rect.minX + 6, y: rect.maxY - 6),
                    radius: 6, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + left))
        path.addArc(withCenter: CGPoint(x: rect.minX + left, y: rect.minY + left),
                    radius: left, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        path.close()
        return path
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard trackedTouch == nil, let touch = touches.first else { return }
        onTouchDown?()
        trackedTouch = touch
        lastPoint = touch.location(in: window)
        remainder = 0
        highlight(true)
        if kind != .wheel { input.setVirtualButton(left: kind == .left, down: true) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        let point = touch.location(in: window)
        let delta = CGPoint(x: point.x - lastPoint.x, y: point.y - lastPoint.y)
        lastPoint = point
        if kind != .wheel {
            input.moveVirtualPointer(by: CGSize(width: delta.x, height: delta.y))
            return
        }
        wheelIcon.advance(by: delta.y)
        remainder += delta.y
        let ticks = Int(remainder / 10)
        if ticks != 0 {
            for _ in 0..<min(abs(ticks), 32) { input.scroll(ticks > 0 ? -1 : 1) }
            remainder -= CGFloat(ticks) * 10
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        cancelTracking()
        onTouchUp?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelTracking()
        onTouchUp?()
    }

    func cancelTracking() {
        if trackedTouch != nil, kind != .wheel {
            input.setVirtualButton(left: kind == .left, down: false)
        }
        trackedTouch = nil
        remainder = 0
        highlight(false)
    }

    override func accessibilityActivate() -> Bool {
        if kind == .wheel { accessibilityIncrement() }
        else {
            input.setVirtualButton(left: kind == .left, down: true)
            input.setVirtualButton(left: kind == .left, down: false)
        }
        return true
    }
    override func accessibilityIncrement() {
        if kind == .wheel { wheelIcon.advance(by: 10); input.scroll(-1) }
    }
    override func accessibilityDecrement() {
        if kind == .wheel { wheelIcon.advance(by: -10); input.scroll(1) }
    }

    private func highlight(_ pressed: Bool) {
        face.backgroundColor = pressed
            ? UIColor(red: 14 / 255, green: 165 / 255, blue: 233 / 255, alpha: 0.92)
            : UIColor(white: 1.0, alpha: 0.14)
        wheelIcon.strokeColor = pressed ? .white
            : UIColor(red: 125 / 255, green: 211 / 255, blue: 252 / 255, alpha: 0.95)
    }
}

/// A clipped conveyor of wheel treads: follows touch movement and stops on lift.
private final class VirtualMouseWheelView: UIView {
    var strokeColor = UIColor.black { didSet { setNeedsDisplay() } }
    private var phase: CGFloat = 2
    private let pitch: CGFloat = 5

    init() {
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func advance(by distance: CGFloat) {
        phase = (phase + distance * 0.65).truncatingRemainder(dividingBy: pitch)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        UIBezierPath(roundedRect: bounds, cornerRadius: 2).addClip()
        context.setFillColor(strokeColor.cgColor)
        for index in -1...6 {
            let y = CGFloat(index) * pitch + phase
            context.fill(CGRect(x: 0, y: y, width: bounds.width, height: 1.5))
        }
    }
}
