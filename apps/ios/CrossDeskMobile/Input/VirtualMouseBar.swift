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

struct VirtualMouseBar: View {
    static let size = CGSize(width: 152, height: 74)
    static let pointerLift: CGFloat = 24
    let input: RemoteMouseInput
    let center: CGPoint
    @GestureState private var lastTranslation = CGSize.zero
    @State private var isIdle = false
    @State private var idleTask: Task<Void, Never>?

    private func bumpActivity() {
        if isIdle {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                isIdle = false
            }
        }
        idleTask?.cancel()
        idleTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                isIdle = true
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.48))
                .frame(width: 34, height: 4)
                .frame(width: Self.size.width, height: 20)
                .contentShape(Rectangle())
                .accessibilityLabel(NSLocalizedString("拖动虚拟鼠标", comment: ""))
                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .updating($lastTranslation) { value, previous, _ in
                        input.moveVirtualPointer(by: CGSize(width: value.translation.width - previous.width,
                                                            height: value.translation.height - previous.height))
                        previous = value.translation
                    }
                    .onChanged { _ in bumpActivity() })
            VirtualMouseKeys(input: input, onInteract: bumpActivity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .reportPrivacyControlFrame()
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(red: 18 / 255, green: 24 / 255, blue: 38 / 255).opacity(0.72))
                )
        }
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.cyan.opacity(0.65), Color.white.opacity(0.2)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        )
        .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
        .scaleEffect(isIdle ? 0.65 : 1.0, anchor: .topLeading)
        .opacity(isIdle ? 0.6 : 1.0)
        .overlay(alignment: .topLeading) {
            let arrow = RemoteCursorArrowShape()
            arrow.fill(.white)
                .overlay(arrow.stroke(Color(red: 14 / 255, green: 165 / 255, blue: 233 / 255), lineWidth: 1.4))
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                .frame(width: 19, height: 21)
                .offset(x: -19 * 0.08, y: -Self.pointerLift - 21 * 0.04)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .position(center)
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { bumpActivity() }
        .onDisappear { idleTask?.cancel() }
    }
}

private struct VirtualMouseKeys: UIViewRepresentable {
    let input: RemoteMouseInput
    let onInteract: () -> Void

    func makeUIView(context: Context) -> VirtualMouseBarView {
        VirtualMouseBarView(input: input, onInteract: onInteract)
    }

    func updateUIView(_ view: VirtualMouseBarView, context: Context) {
        view.onInteract = onInteract
    }

    static func dismantleUIView(_ view: VirtualMouseBarView, coordinator: ()) {
        view.input.releaseAll()
    }
}

final class VirtualMouseBarView: UIView {
    let input: RemoteMouseInput
    var onInteract: (() -> Void)?
    private let keys: [VirtualMouseKey]

    init(input: RemoteMouseInput, onInteract: (() -> Void)? = nil) {
        self.input = input
        self.onInteract = onInteract
        keys = [VirtualMouseKey(kind: .left, input: input),
                VirtualMouseKey(kind: .wheel, input: input),
                VirtualMouseKey(kind: .right, input: input)]
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        keys.forEach {
            $0.onInteract = { [weak self] in self?.onInteract?() }
            addSubview($0)
        }
        input.didCancel = { [weak self] in self?.keys.forEach { $0.cancelTracking() } }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = max(0, bounds.width - 8) / 3
        for (index, key) in keys.enumerated() {
            key.frame = CGRect(x: 4 + CGFloat(index) * width, y: 2,
                               width: width, height: max(0, bounds.height - 4))
        }
    }
}

private final class VirtualMouseKey: UIView {
    enum Kind { case left, wheel, right }
    private let kind: Kind
    private let input: RemoteMouseInput
    var onInteract: (() -> Void)?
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
        // All three controls keep a 44 × 44 pt hit area; only the wheel's face
        // narrows to 18 pt. Empty gutters separate it from the two paddles.
        face.frame = kind == .wheel
            ? CGRect(x: (bounds.width - 18) / 2, y: (bounds.height - 30) / 2, width: 18, height: 30)
            : bounds.insetBy(dx: 1, dy: 2)
        let leftRadius: CGFloat = kind == .left ? 14 : 6
        let rightRadius: CGFloat = kind == .right ? 14 : 6
        faceMask.frame = face.bounds
        faceMask.path = facePath(in: face.bounds, leftRadius: leftRadius, rightRadius: rightRadius).cgPath
        wheelIcon.frame = face.frame.insetBy(dx: 3, dy: 3)
    }

    private func facePath(in rect: CGRect, leftRadius: CGFloat, rightRadius: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        let left = min(leftRadius, rect.height / 2, rect.width / 2)
        let right = min(rightRadius, rect.height / 2, rect.width / 2)
        path.move(to: CGPoint(x: rect.minX + left, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - right, y: rect.minY))
        path.addArc(withCenter: CGPoint(x: rect.maxX - right, y: rect.minY + right),
                    radius: right, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - right))
        path.addArc(withCenter: CGPoint(x: rect.maxX - right, y: rect.maxY - right),
                    radius: right, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX + left, y: rect.maxY))
        path.addArc(withCenter: CGPoint(x: rect.minX + left, y: rect.maxY - left),
                    radius: left, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + left))
        path.addArc(withCenter: CGPoint(x: rect.minX + left, y: rect.minY + left),
                    radius: left, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        path.close()
        return path
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard trackedTouch == nil, let touch = touches.first else { return }
        onInteract?()
        trackedTouch = touch
        lastPoint = touch.location(in: window)
        remainder = 0
        highlight(true)
        if kind != .wheel { input.setVirtualButton(left: kind == .left, down: true) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        onInteract?()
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
            // UIKit keeps delivering this touch outside the 44 pt key. Finger
            // down maps to negative wheel units (scroll down) on the desktop.
            for _ in 0..<min(abs(ticks), 32) { input.scroll(ticks > 0 ? -1 : 1) }
            remainder -= CGFloat(ticks) * 10
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = trackedTouch, touches.contains(touch) else { return }
        cancelTracking()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancelTracking() }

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
            : UIColor(red: 125 / 255, green: 211 / 255, blue: 252 / 255, alpha: 0.9)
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
