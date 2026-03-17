import SceneKit
import ARKit
import simd

class ParticleFieldRenderer {

    private weak var scene: SCNScene?
    private var fieldNodes: [SCNNode] = []
    private var lastRenderTime: TimeInterval = 0
    private let renderInterval: TimeInterval = 0.3

    init(scene: SCNScene) {
        self.scene = scene
    }

    func update(time: TimeInterval,
                scanner: MagneticFieldScanner,
                cameraPosition: SIMD3<Float>) {
        guard time - lastRenderTime > renderInterval else { return }
        lastRenderTime = time
        let voxels = scanner.getAllVoxels()
        guard !voxels.isEmpty else { return }
        rebuildNodes(voxels: voxels, maxMag: scanner.maxMagnitude)
    }

    private func rebuildNodes(
        voxels: [(position: SIMD3<Float>, field: SIMD3<Float>, magnitude: Float)],
        maxMag: Float
    ) {
        guard let scene = scene else { return }
        fieldNodes.forEach { $0.removeFromParentNode() }
        fieldNodes = []

        let max = Swift.max(maxMag, 10.0)

        for v in voxels {
            let norm = Swift.min(v.magnitude / max, 1.0)

            // 发光球
            let size = CGFloat(0.006 + norm * 0.014)
            let sphere = SCNSphere(radius: size)
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents  = UIColor.clear
            mat.emission.contents = colorFor(norm)
            mat.transparency      = CGFloat(0.4 + norm * 0.6)
            sphere.materials = [mat]

            let node = SCNNode(geometry: sphere)
            node.position = SCNVector3(v.position.x, v.position.y, v.position.z)
            scene.rootNode.addChildNode(node)
            fieldNodes.append(node)

            // 方向线
            if length(v.field) > 0 {
                let dir = normalize(v.field)
                let len = CGFloat(0.02 + norm * 0.03)
                let cyl = SCNCylinder(radius: 0.0008, height: len)
                let cmat = SCNMaterial()
                cmat.lightingModel = .constant
                cmat.emission.contents = colorFor(norm).withAlphaComponent(0.9)
                cmat.diffuse.contents  = UIColor.clear
                cyl.materials = [cmat]

                let cnode = SCNNode(geometry: cyl)
                cnode.position = SCNVector3(v.position.x, v.position.y, v.position.z)

                let up = SIMD3<Float>(0, 1, 0)
                let cross = simd_cross(up, dir)
                let dot = simd_dot(up, dir)
                let angle = acos(Swift.max(-1, Swift.min(1, dot)))
                if simd_length(cross) > 0.001 {
                    let axis = simd_normalize(cross)
                    cnode.rotation = SCNVector4(axis.x, axis.y, axis.z, angle)
                }
                scene.rootNode.addChildNode(cnode)
                fieldNodes.append(cnode)
            }
        }
    }

    private func colorFor(_ t: Float) -> UIColor {
        let t = Swift.max(0, Swift.min(1, t))
        if t < 0.25 {
            return UIColor(red: 0.1, green: 0.4, blue: 1.0, alpha: 1)
        } else if t < 0.5 {
            let f = CGFloat((t - 0.25) / 0.25)
            return UIColor(red: 0, green: 0.4 + f*0.6, blue: 1.0 - f*0.6, alpha: 1)
        } else if t < 0.75 {
            let f = CGFloat((t - 0.5) / 0.25)
            return UIColor(red: f, green: 1.0, blue: 0, alpha: 1)
        } else {
            let f = CGFloat((t - 0.75) / 0.25)
            return UIColor(red: 1.0, green: 1.0 - f*0.9, blue: 0, alpha: 1)
        }
    }

    func clear() {
        fieldNodes.forEach { $0.removeFromParentNode() }
        fieldNodes = []
    }
}
