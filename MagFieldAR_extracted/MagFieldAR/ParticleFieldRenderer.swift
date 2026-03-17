import SceneKit
import ARKit
import simd

// 单个粒子的状态
struct Particle {
    var position: SIMD3<Float>
    var velocity: SIMD3<Float>
    var life: Float          // 0~1，1=刚出生，0=消亡
    var maxLife: Float
    var color: SIMD4<Float>
}

class ParticleFieldRenderer {

    // MARK: - 配置
    var maxParticles = 3000
    var particleSpeed: Float = 0.08
    var particleLifespan: Float = 2.5    // 秒
    var spawnRate: Float = 40            // 每秒新增粒子数

    private var particles: [Particle] = []
    private var lastUpdateTime: TimeInterval = 0

    // SceneKit 粒子节点
    private var particleNodes: [SCNNode] = []
    private weak var scene: SCNScene?

    // 场强颜色映射（弱→强 = 蓝→青→绿→黄→橙→红）
    private let colorRamp: [SIMD4<Float>] = [
        SIMD4<Float>(0.1, 0.3, 1.0, 0.6),   // 蓝（弱）
        SIMD4<Float>(0.0, 0.8, 0.9, 0.7),   // 青
        SIMD4<Float>(0.0, 1.0, 0.4, 0.8),   // 绿
        SIMD4<Float>(1.0, 0.9, 0.0, 0.9),   // 黄
        SIMD4<Float>(1.0, 0.5, 0.0, 1.0),   // 橙
        SIMD4<Float>(1.0, 0.1, 0.0, 1.0),   // 红（强）
    ]

    init(scene: SCNScene) {
        self.scene = scene
    }

    // MARK: - 每帧更新
    func update(time: TimeInterval,
                scanner: MagneticFieldScanner,
                cameraPosition: SIMD3<Float>) {

        guard lastUpdateTime > 0 else {
            lastUpdateTime = time
            return
        }

        let dt = Float(time - lastUpdateTime)
        lastUpdateTime = time
        guard dt > 0 && dt < 0.1 else { return }

        let maxMag = max(scanner.maxMagnitude, 10.0)

        // 1. 移动现有粒子
        var aliveParticles: [Particle] = []
        for var p in particles {
            p.life -= dt / p.maxLife

            // 在当前位置查询磁场方向
            if let field = scanner.getInterpolatedField(at: p.position) {
                let fieldNorm = length(field) > 0 ? normalize(field) : SIMD3<Float>(0,1,0)
                // 粒子沿磁力线方向流动 + 轻微随机扰动
                let jitter = SIMD3<Float>(Float.random(in: -0.02...0.02),
                                          Float.random(in: -0.02...0.02),
                                          Float.random(in: -0.02...0.02))
                p.velocity = fieldNorm * particleSpeed + jitter
            }

            p.position += p.velocity * dt

            if p.life > 0 {
                aliveParticles.append(p)
            }
        }
        particles = aliveParticles

        // 2. 生成新粒子
        let newCount = Int(spawnRate * dt)
        let voxels = scanner.getAllVoxels()
        guard !voxels.isEmpty else { return }

        for _ in 0..<newCount {
            guard particles.count < maxParticles else { break }
            // 从已扫描的体素中随机选一个生成粒子
            let v = voxels[Int.random(in: 0..<voxels.count)]
            let jitter = SIMD3<Float>(Float.random(in: -0.015...0.015),
                                      Float.random(in: -0.015...0.015),
                                      Float.random(in: -0.015...0.015))
            let normalizedMag = min(v.magnitude / maxMag, 1.0)
            let color = sampleColorRamp(normalizedMag)

            let p = Particle(
                position: v.position + jitter,
                velocity: .zero,
                life: 1.0,
                maxLife: particleLifespan * Float.random(in: 0.5...1.5),
                color: color
            )
            particles.append(p)
        }

        // 3. 更新 SceneKit 节点
        updateSceneNodes()
    }

    // MARK: - 渲染到 SceneKit
    private func updateSceneNodes() {
        guard let scene = scene else { return }

        // 移除旧节点（简单实现；生产版应该用节点池）
        particleNodes.forEach { $0.removeFromParentNode() }
        particleNodes = []

        // 每个粒子一个发光小球
        for p in particles {
            let alpha = p.life * p.life   // 渐出
            guard alpha > 0.05 else { continue }

            // 根据场强决定粒子大小
            let size: CGFloat = CGFloat(p.life * 0.008 + 0.003)
            let sphere = SCNSphere(radius: size)

            let mat = SCNMaterial()
            mat.emission.contents = UIColor(
                red:   CGFloat(p.color.x),
                green: CGFloat(p.color.y),
                blue:  CGFloat(p.color.z),
                alpha: CGFloat(p.color.w * alpha)
            )
            mat.diffuse.contents = UIColor.black
            mat.lightingModel = .constant    // 不受场景光照影响，自发光
            sphere.materials = [mat]

            let node = SCNNode(geometry: sphere)
            node.position = SCNVector3(p.position.x, p.position.y, p.position.z)
            scene.rootNode.addChildNode(node)
            particleNodes.append(node)
        }
    }

    // MARK: - 磁场强度 → 颜色
    private func sampleColorRamp(_ t: Float) -> SIMD4<Float> {
        let t = max(0, min(1, t))
        let n = Float(colorRamp.count - 1)
        let idx = t * n
        let lo = Int(idx)
        let hi = min(lo + 1, colorRamp.count - 1)
        let frac = idx - Float(lo)
        return mix(colorRamp[lo], colorRamp[hi], t: SIMD4<Float>(repeating: frac))
    }

    func clear() {
        particles = []
        particleNodes.forEach { $0.removeFromParentNode() }
        particleNodes = []
    }
}
