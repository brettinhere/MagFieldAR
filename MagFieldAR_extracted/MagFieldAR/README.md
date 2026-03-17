# MagFieldAR — 磁场可视化 AR App
## 完整项目搭建指南

### 1. 在 Xcode 新建项目

```
File → New → Project
选择：iOS → App
Product Name：MagFieldAR
Interface：Storyboard（选这个）
Language：Swift
Bundle Identifier：com.yourname.magfieldar
Minimum Deployments：iOS 16.0
```

---

### 2. 添加必要的 Info.plist 权限

在 Info.plist 里加这两条：

```xml
<key>NSCameraUsageDescription</key>
<string>需要摄像头用于AR追踪手机在空间中的位置</string>

<key>NSMotionUsageDescription</key>
<string>需要磁力计读取磁场数据</string>
```

或者在 Xcode 里：
Target → Info → Custom iOS Target Properties
点 + 添加：
- Privacy - Camera Usage Description
- Privacy - Motion Usage Description

---

### 3. 添加框架依赖

Target → General → Frameworks, Libraries, and Embedded Content
点 + 添加：
- ARKit.framework
- CoreMotion.framework
- SceneKit.framework

这三个都是系统框架，不需要 CocoaPods

---

### 4. 复制代码文件

把这三个文件拖进 Xcode 项目：
- MagneticFieldScanner.swift
- ParticleFieldRenderer.swift
- ViewController.swift

删掉 Xcode 自动生成的空 ViewController.swift（或者替换内容）

---

### 5. 修改 AppDelegate（如果需要）

AppDelegate.swift 保持默认即可，不需要修改

---

### 6. 编译运行

连接 iPhone（真机，不能用模拟器，模拟器没有磁力计和摄像头）
Xcode → Product → Run (⌘R)

---

## 使用方法

```
步骤一：点击"开始校准"
保持手机静止1秒，记录地磁背景

步骤二：移动到目标附近
磁铁、音箱、变压器、充电器、笔记本电脑
这些都有明显磁场

步骤三：在目标周围缓慢挥动手机
像喷漆一样，上下左右覆盖整个空间
每个位置停留0.5秒

步骤四：看到粒子流出现
颜色表示磁场强度：
蓝→青→绿→黄→橙→红（弱→强）

步骤五：点击"停止扫描"
然后随意移动手机视角
从不同角度观察磁力线的3D形态

步骤六：拿走磁铁
观察磁力线如何扭曲消散
```

---

## 最佳实验对象（场强从强到弱）

```
1. 钕铁硼强磁铁（最强，效果最震撼）
2. 音箱/耳机（有永磁体）
3. 充电中的笔记本电脑（电源砖附近）
4. 变压器/电机
5. 冰箱压缩机
6. 正在运行的台式机电源
```

---

## 调参说明（ParticleFieldRenderer.swift）

```swift
var maxParticles = 3000      // 粒子总数，越多越密但越卡
var particleSpeed: Float = 0.08  // 粒子流速
var particleLifespan: Float = 2.5 // 粒子存活时间（秒）
var spawnRate: Float = 40    // 每秒新增粒子数
```

如果手机卡顿，把 maxParticles 降到 1000

---

## 进阶扩展方向

```
1. 用 Metal shader 替换 SceneKit 节点
   → 支持 10万+ 粒子，更流畅

2. 加入磁场强度的声音反馈
   → 靠近强磁场时声音变化

3. 录制并导出扫描结果
   → 分享你扫描到的磁场形态

4. 多设备联合扫描
   → 多部手机同时扫描，数据融合
   → 更大范围的磁场重建

5. 实时模式
   → 不停止扫描，粒子实时更新
   → 可以看到交流电磁场的脉动
```
