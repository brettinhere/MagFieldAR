import UIKit
import ARKit
import SceneKit
import CoreMotion

// ──────────────────────────────────────────────
//  状态机
// ──────────────────────────────────────────────
enum ScanState {
    case idle           // 初始
    case calibrating    // 正在记录地磁背景（1秒）
    case scanning       // 主动扫描中
    case viewing        // 扫描完毕，看结果
}

class ViewController: UIViewController {

    // MARK: - UI
    private var arView: ARSCNView!
    private var statusLabel: UILabel!
    private var actionButton: UIButton!
    private var clearButton: UIButton!
    private var statsLabel: UILabel!
    private var calibProgressView: UIProgressView!

    // MARK: - 核心组件
    private let scanner  = MagneticFieldScanner()
    private var renderer: ParticleFieldRenderer!

    // MARK: - 状态
    private var state: ScanState = .idle
    private var displayLink: CADisplayLink?

    // MARK: - 生命周期
    override func viewDidLoad() {
        super.viewDidLoad()
        setupAR()
        setupUI()
        renderer = ParticleFieldRenderer(scene: arView.scene)
        setupScanner()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        arView.session.run(config)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        arView.session.pause()
    }

    // MARK: - AR 设置
    private func setupAR() {
        arView = ARSCNView(frame: view.bounds)
        arView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        arView.delegate = self
        arView.scene = SCNScene()
        arView.automaticallyUpdatesLighting = true
        arView.antialiasingMode = .multisampling4X

        // 调暗 AR 背景，让粒子更显眼
        arView.alpha = 0.9
        view.addSubview(arView)
        view.backgroundColor = .black
    }

    // MARK: - UI 设置
    private func setupUI() {
        // 背景半透明遮罩（底部控制栏）
        let panel = UIView()
        panel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        panel.layer.cornerRadius = 20
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)

        // 状态标签
        statusLabel = UILabel()
        statusLabel.text = "点击开始扫描磁场"
        statusLabel.textColor = .white
        statusLabel.font = .systemFont(ofSize: 17, weight: .medium)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        // 统计标签
        statsLabel = UILabel()
        statsLabel.text = ""
        statsLabel.textColor = UIColor(white: 0.7, alpha: 1)
        statsLabel.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        statsLabel.textAlignment = .center
        statsLabel.numberOfLines = 3
        statsLabel.translatesAutoresizingMaskIntoConstraints = false

        // 校准进度条
        calibProgressView = UIProgressView(progressViewStyle: .bar)
        calibProgressView.progressTintColor = UIColor(red: 0, green: 1, blue: 0.5, alpha: 1)
        calibProgressView.trackTintColor = UIColor(white: 0.3, alpha: 1)
        calibProgressView.layer.cornerRadius = 3
        calibProgressView.clipsToBounds = true
        calibProgressView.isHidden = true
        calibProgressView.translatesAutoresizingMaskIntoConstraints = false

        // 主按钮
        actionButton = UIButton(type: .system)
        actionButton.setTitle("开始校准", for: .normal)
        actionButton.setTitleColor(.black, for: .normal)
        actionButton.backgroundColor = UIColor(red: 0, green: 1, blue: 0.53, alpha: 1)
        actionButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        actionButton.layer.cornerRadius = 14
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false

        // 清除按钮
        clearButton = UIButton(type: .system)
        clearButton.setTitle("清除", for: .normal)
        clearButton.setTitleColor(UIColor(white: 0.7, alpha: 1), for: .normal)
        clearButton.backgroundColor = UIColor(white: 0.2, alpha: 1)
        clearButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        clearButton.layer.cornerRadius = 14
        clearButton.addTarget(self, action: #selector(clearTapped), for: .touchUpInside)
        clearButton.translatesAutoresizingMaskIntoConstraints = false

        panel.addSubview(statusLabel)
        panel.addSubview(statsLabel)
        panel.addSubview(calibProgressView)
        panel.addSubview(actionButton)
        panel.addSubview(clearButton)
        view.addSubview(panel)

        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            panel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),

            statusLabel.topAnchor.constraint(equalTo: panel.topAnchor, constant: 16),
            statusLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            statsLabel.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            statsLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            statsLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            calibProgressView.topAnchor.constraint(equalTo: statsLabel.bottomAnchor, constant: 10),
            calibProgressView.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            calibProgressView.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            calibProgressView.heightAnchor.constraint(equalToConstant: 6),

            actionButton.topAnchor.constraint(equalTo: calibProgressView.bottomAnchor, constant: 14),
            actionButton.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            actionButton.trailingAnchor.constraint(equalTo: clearButton.leadingAnchor, constant: -10),
            actionButton.heightAnchor.constraint(equalToConstant: 50),
            actionButton.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -16),

            clearButton.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),
            clearButton.centerYAnchor.constraint(equalTo: actionButton.centerYAnchor),
            clearButton.widthAnchor.constraint(equalToConstant: 80),
            clearButton.heightAnchor.constraint(equalToConstant: 50),
        ])

        // 十字准线（帮助对齐）
        let crossH = UIView()
        crossH.backgroundColor = UIColor.white.withAlphaComponent(0.3)
        crossH.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(crossH)

        let crossV = UIView()
        crossV.backgroundColor = UIColor.white.withAlphaComponent(0.3)
        crossV.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(crossV)

        NSLayoutConstraint.activate([
            crossH.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            crossH.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -120),
            crossH.widthAnchor.constraint(equalToConstant: 24),
            crossH.heightAnchor.constraint(equalToConstant: 1),

            crossV.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            crossV.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -120),
            crossV.widthAnchor.constraint(equalToConstant: 1),
            crossV.heightAnchor.constraint(equalToConstant: 24),
        ])
    }

    // MARK: - 扫描器设置
    private func setupScanner() {
        scanner.onNewSample = { [weak self] sample in
            DispatchQueue.main.async {
                self?.updateStats()
            }
        }
    }

    // MARK: - 按钮事件
    @objc private func actionTapped() {
        switch state {
        case .idle:
            startCalibration()
        case .calibrating:
            break   // 等校准完成
        case .scanning:
            stopScanning()
        case .viewing:
            startCalibration()
        }
    }

    @objc private func clearTapped() {
        scanner.clearSamples()
        renderer.clear()
        updateStats()
    }

    // MARK: - 状态流转
    private func startCalibration() {
        state = .calibrating
        actionButton.isEnabled = false
        actionButton.setTitle("校准中...", for: .normal)
        actionButton.backgroundColor = UIColor(white: 0.4, alpha: 1)
        statusLabel.text = "请保持手机静止\n正在记录地磁背景..."
        calibProgressView.isHidden = false
        calibProgressView.progress = 0

        // 动态更新进度条
        var progress: Float = 0
        let progressTimer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] t in
            progress += 0.02
            self?.calibProgressView.setProgress(min(progress, 1.0), animated: false)
            if progress >= 1.0 { t.invalidate() }
        }

        scanner.calibrate { [weak self] success in
            progressTimer.invalidate()
            DispatchQueue.main.async {
                if success {
                    self?.startScanning()
                } else {
                    self?.statusLabel.text = "磁力计不可用"
                    self?.state = .idle
                }
            }
        }
    }

    private func startScanning() {
        state = .scanning
        actionButton.isEnabled = true
        actionButton.setTitle("停止扫描", for: .normal)
        actionButton.backgroundColor = UIColor(red: 1, green: 0.3, blue: 0.2, alpha: 1)
        statusLabel.text = "扫描中 — 在磁铁/电器周围缓慢挥动手机"
        calibProgressView.isHidden = true

        scanner.startScanning()

        // 启动渲染循环
        displayLink = CADisplayLink(target: self, selector: #selector(renderFrame))
        displayLink?.add(to: .main, forMode: .common)
    }

    private func stopScanning() {
        state = .viewing
        scanner.stopScanning()
        actionButton.setTitle("重新扫描", for: .normal)
        actionButton.backgroundColor = UIColor(red: 0, green: 1, blue: 0.53, alpha: 1)
        statusLabel.text = "扫描完成 — 移动视角查看磁力线"
    }

    // MARK: - 渲染循环
    @objc private func renderFrame() {
        guard let frame = arView.session.currentFrame else { return }

        // 把 ARKit 相机位置传给扫描器
        let transform = frame.camera.transform
        scanner.updateTransform(transform)

        // 更新粒子
        let camPos = SIMD3<Float>(transform.columns.3.x,
                                  transform.columns.3.y,
                                  transform.columns.3.z)
        renderer.update(time: CACurrentMediaTime(),
                        scanner: scanner,
                        cameraPosition: camPos)
    }

    // MARK: - 统计信息
    private func updateStats() {
        let count = scanner.sampleCount
        let maxMag = scanner.maxMagnitude
        statsLabel.text = String(format: "采样点：%d  |  最强磁场：%.1f μT", count, maxMag)
    }
}

// MARK: - ARSCNViewDelegate
extension ViewController: ARSCNViewDelegate {
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        // SceneKit 渲染循环（已在 displayLink 里处理，这里留空）
    }
}
