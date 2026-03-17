import Foundation
import CoreMotion
import ARKit
import simd

// 单个磁场采样点
struct MagSample {
    let position: SIMD3<Float>      // AR世界坐标（米）
    let field: SIMD3<Float>         // 磁场向量（微特斯拉）
    let magnitude: Float            // 磁场强度
    let timestamp: TimeInterval
}

// 体素格子，用于插值
struct Voxel {
    var totalField: SIMD3<Float> = .zero
    var totalWeight: Float = 0
    var sampleCount: Int = 0

    var averageField: SIMD3<Float> {
        guard totalWeight > 0 else { return .zero }
        return totalField / totalWeight
    }
}

class MagneticFieldScanner: NSObject {

    // MARK: - 公开属性
    var onNewSample: ((MagSample) -> Void)?
    var isScanning: Bool { return motionManager.isMagnetometerActive }

    // 所有采集到的样本
    private(set) var samples: [MagSample] = []

    // 体素网格参数
    let voxelSize: Float = 0.03          // 3cm 一格
    let gridRadius: Float = 0.5          // 扫描半径50cm
    private var voxels: [SIMD3<Int>: Voxel] = [:]

    // 地磁背景（扫描开始前记录，之后减去）
    private var earthField: SIMD3<Float>? = nil
    private var calibrationSamples: [SIMD3<Float>] = []

    private let motionManager = CMMotionManager()
    private var currentTransform: simd_float4x4 = matrix_identity_float4x4
    private let queue = DispatchQueue(label: "mag.scanner", qos: .userInteractive)

    // MARK: - 校准（先扫描地磁背景）
    func calibrate(completion: @escaping (Bool) -> Void) {
        calibrationSamples = []
        guard motionManager.isMagnetometerAvailable else {
            completion(false)
            return
        }

        motionManager.magnetometerUpdateInterval = 0.02  // 50Hz
        motionManager.startMagnetometerUpdates(to: .main) { [weak self] data, error in
            guard let self = self, let data = data else { return }
            let v = SIMD3<Float>(Float(data.magneticField.x),
                                 Float(data.magneticField.y),
                                 Float(data.magneticField.z))
            self.calibrationSamples.append(v)

            if self.calibrationSamples.count >= 50 {   // 采1秒
                self.motionManager.stopMagnetometerUpdates()
                // 取平均作为地磁基准
                let sum = self.calibrationSamples.reduce(SIMD3<Float>.zero, +)
                self.earthField = sum / Float(self.calibrationSamples.count)
                completion(true)
            }
        }
    }

    // MARK: - 开始扫描
    func startScanning() {
        guard motionManager.isMagnetometerAvailable else { return }

        motionManager.magnetometerUpdateInterval = 0.033  // 30Hz
        motionManager.startMagnetometerUpdates(to: .main) { [weak self] data, error in
            guard let self = self, let data = data else { return }
            self.processMagData(data)
        }
    }

    func stopScanning() {
        motionManager.stopMagnetometerUpdates()
    }

    // MARK: - 更新 AR 位置（由 ViewController 每帧调用）
    func updateTransform(_ transform: simd_float4x4) {
        currentTransform = transform
    }

    // MARK: - 处理单个磁力计数据
    private func processMagData(_ data: CMMagnetometerData) {
        var raw = SIMD3<Float>(Float(data.magneticField.x),
                               Float(data.magneticField.y),
                               Float(data.magneticField.z))

        // 减去地磁背景
        if let earth = earthField {
            raw -= earth
        }

        // 过滤掉太弱的信号（噪声）
        let magnitude = length(raw)
        guard magnitude > 2.0 else { return }

        // 从变换矩阵取世界坐标
        let pos = SIMD3<Float>(currentTransform.columns.3.x,
                               currentTransform.columns.3.y,
                               currentTransform.columns.3.z)

        let sample = MagSample(position: pos,
                               field: raw,
                               magnitude: magnitude,
                               timestamp: data.timestamp)

        samples.append(sample)
        addToVoxelGrid(sample)
        onNewSample?(sample)
    }

    // MARK: - 体素网格插值（反距离权重 IDW）
    private func addToVoxelGrid(_ sample: MagSample) {
        // 找到这个点周围 3x3x3 的体素格子，全部加权更新
        let center = worldToVoxel(sample.position)

        for dx in -1...1 {
            for dy in -1...1 {
                for dz in -1...1 {
                    let key = SIMD3<Int>(center.x + dx,
                                        center.y + dy,
                                        center.z + dz)
                    let voxelCenter = voxelToWorld(key)
                    let dist = distance(sample.position, voxelCenter)
                    let weight = 1.0 / max(dist * dist, 0.0001)

                    voxels[key, default: Voxel()].totalField  += sample.field * weight
                    voxels[key, default: Voxel()].totalWeight += weight
                    voxels[key, default: Voxel()].sampleCount += 1
                }
            }
        }
    }

    // MARK: - 生成粒子系统需要的矢量场数据
    func getInterpolatedField(at position: SIMD3<Float>) -> SIMD3<Float>? {
        let key = worldToVoxel(position)

        // 找最近的有数据的体素
        var bestVoxel: Voxel? = nil
        var bestDist = Float.infinity

        for dx in -2...2 {
            for dy in -2...2 {
                for dz in -2...2 {
                    let k = SIMD3<Int>(key.x+dx, key.y+dy, key.z+dz)
                    if let v = voxels[k], v.sampleCount > 0 {
                        let vPos = voxelToWorld(k)
                        let d = distance(position, vPos)
                        if d < bestDist {
                            bestDist = d
                            bestVoxel = v
                        }
                    }
                }
            }
        }

        return bestVoxel?.averageField
    }

    // 获取所有有数据的体素，用于渲染
    func getAllVoxels() -> [(position: SIMD3<Float>, field: SIMD3<Float>, magnitude: Float)] {
        return voxels.compactMap { (key, voxel) in
            guard voxel.sampleCount > 0 else { return nil }
            let field = voxel.averageField
            let mag = length(field)
            guard mag > 1.0 else { return nil }
            return (voxelToWorld(key), field, mag)
        }
    }

    func clearSamples() {
        samples = []
        voxels = [:]
    }

    // MARK: - 坐标转换
    private func worldToVoxel(_ pos: SIMD3<Float>) -> SIMD3<Int> {
        return SIMD3<Int>(Int(floor(pos.x / voxelSize)),
                          Int(floor(pos.y / voxelSize)),
                          Int(floor(pos.z / voxelSize)))
    }

    private func voxelToWorld(_ key: SIMD3<Int>) -> SIMD3<Float> {
        return SIMD3<Float>(Float(key.x) * voxelSize + voxelSize * 0.5,
                            Float(key.y) * voxelSize + voxelSize * 0.5,
                            Float(key.z) * voxelSize + voxelSize * 0.5)
    }

    // MARK: - 统计信息
    var maxMagnitude: Float {
        samples.map(\.magnitude).max() ?? 1.0
    }

    var sampleCount: Int { samples.count }
}
