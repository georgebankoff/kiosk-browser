import AppKit
import KioskCore

@MainActor
final class ConfettiController: NSObject {
    private var windows: [NSWindow] = []
    private var animationTimer: Timer?
    private var endTime: TimeInterval = 0

    func celebrate() {
        stop()
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduceMotion else { return }
        let startTime = ProcessInfo.processInfo.systemUptime
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            window.contentView = ConfettiView(size: screen.frame.size, startTime: startTime, reduceMotion: reduceMotion)
            windows.append(window)
            window.orderFrontRegardless()
        }
        endTime = startTime + (reduceMotion ? 5 : 7.3)
        let timer = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        animationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func tick() {
        guard ProcessInfo.processInfo.systemUptime < endTime else { stop(); return }
        windows.forEach { $0.contentView?.needsDisplay = true }
    }

    func stop() {
        animationTimer?.invalidate()
        animationTimer = nil
        windows.forEach { $0.close() }
        windows.removeAll()
    }
}

@MainActor
private final class ConfettiView: NSView {
    private struct Particle {
        let trajectory: ConfettiTrajectory
        let birth: TimeInterval
        let lifetime: TimeInterval
        let size: CGSize
        let rotation: CGFloat
        let spin: CGFloat
        let pitch: CGFloat
        let yaw: CGFloat
        let pitchSpeed: CGFloat
        let yawSpeed: CGFloat
        let flutterRate: CGFloat
        let sway: CGFloat
        let isRound: Bool
        let color: Int
    }

    private let startTime: TimeInterval
    private var particles: [Particle] = []
    private let colors: [[CGColor]]

    override var isOpaque: Bool { false }

    init(size: CGSize, startTime: TimeInterval, reduceMotion: Bool) {
        self.startTime = startTime
        let colors: [NSColor] = [AppTheme.pinkAccent, AppTheme.lightPink,
                                AppTheme.pinkAccent.blended(withFraction: 0.3, of: .white) ?? AppTheme.lightPink, .white]
        self.colors = colors.map { color in
            (0..<16).map { shade in
                (color.blended(withFraction: CGFloat(shade) / 15 * 0.32, of: .black) ?? color).cgColor
            }
        }
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        let width = size.width
        let height = size.height
        let burstDuration = reduceMotion ? 0.8 : 1.6
        let gravity = height * 1.15
        let drag: CGFloat = 2.8

        if !reduceMotion {
            // Small nozzles along the bottom and side edges. A range of launch
            // velocities makes each stream fan out naturally as it travels.
            let cannons: [(CGPoint, CGFloat, ClosedRange<CGFloat>)] = [
                (CGPoint(x: 16, y: -8), 0.40, 1.15...1.45),
                (CGPoint(x: width * .random(in: 0.28...0.38), y: -8), 0.22, 1.15...1.45),
                (CGPoint(x: width * .random(in: 0.62...0.72), y: -8), 0.78, 1.15...1.45),
                (CGPoint(x: width - 16, y: -8), 0.60, 1.15...1.45),
                (CGPoint(x: -8, y: height * .random(in: 0.25...0.39)), 0.36, 0.85...1.15),
                (CGPoint(x: width + 8, y: height * .random(in: 0.25...0.39)), 0.64, 0.85...1.15)
            ]
            for (nozzle, aim, upwardRange) in cannons {
                let fromSideEdge = nozzle.x < 0 || nozzle.x > width
                let cannonDrag = fromSideEdge ? ConfettiTrajectory.sideCannonHorizontalDrag : drag
                let delay = Double.random(in: 0...0.18)
                let phase = CGFloat.random(in: 0...(.pi * 2))
                let aimOffset = Self.bellSample() * 0.025
                for _ in 0..<Int.random(in: 370...460) {
                    // A strong initial pulse trails off, and each nozzle wavers a
                    // little. Bell-shaped velocity spread avoids a rectangular edge.
                    let birth = delay + burstDuration * pow(Double.random(in: 0...1), 1.7)
                    let origin = CGPoint(x: nozzle.x + .random(in: -8...8), y: nozzle.y + .random(in: -5...5))
                    let lift = (upwardRange.lowerBound + upwardRange.upperBound) / 2
                    let verticalSpeed = height * lift * exp(Self.bellSample() * 0.18)
                    let particleGravity = gravity * .random(in: 0.84...1.16)
                    let particleDrag = cannonDrag * .random(in: 0.8...1.2)
                    let peakTime = verticalSpeed / particleGravity
                    let waveringAim = sin(CGFloat(birth) * 5 + phase) * 0.035
                    let spreadAim = aim + aimOffset + waveringAim + Self.bellSample() * 0.20
                    // Fan across the display; soft bounds avoid wasting particles
                    // offscreen or collecting them against a hard rectangular edge.
                    let targetX = width * (0.5 + 0.49 * tanh((spreadAim - 0.5) / 0.49))
                    let horizontalSpeed = (targetX - origin.x) * particleDrag / -expm1(-particleDrag * peakTime)
                    addParticle(origin: origin, velocity: CGVector(dx: horizontalSpeed, dy: verticalSpeed),
                                gravity: particleGravity, drag: particleDrag, birth: birth, reduceMotion: false)
                }
            }
        }
    }

    required init?(coder: NSCoder) { nil }

    private func addParticle(origin: CGPoint, velocity: CGVector, gravity: CGFloat, drag: CGFloat,
                             birth: TimeInterval, reduceMotion: Bool) {
        guard !colors.isEmpty else { return }
        let scale: CGFloat = reduceMotion ? 0.8 : .random(in: 1.1...1.8)
        let isRound = Int.random(in: 0..<5) == 0
        let diameter = CGFloat.random(in: 5...10) * scale
        let size = isRound ? CGSize(width: diameter, height: diameter)
            : CGSize(width: .random(in: 6...13) * scale, height: .random(in: 3...7) * scale)
        particles.append(Particle(
            trajectory: ConfettiTrajectory(origin: origin, velocity: velocity, gravity: gravity, horizontalDrag: drag),
            birth: birth, lifetime: reduceMotion ? 4 : .random(in: 4.6...5.4),
            size: size,
            rotation: .random(in: 0...(.pi * 2)), spin: reduceMotion ? 0 : .random(in: -2.8...2.8),
            pitch: .random(in: 0...(.pi * 2)), yaw: .random(in: 0...(.pi * 2)),
            pitchSpeed: reduceMotion ? 0 : .random(in: 1.4...3.8) * (Bool.random() ? 1 : -1),
            yawSpeed: reduceMotion ? 0 : .random(in: 0.7...2.2) * (Bool.random() ? 1 : -1),
            flutterRate: reduceMotion ? 0 : .random(in: 2...7), sway: reduceMotion ? 0 : .random(in: 3...15),
            isRound: isRound, color: .random(in: colors.indices)))
    }

    private static func bellSample() -> CGFloat {
        sqrt(-2 * log(CGFloat.random(in: 0.000001...1))) * cos(CGFloat.random(in: 0...(.pi * 2)))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        let elapsed = ProcessInfo.processInfo.systemUptime - startTime
        for particle in particles {
            let age = elapsed - particle.birth
            guard age >= 0, age < particle.lifetime else { continue }
            var position = particle.trajectory.position(at: age)
            let flutterPhase = particle.rotation + particle.flutterRate * age
            // Small, independent eddies emerge away from the nozzle, without
            // introducing a shared wind that carries the whole shower sideways.
            position.x += particle.sway * sin(flutterPhase) * -expm1(-age * 2)
            position.y += particle.sway * 0.3 * sin(flutterPhase * 0.7) * -expm1(-age * 2)
            guard bounds.insetBy(dx: -24, dy: -24).contains(position) else { continue }
            context.saveGState()
            context.setAlpha(particle.trajectory.fallingOpacity(at: age))
            context.translateBy(x: position.x, y: position.y)
            let projection = ConfettiTumble.projection(
                pitch: particle.pitch + particle.pitchSpeed * age + sin(flutterPhase) * 0.22,
                yaw: particle.yaw + particle.yawSpeed * age + cos(flutterPhase * 0.8) * 0.17,
                roll: particle.rotation + particle.spin * age + sin(flutterPhase * 0.6) * 0.2)
            context.concatenate(projection.transform)
            let shade = Int((1 - min(1, abs(projection.facing))) * 15)
            context.setFillColor(colors[particle.color][shade])
            let paper = CGRect(x: -particle.size.width / 2, y: -particle.size.height / 2,
                               width: particle.size.width, height: particle.size.height)
            if particle.isRound { context.fillEllipse(in: paper) } else { context.fill(paper) }
            context.restoreGState()
        }
    }
}
