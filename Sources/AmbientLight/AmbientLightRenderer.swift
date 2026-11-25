import AppKit
import Metal
import QuartzCore
import simd

private struct AmbientLightUniforms {
    var time: Float
    var breathPhase: Float
    var pulsePhase: Float
    var pulseStrength: Float
    var siliconOrder: Float
    var carbonFluidity: Float
    var tremor: Float
    var droop: Float
    var scale: Float
    var opacity: Float
    var isDark: Float
    var hoverLift: Float
    var mediaBarsMix: Float
    var creatureMix: Float
    var creatureDir: Float
    var hasCreatureTex: Float
    var dragVelocity: SIMD2<Float>
    var dodgeOffset: SIMD2<Float>
    var coreColor: SIMD4<Float>
    var carbonColor: SIMD4<Float>
    var siliconColor: SIMD4<Float>
}

@MainActor final class AmbientLightMetalView: NSView {
    static let canvasSize: CGFloat = 216
    private static let coreGrabRadius: CGFloat = 42
    private static let dodgeRadius: CGFloat = 136

    var onDragPositionChanged: ((NSPoint) -> Void)?
    var onDragFinished: ((NSPoint) -> Void)?
    var onHitTestActiveChanged: ((Bool) -> Void)?

    private let store: AmbientLightStore
    private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }
    private var device: MTLDevice?
    private var commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var particlePipelineState: MTLRenderPipelineState?
    private var creatureTexture: MTLTexture?
    private var creatureParticleBuffer: MTLBuffer?
    private var creatureParticleCount: Int = 0
    private var pipelineCompiled = false

    private var displayLinkObj: AnyObject?
    private var fallbackTimer: Timer?
    private var currentTargetFPS: Int = 30
    private var isRenderingActive = false

    // Simulation state
    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private var simTime: Double = 0
    private var breathPhase: Double = 0
    private var pulsePhase: Double = 0
    private var smoothDodgeOffset = SIMD2<Float>(0, 0)
    private var smoothDodgeFactor: Float = 0
    private var smoothHoverLift: Float = 0
    private var smoothMediaBarsMix: Float = 0
    private var smoothCreatureMix: Float = 0
    private var creatureDirection: Float = 1.0
    private var displayedCreature: AmbientLightCreature? = nil
    private var loadingCreature: AmbientLightCreature? = nil
    private var creatureLoadGeneration: Int = 0
    private var smoothDragVelocity = SIMD2<Float>(0, 0)

    // Drag & inertia state
    private(set) var isDragging = false
    private var dragGrabOffset = NSPoint.zero
    private var lastDragScreenPoint = NSPoint.zero
    private var lastDragTimestamp: CFTimeInterval = 0
    private var releaseVelocity = NSPoint.zero
    private var isGliding = false

    private var currentParams: AmbientLightVisualParams

    init(store: AmbientLightStore) {
        self.store = store
        self.currentParams = AmbientLightVisualParams.resolve(
            weights: store.effectiveWeights,
            profile: store.profile,
            presence: store.presence,
            isDarkAppearance: true,
            dodgeFactor: 0,
            isDragging: false,
            reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            isLowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled
        )
        super.init(frame: NSRect(x: 0, y: 0, width: Self.canvasSize, height: Self.canvasSize))
        wantsLayer = true
        setupMetal()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func makeBackingLayer() -> CALayer {
        let layer = CAMetalLayer()
        layer.isOpaque = false
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = true
        layer.presentsWithTransaction = false
        layer.backgroundColor = NSColor.clear.cgColor
        return layer
    }

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        updateDrawableSize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateDrawableSize()
    }

    private func updateDrawableSize() {
        guard let metalLayer else { return }
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        metalLayer.contentsScale = scale
        let width = max(1, Int(bounds.width * scale))
        let height = max(1, Int(bounds.height * scale))
        if Int(metalLayer.drawableSize.width) != width || Int(metalLayer.drawableSize.height) != height {
            metalLayer.drawableSize = CGSize(width: width, height: height)
        }
    }

    private func setupMetal() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let metalLayer else { return }
        self.device = device
        self.commandQueue = queue
        metalLayer.device = device
        updateDrawableSize()

        let source = Self.shaderSource
        device.makeLibrary(source: source, options: nil) { [weak self] library, error in
            guard let library, error == nil else { return }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "ambientLightVertex")
            descriptor.fragmentFunction = library.makeFunction(name: "ambientLightFragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.colorAttachments[0].isBlendingEnabled = false

            let pDesc = MTLRenderPipelineDescriptor()
            pDesc.vertexFunction = library.makeFunction(name: "ambientLightParticleVertex")
            pDesc.fragmentFunction = library.makeFunction(name: "ambientLightParticleFragment")
            pDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
            pDesc.colorAttachments[0].isBlendingEnabled = true
            pDesc.colorAttachments[0].rgbBlendOperation = .add
            pDesc.colorAttachments[0].alphaBlendOperation = .add
            pDesc.colorAttachments[0].sourceRGBBlendFactor = .one
            pDesc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            pDesc.colorAttachments[0].sourceAlphaBlendFactor = .one
            pDesc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

            guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor),
                  let particlePipeline = try? device.makeRenderPipelineState(descriptor: pDesc) else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pipelineState = pipeline
                self.particlePipelineState = particlePipeline
                self.pipelineCompiled = true
                if self.isRenderingActive {
                    self.renderCurrentFrame()
                }
            }
        }
    }

    private func requestCreatureGPUResources(_ creature: AmbientLightCreature) {
        guard let device else { return }
        if displayedCreature == creature && creatureTexture != nil { return }
        if loadingCreature == creature { return }
        loadingCreature = creature
        creatureLoadGeneration += 1
        let gen = creatureLoadGeneration
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let asset = creature.loadAsset(particleCount: AmbientLightCreature.particleCount)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.creatureLoadGeneration == gen else { return }
                self.loadingCreature = nil
                self.displayedCreature = creature
                guard let asset else {
                    self.creatureTexture = nil
                    self.creatureParticleBuffer = nil
                    self.creatureParticleCount = 0
                    return
                }
                let texDesc = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: .rg8Unorm,
                    width: asset.width,
                    height: asset.height,
                    mipmapped: false
                )
                texDesc.usage = [.shaderRead]
                if let tex = device.makeTexture(descriptor: texDesc) {
                    asset.rgPixels.withUnsafeBytes { raw in
                        if let base = raw.baseAddress {
                            tex.replace(
                                region: MTLRegionMake2D(0, 0, asset.width, asset.height),
                                mipmapLevel: 0,
                                withBytes: base,
                                bytesPerRow: asset.width * 2
                            )
                        }
                    }
                    self.creatureTexture = tex
                }
                let byteLen = asset.particles.count * MemoryLayout<AmbientLightCreatureParticle>.stride
                if byteLen > 0 {
                    self.creatureParticleBuffer = asset.particles.withUnsafeBytes { raw in
                        device.makeBuffer(bytes: raw.baseAddress!, length: byteLen, options: .storageModeShared)
                    }
                    self.creatureParticleCount = asset.particles.count
                }
            }
        }
    }

    // MARK: - Frame Loop Lifecycle

    func setRenderingActive(_ active: Bool) {
        if isRenderingActive == active { return }
        isRenderingActive = active
        if active {
            lastFrameTime = CACurrentMediaTime()
            startDisplayLink()
        } else {
            stopDisplayLink()
            isDragging = false
            isGliding = false
            onHitTestActiveChanged?(false)
            AmbientLightAudio.shared.pauseEngine()
        }
    }

    func screenDidChange() {
        updateDrawableSize()
        guard isRenderingActive else { return }
        stopDisplayLink()
        startDisplayLink()
    }

    private func startDisplayLink() {
        stopDisplayLink()
        if #available(macOS 14.0, *) {
            let link = self.displayLink(target: self, selector: #selector(handleDisplayLink))
            applyFrameRate(currentTargetFPS, to: link)
            link.add(to: .main, forMode: .common)
            displayLinkObj = link
        } else {
            scheduleFallbackTimer(fps: currentTargetFPS)
        }
    }

    private func stopDisplayLink() {
        if #available(macOS 14.0, *), let link = displayLinkObj as? CADisplayLink {
            link.invalidate()
        }
        displayLinkObj = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    @available(macOS 14.0, *)
    private func applyFrameRate(_ fps: Int, to link: CADisplayLink) {
        let clamped = Float(min(max(fps, 2), 120))
        let minFPS = Float(max(2, min(fps / 2, 30)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: minFPS, maximum: clamped, preferred: clamped)
    }

    private func scheduleFallbackTimer(fps: Int) {
        fallbackTimer?.invalidate()
        let interval = 1.0 / Double(min(max(fps, 2), 60))
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepAndRender() }
        }
        RunLoop.main.add(timer, forMode: .common)
        fallbackTimer = timer
    }

    private func updateTargetFPS(_ nextFPS: Int) {
        guard nextFPS != currentTargetFPS else { return }
        currentTargetFPS = nextFPS
        if #available(macOS 14.0, *), let link = displayLinkObj as? CADisplayLink {
            applyFrameRate(nextFPS, to: link)
        } else if fallbackTimer != nil {
            scheduleFallbackTimer(fps: nextFPS)
        }
    }

    @objc private func handleDisplayLink() {
        stepAndRender()
    }

    // MARK: - Mouse Dragging (Direct Core or Option-Drag)

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        isDragging = true
        isGliding = false
        releaseVelocity = .zero
        let mouseScreen = NSEvent.mouseLocation
        dragGrabOffset = NSPoint(x: mouseScreen.x - window.frame.midX, y: mouseScreen.y - window.frame.midY)
        lastDragScreenPoint = mouseScreen
        lastDragTimestamp = CACurrentMediaTime()
        onHitTestActiveChanged?(true)
        updateTargetFPS(ProcessInfo.processInfo.isLowPowerModeEnabled ? 60 : 120)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let now = CACurrentMediaTime()
        let mouseScreen = NSEvent.mouseLocation
        let dt = max(0.004, now - lastDragTimestamp)
        let vx = (mouseScreen.x - lastDragScreenPoint.x) / dt
        let vy = (mouseScreen.y - lastDragScreenPoint.y) / dt
        releaseVelocity = NSPoint(
            x: releaseVelocity.x * 0.45 + vx * 0.55,
            y: releaseVelocity.y * 0.45 + vy * 0.55
        )
        let normV = SIMD2<Float>(
            Float(min(max(vx / 1400.0, -1.0), 1.0)),
            Float(min(max(vy / 1400.0, -1.0), 1.0))
        )
        smoothDragVelocity = smoothDragVelocity * 0.6 + normV * 0.4
        lastDragScreenPoint = mouseScreen
        lastDragTimestamp = now

        let targetCenter = NSPoint(x: mouseScreen.x - dragGrabOffset.x, y: mouseScreen.y - dragGrabOffset.y)
        onDragPositionChanged?(targetCenter)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        let speed = hypot(releaseVelocity.x, releaseVelocity.y)
        if speed > 45 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let maxSpeed: CGFloat = 950
            if speed > maxSpeed {
                let scale = maxSpeed / speed
                releaseVelocity.x *= scale
                releaseVelocity.y *= scale
            }
            isGliding = true
        } else {
            releaseVelocity = .zero
            isGliding = false
            if let window {
                onDragFinished?(NSPoint(x: window.frame.midX, y: window.frame.midY))
            }
        }
    }

    // MARK: - Simulation & Render Step

    private func stepAndRender() {
        guard isRenderingActive, !store.isSuspended else { return }
        let now = CACurrentMediaTime()
        let dt = min(0.08, max(0.001, now - lastFrameTime))
        lastFrameTime = now

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let isDark = (NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)

        if isGliding, let window {
            let damping = exp(-7.5 * dt)
            releaseVelocity.x *= damping
            releaseVelocity.y *= damping
            let nextCenter = NSPoint(
                x: window.frame.midX + releaseVelocity.x * dt,
                y: window.frame.midY + releaseVelocity.y * dt
            )
            onDragPositionChanged?(nextCenter)

            let normV = SIMD2<Float>(
                Float(min(max(releaseVelocity.x / 1400.0, -1.0), 1.0)),
                Float(min(max(releaseVelocity.y / 1400.0, -1.0), 1.0))
            )
            smoothDragVelocity = smoothDragVelocity * 0.7 + normV * 0.3

            if hypot(releaseVelocity.x, releaseVelocity.y) < 12 {
                isGliding = false
                releaseVelocity = .zero
                onDragFinished?(NSPoint(x: window.frame.midX, y: window.frame.midY))
            }
        } else if !isDragging {
            smoothDragVelocity *= Float(exp(-9.0 * dt))
        }

        // Zero-permission cursor proximity & modifier check
        var targetDodgeFactor: Float = 0
        var targetDodgeOffset = SIMD2<Float>(0, 0)
        var targetHoverLift: Float = 0
        var shouldAcceptMouse = isDragging

        if let window {
            let mouse = NSEvent.mouseLocation
            let center = NSPoint(x: window.frame.midX, y: window.frame.midY)
            let dx = mouse.x - center.x
            let dy = mouse.y - center.y
            let dist = hypot(dx, dy)

            // Unified interaction: always gently sways away when cursor nears, while clicking the core always grabs & drags.
            if isDragging {
                shouldAcceptMouse = true
                targetHoverLift = 1.0
            } else if dist <= Self.coreGrabRadius {
                shouldAcceptMouse = true
                targetHoverLift = Float(max(0, 1.0 - dist / Self.coreGrabRadius)) * 0.72
                // Keep a whisper-gentle sway even while hovering so it feels alive, without dodging out from under your click.
                if dist > 4.0 {
                    let dir = SIMD2<Float>(Float(-dx / dist), Float(-dy / dist))
                    targetDodgeOffset = dir * 0.055
                }
            } else if dist < Self.dodgeRadius {
                let proximity = Float(1.0 - (dist - Self.coreGrabRadius) / (Self.dodgeRadius - Self.coreGrabRadius))
                let clamped = min(max(proximity, 0), 1)
                let poiseScale = Float(1.0 - store.profile.poiseGene * 0.22)
                let dir = dist > 0.1 ? SIMD2<Float>(Float(-dx / dist), Float(-dy / dist)) : SIMD2<Float>(0, 0)
                targetDodgeOffset = dir * (clamped * 0.20 * poiseScale)
                targetDodgeFactor = clamped * 0.32
            }
        }

        onHitTestActiveChanged?(shouldAcceptMouse)

        let smoothRate = Float(1.0 - exp(-10.0 * dt))
        smoothDodgeFactor += (targetDodgeFactor - smoothDodgeFactor) * smoothRate
        smoothDodgeOffset += (targetDodgeOffset - smoothDodgeOffset) * smoothRate
        smoothHoverLift += (targetHoverLift - smoothHoverLift) * smoothRate
        let targetMediaMix: Float = store.externalMediaPlaying ? 1.0 : 0.0
        smoothMediaBarsMix += (targetMediaMix - smoothMediaBarsMix) * Float(1.0 - exp(-2.6 * dt))

        let morphDuration: Float = reduceMotion ? 1.2 : 3.4
        let morphStep = Float(dt) / morphDuration
        if let nextCreature = store.activeCreature, !store.externalMediaPlaying {
            if nextCreature != displayedCreature {
                if smoothCreatureMix > 0.08 {
                    // Unravel current creature gracefully back into DNA particles before forming the new species.
                    creatureDirection = -1.0
                    smoothCreatureMix = max(0.0, smoothCreatureMix - morphStep * 1.45)
                } else {
                    requestCreatureGPUResources(nextCreature)
                }
            } else if creatureTexture != nil {
                creatureDirection = 1.0
                smoothCreatureMix = min(1.0, smoothCreatureMix + morphStep)
            }
        } else if smoothCreatureMix > 0.0 {
            creatureDirection = -1.0
            smoothCreatureMix = max(0.0, smoothCreatureMix - morphStep)
        }

        let resolved = AmbientLightVisualParams.resolve(
            weights: store.effectiveWeights,
            profile: store.profile,
            presence: store.presence,
            isDarkAppearance: isDark,
            dodgeFactor: smoothDodgeFactor,
            isDragging: isDragging || isGliding,
            reduceMotion: reduceMotion,
            isLowPowerMode: lowPower
        )

        let paramLerp = Float(1.0 - exp(-3.5 * dt))
        currentParams.coreColor += (resolved.coreColor - currentParams.coreColor) * paramLerp
        currentParams.carbonColor += (resolved.carbonColor - currentParams.carbonColor) * paramLerp
        currentParams.siliconColor += (resolved.siliconColor - currentParams.siliconColor) * paramLerp
        currentParams.breathPeriod += (resolved.breathPeriod - currentParams.breathPeriod) * paramLerp
        currentParams.pulseRateHz += (resolved.pulseRateHz - currentParams.pulseRateHz) * paramLerp
        currentParams.pulseStrength += (resolved.pulseStrength - currentParams.pulseStrength) * paramLerp
        currentParams.siliconOrder += (resolved.siliconOrder - currentParams.siliconOrder) * paramLerp
        currentParams.carbonFluidity += (resolved.carbonFluidity - currentParams.carbonFluidity) * paramLerp
        currentParams.tremor += (resolved.tremor - currentParams.tremor) * paramLerp
        currentParams.droop += (resolved.droop - currentParams.droop) * paramLerp
        currentParams.scale += (resolved.scale - currentParams.scale) * paramLerp
        currentParams.opacity += (resolved.opacity - currentParams.opacity) * paramLerp
        currentParams.targetFPS = resolved.targetFPS

        let activeInteractionFPS = (isDragging || isGliding || smoothHoverLift > 0.05)
            ? (lowPower ? 60 : 120)
            : ((smoothMediaBarsMix > 0.05 || smoothCreatureMix > 0.05) ? (lowPower ? 30 : 60) : resolved.targetFPS)
        updateTargetFPS(reduceMotion ? 4 : activeInteractionFPS)

        let speedScale = reduceMotion ? 0.18 : 1.0
        // Integrate angular velocity smoothly into simTime rather than multiplying `t * u.tremor` in the shader
        // (multiplying `t * tremor` causes catastrophic high-frequency spinning via `t * d(tremor)/dt` after minutes of uptime).
        let tremorSpeedBoost = 1.0 + Double(currentParams.tremor) * 0.45
        simTime += dt * speedScale * tremorSpeedBoost
        breathPhase += (dt * speedScale) * (2.0 * Double.pi / Double(max(1.2, currentParams.breathPeriod)))
        if breathPhase > 1000.0 * Double.pi { breathPhase.formTruncatingRemainder(dividingBy: 2.0 * Double.pi) }
        pulsePhase += (dt * speedScale) * Double(max(0.3, currentParams.pulseRateHz))
        if pulsePhase > 1000.0 { pulsePhase.formTruncatingRemainder(dividingBy: 1.0) }

        syncAudio()
        renderCurrentFrame()
    }

    private func syncAudio() {
        guard store.soundEnabled, !store.externalMediaPlaying, !store.isSuspended, isRenderingActive else {
            AmbientLightAudio.shared.pauseEngine()
            return
        }
        var panX: Float = 0
        if let window, let screen = window.screen ?? NSScreen.main, screen.visibleFrame.width > 1 {
            let norm = (window.frame.midX - screen.visibleFrame.minX) / screen.visibleFrame.width
            panX = Float(min(max(norm * 2.0 - 1.0, -1.0), 1.0))
        }
        let sleepDepth: Float
        if store.previewOverride == .drowsy {
            sleepDepth = 0.65
        } else {
            sleepDepth = Float(AmbientLightStateEngine.sleepDepth(at: Date(), bedtimeStartHour: store.bedtimeStartHour))
        }
        AmbientLightAudio.shared.update(AmbientLightAudioState(
            breathPhase: Float(breathPhase),
            pulsePhase: Float(pulsePhase),
            pulseStrength: currentParams.pulseStrength,
            siliconOrder: currentParams.siliconOrder,
            carbonFluidity: currentParams.carbonFluidity,
            tremor: currentParams.tremor,
            droop: currentParams.droop,
            sleepDepth: sleepDepth,
            flowWeight: Float(store.effectiveWeights.flow),
            idleWeight: Float(store.effectiveWeights.idle),
            dragSpeed: length(smoothDragVelocity),
            panX: panX,
            volume: Float(store.soundVolume),
            pianoEnabled: store.pianoEnabled,
            pianoRate: Float(store.pianoRate),
            organEnabled: store.organEnabled,
            organTone: Float(store.organTone),
            airEnabled: store.airEnabled,
            airBrightness: Float(store.airBrightness),
            warmthGene: Float(store.profile.warmthGene),
            cadenceGene: Float(store.profile.cadenceGene),
            poiseGene: Float(store.profile.poiseGene),
            enabled: true
        ))
    }

    private func renderCurrentFrame() {
        guard pipelineCompiled,
              let pipelineState,
              let commandQueue,
              let metalLayer,
              let drawable = metalLayer.nextDrawable() else { return }

        let isDark: Float = (NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua) ? 1.0 : 0.0

        var uniforms = AmbientLightUniforms(
            time: Float(simTime),
            breathPhase: Float(breathPhase),
            pulsePhase: Float(pulsePhase),
            pulseStrength: currentParams.pulseStrength,
            siliconOrder: currentParams.siliconOrder,
            carbonFluidity: currentParams.carbonFluidity,
            tremor: currentParams.tremor,
            droop: currentParams.droop,
            scale: currentParams.scale,
            opacity: currentParams.opacity,
            isDark: isDark,
            hoverLift: smoothHoverLift,
            mediaBarsMix: smoothMediaBarsMix,
            creatureMix: smoothCreatureMix,
            creatureDir: creatureDirection,
            hasCreatureTex: creatureTexture != nil ? 1.0 : 0.0,
            dragVelocity: smoothDragVelocity,
            dodgeOffset: smoothDodgeOffset,
            coreColor: SIMD4<Float>(currentParams.coreColor, 1),
            carbonColor: SIMD4<Float>(currentParams.carbonColor, 1),
            siliconColor: SIMD4<Float>(currentParams.siliconColor, 1)
        )

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let buffer = commandQueue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<AmbientLightUniforms>.stride, index: 0)
        if let creatureTexture {
            encoder.setFragmentTexture(creatureTexture, index: 0)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if smoothCreatureMix > 0.002,
           let particlePipelineState,
           let creatureParticleBuffer,
           creatureParticleCount > 0 {
            encoder.setRenderPipelineState(particlePipelineState)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<AmbientLightUniforms>.stride, index: 0)
            encoder.setVertexBuffer(creatureParticleBuffer, offset: 0, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<AmbientLightUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: creatureParticleCount)
        }

        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    // MARK: - Embedded Metal Shading Language (Borderless Carbon-Silicon Living Light Volume)

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float time;
        float breathPhase;
        float pulsePhase;
        float pulseStrength;
        float siliconOrder;
        float carbonFluidity;
        float tremor;
        float droop;
        float scale;
        float opacity;
        float isDark;
        float hoverLift;
        float mediaBarsMix;
        float creatureMix;
        float creatureDir;
        float hasCreatureTex;
        float2 dragVelocity;
        float2 dodgeOffset;
        float4 coreColor;
        float4 carbonColor;
        float4 siliconColor;
    };

    struct CreatureParticle {
        float4 target;  // (x, y, luma, rim)
        float4 origin;  // (orbAngle, orbRadius, orbZ, order)
        float4 style;   // (seed, sizeScale, edgeDrift, highlight)
    };

    static inline float2 swirlInterp(float2 orig, float2 dest, float e, float swirlSign, float swirlAmp) {
        float2 mid = (orig + dest) * 0.5;
        float2 delta = dest - orig;
        float2 perp = float2(-delta.y, delta.x);
        float2 radial = float2(-orig.y, orig.x);
        float2 ctrl = mid + (perp * 0.34 + radial * 0.28) * swirlSign * swirlAmp;
        float om = 1.0 - e;
        return om * om * orig + 2.0 * om * e * ctrl + e * e * dest;
    }

    // Unified Carbon-Silicon DNA palette: 100% derived from the live DNA double-helix's siliconColor, carbonColor, and coreColor
    // so the orb and every morphed creature share the exact same living light color family in all 5 states (dark & white desktops).
    static inline float3 creatureDotColor(float luma, float rim, float isDark, float3 siliconCol, float3 carbonCol, float3 coreCol) {
        float hi = clamp(pow(luma, 1.25) * 0.72 + rim * 0.58, 0.0, 1.0);
        if (isDark > 0.5) {
            // Dark desktop: deep emerald-silicon shadows -> warm champagne-amber carbon body -> radiant pearl-core highlights
            float3 shadowCol = mix(siliconCol * 0.68, carbonCol * 0.62, 0.32);
            float3 midCol = mix(siliconCol, carbonCol, smoothstep(0.18, 0.72, hi));
            float3 c = mix(shadowCol, midCol, smoothstep(0.06, 0.55, hi));
            return mix(c, coreCol, smoothstep(0.68, 1.0, hi) * 0.78);
        } else {
            // Light/white desktop: deepened jewel version of the EXACT same DNA emerald-silicon & warm amber-carbon family
            float3 deepJade = siliconCol * float3(0.46, 0.64, 0.56);
            float3 deepAmber = carbonCol * float3(0.76, 0.62, 0.44);
            float3 warmGold = mix(carbonCol, coreCol, 0.25) * float3(0.95, 0.82, 0.58);
            float3 c = mix(deepJade, deepAmber, smoothstep(0.24, 0.74, hi));
            return mix(c, warmGold, smoothstep(0.66, 1.0, hi) * 0.75);
        }
    }

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    vertex VertexOut ambientLightVertex(uint vid [[vertex_id]]) {
        float2 pos[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
        VertexOut out;
        out.position = float4(pos[vid], 0.0, 1.0);
        out.uv = pos[vid];
        return out;
    }

    static inline float hash21(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    static inline float3x3 rotY(float a) {
        float c = cos(a), s = sin(a);
        return float3x3(float3(c, 0.0, s), float3(0.0, 1.0, 0.0), float3(-s, 0.0, c));
    }

    static inline float3x3 rotX(float a) {
        float c = cos(a), s = sin(a);
        return float3x3(float3(1.0, 0.0, 0.0), float3(0.0, c, -s), float3(0.0, s, c));
    }

    static inline float3x3 rotZ(float a) {
        float c = cos(a), s = sin(a);
        return float3x3(float3(c, -s, 0.0), float3(s, c, 0.0), float3(0.0, 0.0, 1.0));
    }

    // Physiological double-peak heartbeat (lub-dub): sharp systolic beat + softer secondary beat + quiet rest.
    static inline float lubDub(float phase) {
        float p = fract(phase);
        float lub = exp(-pow((p - 0.14) / 0.052, 2.0));
        float dub = 0.56 * exp(-pow((p - 0.28) / 0.068, 2.0));
        return lub + dub;
    }

    // Carbon-based organic sensation: two braided luminous silk currents & delicate cross-bridges.
    static inline float2 carbonHelixField(float3 p, float t, float breath, float tremor) {
        float twist = 3.6 + 0.45 * sin(t * 0.35) + tremor * 0.45;
        float radius = (0.24 + 0.065 * breath) * exp(-p.y * p.y * 1.15);
        float phase = p.y * twist - t * 1.08;

        // Organic fluid warp so the strands feel alive and weightless, never mechanical.
        float3 warp = 0.055 * float3(
            sin(p.y * 4.2 + t * 0.85),
            cos(p.x * 3.8 - t * 0.65),
            sin(p.z * 3.9 + t * 0.78)
        );
        float3 q = p + warp;

        float2 h1 = float2(cos(phase), sin(phase)) * radius;
        float2 h2 = float2(cos(phase + 3.14159), sin(phase + 3.14159)) * radius;

        float d1 = length(q.xz - h1);
        float d2 = length(q.xz - h2);
        float axialFade = exp(-q.y * q.y * 1.95);

        // Two-tier ribbon: crisp luminous sheath + razor-clean incandescent spine (no wide muddy fog).
        float sheath = (exp(-d1 * 13.5) + exp(-d2 * 13.5)) * 0.45;
        float spine = (exp(-d1 * 28.0) + exp(-d2 * 28.0)) * 1.55;
        float strand = (sheath + spine) * axialFade;

        // Delicate luminous cross-filaments pulsing gently between the two currents.
        float2 seg = h2 - h1;
        float segLen2 = max(0.0001, dot(seg, seg));
        float proj = clamp(dot(q.xz - h1, seg) / segLen2, 0.0, 1.0);
        float dBridge = length(q.xz - (h1 + seg * proj));
        float rungWave = pow(0.5 + 0.5 * cos(q.y * 14.0 - t * 1.35), 4.0);
        float bridges = exp(-dBridge * 22.0) * rungWave * axialFade * 0.90;

        return float2(strand, bridges);
    }

    // Silicon-based precision sensation: delicate 6-fold hexagonal crystal lattice (inspired by Si (111) crystal plane), borderless & airy.
    static inline float2 siliconLatticeField(float3 p, float t, float tremor, float pulseWave) {
        // Project onto tilted local crystal plane with soft z-thickness so it floats like a weightless hologram.
        float zFade = exp(-p.z * p.z * 7.5);
        float2 q = p.xy;
        float r = length(q);
        float ang = atan2(q.y, q.x);

        // Soft 6-fold hexagonal crystal symmetry (nested micro-hexagons fading naturally outward, never a hard outer border).
        float hexR = r * cos(fmod(ang + 3.14159 + 0.523599, 1.047198) - 0.523599);
        float hexWave = abs(sin((hexR * 13.5 - t * 0.55)));
        float hexLines = exp(-hexWave * 16.0) * smoothstep(0.58, 0.14, r) * smoothstep(0.05, 0.18, r);

        // Six delicate radial crystal axes (spokes) broken organically by breathing phase.
        float spokeAng = abs(sin(ang * 3.0 + t * 0.28));
        float spokes = exp(-spokeAng * 22.0) * exp(-abs(r - 0.30) * 8.5) * 0.75;

        // 6-fold constructive crystalline nodes at hexagonal vertices.
        float vAng = abs(sin(ang * 3.0));
        float nodes = exp(-vAng * 18.0) * (exp(-abs(hexR - 0.22) * 28.0) + exp(-abs(hexR - 0.38) * 26.0) * 0.7)
                    * (1.8 + pulseWave * 2.4);

        return float2((hexLines * 0.95 + spokes) * zFade * (1.1 + pulseWave * 0.8), nodes * zFade);
    }

    fragment float4 ambientLightFragment(
        VertexOut in [[stage_in]],
        constant Uniforms &u [[buffer(0)]],
        texture2d<float> creatureTex [[texture(0)]]
    ) {
        float2 uv = in.uv;
        float t = u.time;

        // Physiological rhythms: organic lung breath + lub-dub heartbeat + expanding radial pulse wave.
        float breath = 0.5 + 0.5 * sin(u.breathPhase - 0.34 * sin(u.breathPhase));
        float beat = lubDub(u.pulsePhase) * u.pulseStrength;
        float waveRadius = fract(u.pulsePhase) * 0.88;

        // Smooth drowsy downward settle (no whole-body jitter/shake so the light never looks like it's glitching).
        float2 p2 = uv - u.dodgeOffset - float2(0.0, -0.055 * u.droop);

        // Fluid directional stretch when user drags back and forth.
        float dragMag = length(u.dragVelocity);
        if (dragMag > 0.002) {
            float2 dir = u.dragVelocity / dragMag;
            float2 perp = float2(-dir.y, dir.x);
            float stretch = 1.0 + min(0.24, dragMag * 0.19);
            float squash = 1.0 / sqrt(stretch);
            p2 = dir * (dot(p2, dir) / stretch) + perp * (dot(p2, perp) / squash);
        }

        // Dynamic breathing + heartbeat scale.
        float scaleFactor = clamp(u.scale, 0.55, 1.28)
                          * (1.0 + (breath - 0.5) * 0.13 + beat * 0.08 + u.hoverLift * 0.06);
        float2 q2 = p2 / (0.68 * scaleFactor);

        // Completely borderless radial fade into open air.
        float edgeVignette = smoothstep(0.98, 0.34, length(uv));
        float r2 = length(q2);

        float3x3 carbonRot = rotZ(0.36 + sin(t * 0.22) * 0.20 - u.dragVelocity.x * 0.38)
                           * rotY(t * 0.30)
                           * rotX(0.26 + u.dragVelocity.y * 0.38);
        float3x3 siliconRot = rotY(-t * 0.24)
                            * rotX(0.45 + cos(t * 0.19) * 0.25)
                            * rotZ(-0.28);
        // Smoothly fade the thin crystal plane when viewed edge-on to avoid bright diagonal slash flashes.
        float siliconFacing = smoothstep(0.14, 0.42, abs(siliconRot[2].z));

        float3 heartPos = float3(-u.dragVelocity.x * 0.22, -u.dragVelocity.y * 0.22 - u.droop * 0.10, 0.0);

        float3 radiance = float3(0.0);
        float opticalDensity = 0.0;
        float m = clamp(u.mediaBarsMix, 0.0, 1.0);
        float cm = clamp(u.creatureMix, 0.0, 1.0) * (1.0 - m);
        float cDir = (u.creatureDir >= 0.0) ? 1.0 : -1.0;

        // During creature morph, the living orb's double-helix physically uncoils & expands outward as its energy pours
        // into the creature's light-ribbons (and spirals back in reverse), instead of simply fading out.
        float orbMix = smoothstep(0.62, 0.04, max(m, cm));
        float uncoil = smoothstep(0.0, 0.55, cm);
        float3x3 orbCarbonRot = (uncoil > 0.001) ? (rotZ(uncoil * 1.45 * cDir) * carbonRot) : carbonRot;
        float3x3 orbSiliconRot = (uncoil > 0.001) ? (rotZ(-uncoil * 1.25 * cDir) * siliconRot) : siliconRot;

        if (orbMix > 0.005 && r2 < 1.38 && edgeVignette > 0.001) {
            // Uncoil slightly outward during creature morph, or elongate horizontally during music spectrum morph.
            float2 orbQ = float2(q2.x / (1.0 + m * 0.22 + uncoil * 0.28), q2.y * (1.0 + m * 0.38) / (1.0 + uncoil * 0.28));
            const int STEPS = 20;
            float zSpan = 1.40;
            float stepSize = zSpan / float(STEPS);

            for (int i = 0; i < STEPS; i++) {
                float z = -0.70 + (float(i) + 0.5) * stepSize;
                float3 pos = float3(orbQ, z);
                float dCenter = length(pos - heartPos);

                float volMask = exp(-dCenter * dCenter * 1.75);
                if (volMask < 0.006) continue;

                // Expanding heartbeat pulse ripple sweeping across carbon strands & silicon lattice.
                float pulseRing = exp(-pow((dCenter - waveRadius) / 0.095, 2.0)) * u.pulseStrength * smoothstep(0.90, 0.08, waveRadius);

                // 1. Living Heart Core (tight radiant pearl — no broad muddy beige fog!).
                float heartCore = exp(-dCenter * (6.8 - 0.8 * breath - 1.1 * beat));
                float heartAura = exp(-dCenter * 3.8) * (0.16 + 0.08 * breath + 0.14 * beat);

                // 2. Carbon-Based Braided Living Currents.
                float3 cPos = orbCarbonRot * (pos - heartPos * 0.42);
                float2 carbon = carbonHelixField(cPos, t + uncoil * 1.4 * cDir, breath, u.tremor + uncoil * 0.35) * u.carbonFluidity * volMask;

                // 3. Silicon-Based Photonic Lattice & Nodes.
                float3 sPos = orbSiliconRot * (pos - heartPos * 0.24);
                float2 silicon = siliconLatticeField(sPos, t + uncoil * 1.1 * cDir, u.tremor, pulseRing) * u.siliconOrder * siliconFacing * volMask;

                float3 siliconHue = mix(u.siliconColor.rgb, u.coreColor.rgb, clamp(0.14 + pulseRing * 0.35, 0.0, 0.65));
                float3 carbonHue = mix(u.carbonColor.rgb, u.coreColor.rgb, clamp(carbon.x * 0.22, 0.0, 0.55));

                float3 stepLight =
                    u.coreColor.rgb * (heartCore * (2.9 + beat * 1.4) + carbon.y * 1.8 + silicon.y * 3.0) +
                    carbonHue * (carbon.x * 3.2 + heartAura * 1.15) +
                    siliconHue * (silicon.x * 2.9 + pulseRing * 1.10 * volMask);

                float stepAlpha = (
                    heartCore * 0.55 +
                    heartAura * 0.09 +
                    carbon.x * 0.56 +
                    carbon.y * 0.30 +
                    silicon.x * 0.44 +
                    silicon.y * 0.44 +
                    pulseRing * 0.14 * volMask
                ) * stepSize * 1.60;

                // Front-to-back soft volumetric accumulation without washing out.
                radiance += stepLight * stepSize * (1.0 - opticalDensity * 0.28);
                opticalDensity = min(0.96, opticalDensity + stepAlpha * (1.0 - opticalDensity * 0.42));
            }
        }

        // Delicate free-floating silicon micro-nodes orbiting in 3D space (zero border ring).
        float nodeEnergy = 0.0;
        for (int n = 0; n < 5; n++) {
            float fn = float(n);
            float orbitA = t * (0.44 + fn * 0.09) + fn * 1.2566;
            float orbitR = (0.48 + 0.14 * sin(t * 0.5 + fn * 2.1)) * (0.86 + 0.14 * breath);
            float3 np = siliconRot * float3(cos(orbitA) * orbitR, sin(orbitA * 0.72 + fn) * 0.34, sin(orbitA) * orbitR);
            float depthFade = smoothstep(-0.7, 0.7, np.z) * 0.65 + 0.35;
            float nd = length(q2 - np.xy);
            float pulseFlash = 1.0 + exp(-pow((length(np) - waveRadius) / 0.13, 2.0)) * u.pulseStrength * 1.6;
            nodeEnergy += (exp(-nd * 32.0) * 1.55 + exp(-nd * 14.0) * 0.18) * depthFade * pulseFlash * (0.28 + 0.72 * u.siliconOrder);
        }
        radiance += mix(u.siliconColor.rgb, u.coreColor.rgb, 0.14) * nodeEnergy * 1.45;
        opticalDensity = min(0.96, opticalDensity + nodeEnergy * 0.52);
        radiance *= orbMix;
        opticalDensity *= orbMix;

        // Organic convergence transition (light points + gossamer misty filaments gathering into 9 compact ~68% spectrum bars, and unraveling back).
        if (m > 0.005 && edgeVignette > 0.001) {
            float3 barsRadiance = float3(0.0);
            float barsDensity = 0.0;
            const int BARS = 9;

            for (int b = 0; b < BARS; b++) {
                float fb = float(b) - 4.0; // -4 ... +4
                // Slight staggered arrival per pillar so outer & inner threads gather organically like fireflies.
                float stagger = abs(fb) * 0.045;
                float localM = clamp((m - stagger) / max(0.001, 1.0 - 0.18), 0.0, 1.0);
                float easeM = localM * localM * (3.0 - 2.0 * localM);
                float transitArc = sin(localM * 3.14159); // peaks mid-flight for gossamer threads & drifting motes

                // Compact ~68% scale vertical bar geometry
                float xTarget = fb * 0.112;
                float centerBias = exp(-fb * fb * 0.16);
                float f1 = 2.6 + abs(fb) * 0.72;
                float f2 = 4.3 + float(b) * 0.58;
                float f3 = 7.1 - abs(fb) * 0.45;
                float wave = 0.48
                           + 0.28 * sin(t * f1 + fb * 1.15)
                           + 0.16 * cos(t * f2 - fb * 0.85)
                           + 0.10 * sin(t * f3 + float(b) * 1.7);
                float fullHalfHeight = clamp((0.08 + 0.35 * wave) * (0.48 + 0.56 * centerBias), 0.06, 0.44);

                // Starting orbital position inside the living orb before gathering into this bar
                float orbAng = float(b) * 0.69813 + t * 0.48;
                float orbRad = 0.32 + 0.12 * sin(t * 0.6 + float(b) * 1.3);
                float2 originPt = float2(cos(orbAng) * orbRad, sin(orbAng) * orbRad * 0.78);
                float2 destPt = float2(xTarget, 0.0);

                // Curved swirling trajectory between living-orb origin and spectrum-bar column
                float2 midControl = (originPt + destPt) * 0.5 + float2(-originPt.y, originPt.x) * 0.34;
                float oneMinus = 1.0 - easeM;
                float2 motePos = oneMinus * oneMinus * originPt + 2.0 * oneMinus * easeM * midControl + easeM * easeM * destPt;

                // 1. Gossamer misty filament (氤氲细线) connecting origin -> current converging mote -> destination
                if (transitArc > 0.01) {
                    float2 segA = motePos - originPt;
                    float tA = clamp(dot(q2 - originPt, segA) / max(0.0001, dot(segA, segA)), 0.0, 1.0);
                    float dThreadA = length(q2 - (originPt + segA * tA));

                    float2 segB = destPt - motePos;
                    float tB = clamp(dot(q2 - motePos, segB) / max(0.0001, dot(segB, segB)), 0.0, 1.0);
                    float dThreadB = length(q2 - (motePos + segB * tB));

                    float mistThread = (exp(-dThreadA * 38.0) * 0.65 + exp(-dThreadB * 44.0) * 0.85
                                      + exp(-min(dThreadA, dThreadB) * 14.0) * 0.22) * transitArc;
                    float moteGlow = (exp(-length(q2 - motePos) * 34.0) * 1.75
                                    + exp(-length(q2 - motePos) * 14.0) * 0.32) * transitArc;

                    float3 threadCol = mix(u.carbonColor.rgb, u.siliconColor.rgb, 0.55);
                    barsRadiance += mix(threadCol, u.coreColor.rgb, 0.35) * (mistThread * 0.95 + moteGlow * 1.15);
                    barsDensity = min(0.96, barsDensity + (mistThread * 0.34 + moteGlow * 0.38));
                }

                // 2. Assembling luminous vertical bar (grows smoothly out of the converged light point)
                float barGrow = smoothstep(0.28, 1.0, easeM);
                if (barGrow > 0.005) {
                    float halfHeight = fullHalfHeight * barGrow;
                    float2 bp = float2(q2.x - motePos.x, q2.y - motePos.y * (1.0 - barGrow));
                    float dy = max(0.0, abs(bp.y) - halfHeight);
                    float dBar = length(float2(bp.x, dy));

                    float coreBar = exp(-dBar * 52.0) * 1.95 * barGrow;
                    float softGlow = exp(-dBar * 19.0) * 0.48 * barGrow;
                    float tipFactor = smoothstep(0.03, halfHeight + 0.03, abs(bp.y));

                    float3 barCol = mix(u.carbonColor.rgb, u.siliconColor.rgb, clamp(0.32 + tipFactor * 0.68, 0.0, 1.0));
                    barsRadiance += mix(barCol, u.coreColor.rgb, 0.40) * coreBar + barCol * softGlow;
                    barsDensity = min(0.96, barsDensity + (coreBar * 0.48 + softGlow * 0.22));
                }
            }
            radiance += barsRadiance;
            opticalDensity = min(0.96, opticalDensity + barsDensity);
        }

        // Pure chromaticity extraction for the living orb & music spectrum (zero grey fringe on pure white!).
        float peak = max(radiance.r, max(radiance.g, radiance.b));
        float3 pureHue = radiance / max(peak, 0.0001);
        float hotCore = smoothstep(1.35, 3.80, peak);
        float3 lightColor = mix(pureHue, mix(pureHue, float3(1.0, 0.99, 0.96), 0.72), hotCore);

        float luma = dot(lightColor, float3(0.299, 0.587, 0.114));
        float3 finalCol = clamp(mix(float3(luma), lightColor, mix(1.28, 1.06, u.isDark)), 0.0, 1.0);

        float energy = 1.0 - exp(-peak * 1.05);
        float finalAlpha = clamp(pow(energy, mix(1.18, 0.95, u.isDark)) * edgeVignette * u.opacity, 0.0, 0.96);

        // Photorealistic Dense Halftone + Stipple Light-Dot Matrix Creature Layer (sampled from 256x256 3D chiaroscuro map)
        if (cm > 0.16 && u.hasCreatureTex > 0.5 && edgeVignette > 0.001) {
            constexpr sampler cSamp(coord::normalized, address::clamp_to_zero, filter::linear);
            float breathScale = 1.0 + (breath - 0.5) * 0.025 + beat * 0.014;
            float2 cPos = (q2 - float2(sin(t * 0.9) * 0.008, (breath - 0.5) * 0.016)) / (0.86 * breathScale);
            float2 cUV = float2(cPos.x * 0.5 + 0.5, 0.5 - cPos.y * 0.5);

            if (cUV.x >= 0.0 && cUV.x <= 1.0 && cUV.y >= 0.0 && cUV.y <= 1.0) {
                float2 texSample = creatureTex.sample(cSamp, cUV).rg;
                float cLuma = texSample.r;
                float cRim = texSample.g;
                float radialOrder = clamp(length(cPos) * 0.85, 0.0, 1.0);

                // Crystallize from center outward during forward morph, dissolve from outer rim inward during reverse!
                float reveal = smoothstep(0.18 + radialOrder * 0.38, 0.58 + radialOrder * 0.38, cm);

                if (reveal > 0.005 && (cLuma > 0.025 || cRim > 0.05)) {
                    // 1. Dense Hexagonal Halftone Dot-Matrix Grid (~58 dots across the animal)
                    float gridFreq = 58.0;
                    float2 g = cUV * gridFreq;
                    float rowIdx = floor(g.y);
                    g.x += fmod(rowIdx, 2.0) * 0.5;
                    float2 cell = floor(g);
                    float2 cellLocal = fract(g) - 0.5;
                    float2 cellUV = (cell + 0.5 - float2(fmod(rowIdx, 2.0) * 0.5, 0.0)) / gridFreq;
                    float2 cellSample = creatureTex.sample(cSamp, clamp(cellUV, 0.0, 1.0)).rg;

                    float cellIntensity = clamp(cellSample.r * 0.92 + cellSample.g * 0.55, 0.0, 1.0);
                    float dotRadius = clamp(sqrt(cellIntensity) * 0.44, 0.0, 0.46);
                    float distCell = length(cellLocal);
                    float halftoneDot = smoothstep(dotRadius + 0.09, max(0.0, dotRadius - 0.07), distCell);

                    // 2. Fine Organic Stipple Micro-Grain Layer (matching high-res sand/stipple texture)
                    float2 stCell = floor(cUV * 136.0);
                    float stRand = hash21(stCell + 7.13);
                    float stippleMask = smoothstep(stRand - 0.14, stRand + 0.12, clamp(cLuma * 1.15 + cRim * 0.72, 0.0, 1.0));

                    // Heartbeat light-wave gently coursing through the 3D creature
                    float pulseWave = 1.0 + exp(-pow((length(cPos) - waveRadius * 1.05) / 0.14, 2.0)) * u.pulseStrength * 0.35;
                    float intensityFloor = mix(0.62, 0.38, u.isDark);
                    float dotDensity = clamp((halftoneDot * 0.78 + stippleMask * 0.46) * (intensityFloor + (1.0 - intensityFloor) * cellIntensity), 0.0, 1.0);
                    float cAlpha = clamp(dotDensity * reveal * smoothstep(0.02, 0.14, cLuma + cRim * 0.55) * edgeVignette * u.opacity * 0.96, 0.0, 0.96);

                    float3 cCol = creatureDotColor(cLuma, cRim, u.isDark, u.siliconColor.rgb, u.carbonColor.rgb, u.coreColor.rgb) * pulseWave;
                    cCol = clamp(cCol, 0.0, 1.0);

                    // Premultiplied compositing of halftone/stipple creature over uncoiling orb
                    float3 prevPremul = finalCol * finalAlpha;
                    float3 outPremul = cCol * cAlpha + prevPremul * (1.0 - cAlpha);
                    finalAlpha = clamp(cAlpha + finalAlpha * (1.0 - cAlpha), 0.0, 0.96);
                    finalCol = (finalAlpha > 0.0001) ? clamp(outPremul / finalAlpha, 0.0, 1.0) : float3(0.0);
                }
            }
        }

        // Triangular dithering for ultra-smooth borderless fade into desktop air.
        float dither = (hash21(in.position.xy + fract(t) * 19.0) + hash21(in.position.xy + 13.7) - 1.0) / 255.0;
        finalCol = clamp(finalCol + dither, 0.0, 1.0);
        finalAlpha = clamp(finalAlpha + dither * 0.5, 0.0, 1.0);

        return float4(finalCol * finalAlpha, finalAlpha);
    }

    // MARK: - Pipeline 2: 2,600 GPU-Instanced Bioluminescent Stipple & Morph Particles

    struct ParticleOut {
        float4 position [[position]];
        float2 localUV;
        float3 color;
        float alpha;
    };

    vertex ParticleOut ambientLightParticleVertex(
        uint vid [[vertex_id]],
        uint iid [[instance_id]],
        constant Uniforms &u [[buffer(0)]],
        constant CreatureParticle *particles [[buffer(1)]]
    ) {
        const float2 quad[6] = {
            float2(-1.0, -1.0), float2( 1.0, -1.0), float2(-1.0,  1.0),
            float2(-1.0,  1.0), float2( 1.0, -1.0), float2( 1.0,  1.0)
        };
        float2 corner = quad[vid];
        CreatureParticle pt = particles[iid];

        float t = u.time;
        float m = clamp(u.mediaBarsMix, 0.0, 1.0);
        float cm = clamp(u.creatureMix, 0.0, 1.0) * (1.0 - m);
        float cDir = (u.creatureDir >= 0.0) ? 1.0 : -1.0;

        float breath = 0.5 + 0.5 * sin(u.breathPhase - 0.34 * sin(u.breathPhase));
        float beat = lubDub(u.pulsePhase) * u.pulseStrength;
        float scaleFactor = clamp(u.scale, 0.55, 1.28)
                          * (1.0 + (breath - 0.5) * 0.13 + beat * 0.08 + u.hoverLift * 0.06);

        float order = pt.origin.w;
        float seed = pt.style.x;
        float sizeScale = pt.style.y;
        float edgeDrift = pt.style.z;

        // Bidirectional stagger:
        // Forward (cm 0->1): core particles (order 0) fly & lock first, outer rim/spray (order 1) arrive last.
        // Reverse (cm 1->0): outer rim/spray (order 1) detach & scatter FIRST into vortex, core returns last!
        float stagger = order * 0.36;
        float localC = clamp((cm - stagger) / 0.64, 0.0, 1.0);
        float e = localC * localC * (3.0 - 2.0 * localC);
        float transitArc = sin(localC * 3.14159);

        // 1. Origin on the 3D DNA double-helix shell
        float spinAng = pt.origin.x + t * 0.55 + (1.0 - e) * 2.2 * cDir;
        float rOrb = pt.origin.y * (1.0 + 0.25 * transitArc);
        float3 p3 = float3(cos(spinAng) * rOrb, pt.origin.z, sin(spinAng) * rOrb);
        float3x3 dnaRot = rotZ(0.36 + sin(t * 0.22) * 0.20) * rotY(t * 0.30) * rotX(0.26);
        float2 originQ = (dnaRot * p3).xy;

        // 2. Destination on the real 3D-lit creature + atmospheric outer edge stipple dispersion (like ref images 1 & 2)
        float breathScale = 1.0 + (breath - 0.5) * 0.025 + beat * 0.014;
        float2 baseDest = pt.target.xy * (1.10 * breathScale)
                        + float2(sin(t * 0.9) * 0.008, (breath - 0.5) * 0.016);

        // Delicate continuous outward stipple spray at the silhouette edge while settled
        float driftCycle = fract(t * (0.18 + seed * 0.14) + seed);
        float2 outDir = (length(pt.target.xy) > 0.01) ? normalize(pt.target.xy) : float2(cos(seed * 6.283), sin(seed * 6.283));
        float2 curlDir = float2(-outDir.y, outDir.x) * sin(t * 1.4 + seed * 12.0) * 0.35;
        float sprayAmp = edgeDrift * smoothstep(0.55, 1.0, e) * driftCycle * 0.22;
        float2 destQ = baseDest + (outDir + curlDir) * sprayAmp;

        // 3. Swirling helical trajectory + curl-noise flutter during transit
        float2 posQ = swirlInterp(originQ, destQ, e, cDir, 1.0 + seed * 0.45);
        posQ += float2(
            sin(t * 2.6 + seed * 19.0 + order * 6.0),
            cos(t * 2.3 + seed * 17.0 - order * 5.0)
        ) * (0.048 * transitArc);

        // Map q2 back into NDC [-1, 1] matching ambientLightFragment's coordinate space
        float2 uvCenter = posQ * (0.68 * scaleFactor) + u.dodgeOffset + float2(0.0, -0.055 * u.droop);

        // Particle radius in NDC: crisp tiny stipple dots when settled, slightly brighter/larger sparkling motes mid-flight
        float baseRadius = mix(0.0095, 0.0135, transitArc) * sizeScale * (0.68 * scaleFactor);
        // Subtle velocity stretch mid-flight
        float2 velDir = normalize(destQ - originQ + float2(0.0001, 0.0));
        float2 velPerp = float2(-velDir.y, velDir.x);
        float stretch = 1.0 + transitArc * 0.65;
        float2 offset = (velDir * corner.x * stretch + velPerp * corner.y) * baseRadius;

        float3 col = creatureDotColor(pt.target.z, pt.target.w, u.isDark, u.siliconColor.rgb, u.carbonColor.rgb, u.coreColor.rgb);
        // Mid-flight stardust shimmer
        float twinkle = 0.78 + 0.22 * sin(t * 3.4 + seed * 31.0);
        float sprayFade = (edgeDrift > 0.35) ? (1.0 - smoothstep(0.55, 1.0, driftCycle) * 0.85 * smoothstep(0.65, 1.0, e)) : 1.0;
        float presence = smoothstep(0.0, 0.12, localC) * smoothstep(0.0, 0.08, cm);
        float edgeVig = smoothstep(0.98, 0.34, length(uvCenter));
        float alpha = clamp(presence * (0.58 + 0.42 * transitArc) * twinkle * sprayFade * edgeVig * u.opacity, 0.0, 0.95);

        ParticleOut out;
        out.position = float4(uvCenter + offset, 0.0, 1.0);
        out.localUV = corner;
        out.color = col * (1.0 + transitArc * 0.35);
        out.alpha = alpha;
        return out;
    }

    fragment float4 ambientLightParticleFragment(ParticleOut in [[stage_in]]) {
        float d = length(in.localUV);
        if (d > 1.0) discard_fragment();
        float dotCore = exp(-d * d * 4.2);
        float a = clamp(dotCore * in.alpha, 0.0, 0.96);
        float3 c = clamp(in.color, 0.0, 1.0);
        return float4(c * a, a);
    }
    """
}
