import SwiftUI
import AVFoundation
import Vision
import CoreMotion
import CoreImage
import CoreImage.CIFilterBuiltins
import Photos
import UIKit

// MARK: - 场景 / 滤镜 / 拍法

enum SceneType: String, CaseIterable {
    case portrait = "人像"
    case landscape = "风景"
    case food = "美食"
    case street = "街拍"
}

enum FilterPreset: String, CaseIterable {
    case original = "原图"
    case cream = "奶油肌"
    case film = "胶片"
    case fresh = "清新"
    case sunset = "落日"
    case mono = "黑白"
    case vivid = "鲜艳"
    case cinema = "电影感"
    case tealOrange = "青橙大片"

    var desc: String {
        switch self {
        case .original: return "不加滤镜"
        case .cream: return "柔光奶油肌 · 皮肤更通透"
        case .film: return "胶片颗粒 · 复古氛围"
        case .fresh: return "清新明亮 · 干净通透"
        case .sunset: return "暖色落日 · 氛围拉满"
        case .mono: return "黑白 · 高级感"
        case .vivid: return "Velvia 鲜艳 · 风光大片"
        case .cinema: return "电影感 · 暗角青调"
        case .tealOrange: return "青橙大片 · 景色出片"
        }
    }
}

struct ShotPlan: Identifiable {
    let id = UUID()
    let name: String
    let zoom: CGFloat
    let tip: String
    let filter: FilterPreset
    let targetX: CGFloat  // 目标圆环位置（相对取景框 0-1）
    let targetY: CGFloat
}

func plans(for scene: SceneType) -> [ShotPlan] {
    switch scene {
    case .portrait:
        return [
            ShotPlan(name: "九分身", zoom: 1.4, tip: "人物完整入镜，头顶留白", filter: .cream, targetX: 0.5, targetY: 0.42),
            ShotPlan(name: "七分身 · 居中", zoom: 2.0, tip: "人物居中，背景干净", filter: .cream, targetX: 0.5, targetY: 0.45),
            ShotPlan(name: "半身特写", zoom: 3.0, tip: "眼神对镜头，背景虚化感", filter: .film, targetX: 0.5, targetY: 0.4),
        ]
    case .landscape:
        return [
            ShotPlan(name: "全景大片", zoom: 1.0, tip: "地平线放三分之一处", filter: .tealOrange, targetX: 0.5, targetY: 0.38),
            ShotPlan(name: "框架构图", zoom: 1.8, tip: "门洞/树枝为框，框住主体", filter: .vivid, targetX: 0.5, targetY: 0.45),
            ShotPlan(name: "景色特写", zoom: 2.5, tip: "只留主体和光影", filter: .cinema, targetX: 0.42, targetY: 0.42),
        ]
    case .food:
        return [
            ShotPlan(name: "俯拍全桌", zoom: 1.0, tip: "手机放平正上方俯拍", filter: .fresh, targetX: 0.5, targetY: 0.5),
            ShotPlan(name: "45度斜拍", zoom: 1.5, tip: "45 度角最有食欲", filter: .sunset, targetX: 0.5, targetY: 0.46),
            ShotPlan(name: "美食特写", zoom: 2.0, tip: "贴近主体，突出质感", filter: .vivid, targetX: 0.5, targetY: 0.45),
        ]
    case .street:
        return [
            ShotPlan(name: "环境街拍", zoom: 1.0, tip: "人和环境一起入镜讲故事", filter: .film, targetX: 0.42, targetY: 0.45),
            ShotPlan(name: "故事构图", zoom: 1.8, tip: "主体放三分线交点", filter: .cinema, targetX: 0.66, targetY: 0.4),
            ShotPlan(name: "街景特写", zoom: 2.5, tip: "招牌/光影细节特写", filter: .tealOrange, targetX: 0.5, targetY: 0.42),
        ]
    }
}

func defaultFilter(for scene: SceneType) -> FilterPreset {
    switch scene {
    case .portrait: return .cream
    case .landscape: return .tealOrange
    case .food: return .sunset
    case .street: return .film
    }
}

// MARK: - AI 调色（CoreImage 本地烘焙进照片）

func applyFilter(_ preset: FilterPreset, to image: UIImage) -> UIImage {
    guard preset != .original, let ci = CIImage(image: image) else { return image }
    let ctx = CIContext()
    var out = ci
    let controls = CIFilter.colorControls()
    controls.inputImage = out
    switch preset {
    case .cream: controls.brightness = 0.06; controls.contrast = 0.96; controls.saturation = 1.05
    case .film: controls.brightness = 0.0; controls.contrast = 1.05; controls.saturation = 0.9
    case .fresh: controls.brightness = 0.05; controls.contrast = 1.02; controls.saturation = 1.12
    case .sunset: controls.brightness = 0.03; controls.contrast = 1.05; controls.saturation = 1.18
    case .mono: controls.saturation = 0; controls.contrast = 1.1
    case .vivid: controls.contrast = 1.08; controls.saturation = 1.35
    case .cinema: controls.brightness = -0.02; controls.contrast = 1.12; controls.saturation = 0.92
    case .tealOrange: controls.contrast = 1.1; controls.saturation = 1.22
    case .original: break
    }
    out = controls.outputImage ?? out
    if preset == .sunset || preset == .cream || preset == .tealOrange {
        let temp = CIFilter.temperatureAndTint()
        temp.inputImage = out
        temp.neutral = CIVector(x: preset == .tealOrange ? 5800 : 5200, y: 0)
        temp.targetNeutral = CIVector(x: 6500, y: 0)
        out = temp.outputImage ?? out
    }
    if preset == .cinema || preset == .tealOrange || preset == .film {
        let vig = CIFilter.vignette()
        vig.inputImage = out
        vig.intensity = preset == .film ? 0.7 : 1.1
        vig.radius = Float(max(ci.extent.width, ci.extent.height) * 0.75)
        out = vig.outputImage ?? out
    }
    guard let cg = ctx.createCGImage(out, from: ci.extent) else { return image }
    return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
}

// MARK: - 相机 + Vision 本地 AI 识别

final class CameraManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var device: AVCaptureDevice?
    private let queue = DispatchQueue(label: "camera.queue")
    private var lastAnalyze = Date.distantPast

    @Published var authorized = false
    @Published var detectedScene: SceneType = .landscape
    @Published var sceneConfidence: Float = 0
    @Published var faceWidthRatio: CGFloat = 0   // 人脸宽度占画面比例，用于估距离
    @Published var subjectLabel: String = ""
    @Published var zoom: CGFloat = 1
    @Published var isFront = false
    var onPhoto: ((UIImage) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true; configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                DispatchQueue.main.async { self?.authorized = ok }
                if ok { self?.configure() }
            }
        default:
            authorized = false
        }
    }

    private func configure() {
        queue.async { [weak self] in
            guard let self, !self.session.isRunning else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            self.addInput(position: .back)
            if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
            self.videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "vision.queue"))
            self.videoOutput.alwaysDiscardsLateVideoFrames = true
            if self.session.canAddOutput(self.videoOutput) { self.session.addOutput(self.videoOutput) }
            self.session.commitConfiguration()
            self.session.startRunning()
        }
    }

    private func addInput(position: AVCaptureDevice.Position) {
        session.inputs.forEach { session.removeInput($0) }
        let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
        guard let dev, let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) else { return }
        session.addInput(input)
        device = dev
        try? dev.lockForConfiguration()
        if dev.isFocusModeSupported(.continuousAutoFocus) { dev.focusMode = .continuousAutoFocus }
        if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
        dev.unlockForConfiguration()
    }

    func flip() {
        isFront.toggle()
        let pos: AVCaptureDevice.Position = isFront ? .front : .back
        queue.async { [weak self] in
            guard let self else { return }
            self.session.beginConfiguration()
            self.addInput(position: pos)
            self.session.commitConfiguration()
            DispatchQueue.main.async { self.zoom = 1 }
        }
    }

    func setZoom(_ z: CGFloat) {
        guard let dev = device else { return }
        let clamped = min(max(z, 1), min(dev.maxAvailableVideoZoomFactor, 8))
        try? dev.lockForConfiguration()
        dev.videoZoomFactor = clamped
        dev.unlockForConfiguration()
        zoom = clamped
    }

    func focus(at point: CGPoint) {
        guard let dev = device, dev.isFocusPointOfInterestSupported else { return }
        try? dev.lockForConfiguration()
        dev.focusPointOfInterest = point
        dev.focusMode = .autoFocus
        if dev.isExposurePointOfInterestSupported {
            dev.exposurePointOfInterest = point
            dev.exposureMode = .autoExpose
        }
        dev.unlockForConfiguration()
    }

    func capture() {
        let settings = AVCapturePhotoSettings()
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let img = UIImage(data: data) else { return }
        DispatchQueue.main.async { self.onPhoto?(img) }
    }

    // Vision 本地分类：场景识别 + 人脸大小（估距离），约每 1.2 秒一次
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(lastAnalyze) > 1.2,
              let pixel = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalyze = Date()
        let classify = VNClassifyImageRequest()
        let faces = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: pixel, orientation: .right, options: [:])
        try? handler.perform([classify, faces])
        let labels = (classify.results ?? []).prefix(6)
        let faceRatio = (faces.results ?? []).map { $0.boundingBox.width }.max() ?? 0
        let (scene, conf, label) = Self.mapScene(labels: Array(labels), hasFace: faceRatio > 0.04)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.detectedScene = scene
            self.sceneConfidence = conf
            self.faceWidthRatio = faceRatio
            self.subjectLabel = label
        }
    }

    static func mapScene(labels: [VNClassificationObservation], hasFace: Bool) -> (SceneType, Float, String) {
        if hasFace { return (.portrait, 0.95, "人物") }
        let foodKeys = ["food", "dish", "meal", "pizza", "burger", "cake", "coffee", "drink", "fruit", "vegetable", "dessert", "restaurant"]
        let streetKeys = ["building", "street", "city", "car", "shop", "sign", "road", "bridge", "tower"]
        let landKeys = ["mountain", "sky", "tree", "beach", "lake", "forest", "sunset", "cloud", "flower", "grass", "sea", "river"]
        var scores: [SceneType: Float] = [.food: 0, .street: 0, .landscape: 0]
        var bestLabel = ""
        for l in labels {
            let id = l.identifier.lowercased()
            if foodKeys.contains(where: { id.contains($0) }) { scores[.food]! += l.confidence }
            if streetKeys.contains(where: { id.contains($0) }) { scores[.street]! += l.confidence }
            if landKeys.contains(where: { id.contains($0) }) { scores[.landscape]! += l.confidence }
            if bestLabel.isEmpty { bestLabel = l.identifier }
        }
        let best = scores.max(by: { $0.value < $1.value })!
        if best.value < 0.05 { return (.landscape, 0.4, bestLabel) }
        return (best.key, min(best.value, 0.99), bestLabel)
    }
}

// MARK: - 方向传感器（准星实时跟随）

final class MotionManager: ObservableObject {
    private let manager = CMMotionManager()
    @Published var offsetX: CGFloat = 0  // 相对基线的左右转角（度）
    @Published var offsetY: CGFloat = 0
    private var baseYaw: Double?
    private var basePitch: Double?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let m = motion else { return }
            let yaw = m.attitude.yaw * 180 / .pi
            let pitch = m.attitude.pitch * 180 / .pi
            if self.baseYaw == nil { self.baseYaw = yaw; self.basePitch = pitch }
            var dy = yaw - (self.baseYaw ?? yaw)
            if dy > 180 { dy -= 360 }
            if dy < -180 { dy += 360 }
            self.offsetX = CGFloat(dy)
            self.offsetY = CGFloat(pitch - (self.basePitch ?? pitch))
        }
    }

    func resetBaseline() { baseYaw = nil; basePitch = nil; offsetX = 0; offsetY = 0 }
    func stop() { manager.stopDeviceMotionUpdates(); resetBaseline() }
}

// MARK: - 预览

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }
    func updateUIView(_ uiView: PreviewView, context: Context) {}
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

enum GuideStage { case idle, distance, analyzing, plans, guiding, framed }
enum GridMode: String, CaseIterable { case thirds = "三分线", golden = "黄金线", diagonal = "对角线", off = "关" }

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @StateObject private var motion = MotionManager()

    @State private var manualScene: SceneType? = nil
    @State private var stage: GuideStage = .idle
    @State private var grid: GridMode = .thirds
    @State private var filter: FilterPreset = .original
    @State private var showFilters = false
    @State private var chosenPlan: ShotPlan? = nil
    @State private var hint = "对准方向，点右下角 AI构图"
    @State private var toast: String? = nil
    @State private var resultImage: UIImage? = nil
    @State private var originalImage: UIImage? = nil
    @State private var showOriginal = false
    @State private var works: [UIImage] = []
    @State private var showWorks = false
    @State private var alignedSince: Date? = nil
    @State private var score = 0

    var scene: SceneType { manualScene ?? camera.detectedScene }

    // 距离估计：人脸占比越大离得越近；无人脸按场景给默认
    var estDistance: Double {
        if camera.faceWidthRatio > 0.02 {
            return Double(0.16 / camera.faceWidthRatio) * 1.2
        }
        switch scene {
        case .food: return 0.6
        case .portrait: return 1.8
        default: return 5
        }
    }
    var tooClose: Bool {
        switch scene {
        case .portrait: return estDistance < 1.3
        case .food: return estDistance < 0.35
        default: return false
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                viewfinder
                controlArea
            }
            if let toast {
                VStack { Spacer(); Text(toast).font(.footnote).padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.75)).foregroundColor(.white).clipShape(Capsule())
                    .padding(.bottom, 210) }
            }
        }
        .onAppear {
            camera.start()
            camera.onPhoto = { img in handlePhoto(img) }
        }
        .sheet(isPresented: Binding(get: { resultImage != nil }, set: { if !$0 { resultImage = nil } })) {
            resultSheet
        }
        .sheet(isPresented: $showWorks) { worksSheet }
    }

    // MARK: 取景框
    var viewfinder: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                if camera.authorized {
                    CameraPreview(session: camera.session)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "camera.fill").font(.largeTitle)
                        Text("需要相机权限\n去设置里允许「AI拍照出片」用相机").multilineTextAlignment(.center).font(.footnote)
                    }.foregroundColor(.white)
                }
                gridOverlay(w: w, h: h)
                if stage == .analyzing { starScan(w: w, h: h) }
                if stage == .guiding, let plan = chosenPlan { ringsOverlay(plan: plan, w: w, h: h) }
                if stage == .framed, let plan = chosenPlan { frameOverlay(plan: plan, w: w, h: h) }

                VStack {
                    HStack(spacing: 8) {
                        Text(manualScene == nil ? "Muse摄影师 · 自动识别\(scene.rawValue)" : "Muse摄影师 · \(scene.rawValue)")
                            .font(.caption.bold())
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.black.opacity(0.55)).foregroundColor(.white).clipShape(Capsule())
                    .onTapGesture { cycleScene() }
                    Text(hint).font(.footnote.bold())
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(stage == .framed ? Color.green.opacity(0.9) : Color.black.opacity(0.55))
                        .foregroundColor(.white).clipShape(Capsule())
                        .padding(.top, 8)
                    Spacer()
                    if stage == .distance { distanceCard }
                    if stage == .plans { plansCard }
                    zoomBar.padding(.bottom, 12)
                }
                .padding(.top, 12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28))
            .onTapGesture { loc in
                camera.focus(at: CGPoint(x: loc.x / w, y: loc.y / h))
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }

    func gridOverlay(w: CGFloat, h: CGFloat) -> some View {
        Canvas { ctx, size in
            guard grid != .off else { return }
            var path = Path()
            let fr: [CGFloat] = grid == .golden ? [0.382, 0.618] : [1.0/3, 2.0/3]
            if grid == .diagonal {
                path.move(to: .zero); path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.move(to: CGPoint(x: size.width, y: 0)); path.addLine(to: CGPoint(x: 0, y: size.height))
            } else {
                for f in fr {
                    path.move(to: CGPoint(x: size.width * f, y: 0)); path.addLine(to: CGPoint(x: size.width * f, y: size.height))
                    path.move(to: CGPoint(x: 0, y: size.height * f)); path.addLine(to: CGPoint(x: size.width, y: size.height * f))
                }
            }
            ctx.stroke(path, with: .color(.white.opacity(0.45)), lineWidth: 0.8)
        }
        .allowsHitTesting(false)
    }

    func starScan(w: CGFloat, h: CGFloat) -> some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                for i in 0..<70 {
                    let seed = Double(i) * 137.5
                    let x = (sin(seed) * 0.5 + 0.5) * size.width
                    let y = (cos(seed * 1.7) * 0.5 + 0.5) * size.height
                    let tw = 0.4 + 0.6 * abs(sin(t * 3 + seed))
                    let r = 1.5 + tw * 2
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(tw)))
                }
            }
        }
        .allowsHitTesting(false)
    }

    // 双圆环：目标环固定，准星环随手机转动实时移动
    func ringsOverlay(plan: ShotPlan, w: CGFloat, h: CGFloat) -> some View {
        let target = CGPoint(x: w * plan.targetX, y: h * plan.targetY)
        let cross = CGPoint(x: target.x + motion.offsetX * 9, y: target.y - motion.offsetY * 9)
        let dist = hypot(cross.x - target.x, cross.y - target.y)
        let aligned = dist < 26
        return ZStack {
            Path { p in p.move(to: cross); p.addLine(to: target) }
                .stroke(style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
                .foregroundColor(.white.opacity(0.8))
            Circle().stroke(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center), lineWidth: 4)
                .frame(width: 64, height: 64).position(target)
            ZStack {
                Circle().stroke(aligned ? Color.green : Color.white, lineWidth: 3).frame(width: 44, height: 44)
                Image(systemName: "plus").foregroundColor(aligned ? .green : .white).font(.headline)
            }.position(cross)
        }
        .allowsHitTesting(false)
        .onChange(of: aligned) { _, now in
            if now {
                if alignedSince == nil { alignedSince = Date() }
            } else { alignedSince = nil }
        }
        .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
            guard stage == .guiding else { return }
            if dist < 70 && !aligned { hint = "快对准了，慢慢移动手机让两个圆环重合" }
            if let since = alignedSince, Date().timeIntervalSince(since) > 0.6 {
                enterFramed(plan: plan)
            }
        }
    }

    // 发光渐变构图框：只有描边，中间透明
    func frameOverlay(plan: ShotPlan, w: CGFloat, h: CGFloat) -> some View {
        let fw = w * 0.72, fh = h * 0.62
        return RoundedRectangle(cornerRadius: 22)
            .stroke(LinearGradient(colors: [.pink, .cyan, .green], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 4)
            .frame(width: fw, height: fh)
            .shadow(color: .cyan.opacity(0.8), radius: 10)
            .position(x: w * plan.targetX, y: h * plan.targetY + 30)
            .allowsHitTesting(false)
    }

    var zoomBar: some View {
        HStack(spacing: 4) {
            ForEach([0.5, 1, 2, 4, 8], id: \.self) { z in
                Button(z == 0.5 ? ".5" : "\(Int(z))×") {
                    if z == 0.5 { showToast("0.5 超广角这台手机切不了，保持 1×") ; camera.setZoom(1) }
                    else { camera.setZoom(CGFloat(z)) }
                }
                .font(.footnote.bold())
                .frame(width: 40, height: 30)
                .background(abs(camera.zoom - CGFloat(z)) < 0.3 ? Color.white : Color.clear)
                .foregroundColor(abs(camera.zoom - CGFloat(z)) < 0.3 ? .black : .white)
                .clipShape(Circle())
            }
        }
        .padding(5).background(.black.opacity(0.55)).clipShape(Capsule())
    }

    var distanceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tooClose ? "再退一点" : "距离合适").font(.headline)
                Text(String(format: "约 %.1f 米", estDistance)).font(.subheadline).foregroundColor(.secondary)
                if tooClose {
                    Text("需后退").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.orange).foregroundColor(.white).clipShape(Capsule())
                }
            }
            Text(tooClose ? "给主体周围多留些空间" : "可继续后退，主体会更完整").font(.footnote).foregroundColor(.secondary)
            HStack {
                Text("最近").font(.caption2)
                Slider(value: .constant(min(max(estDistance / 4, 0), 1))).disabled(true)
                Text("最远").font(.caption2)
            }
            HStack(spacing: 10) {
                if tooClose {
                    Button("无法后退，就这样构图") { startAnalyzing() }
                        .font(.footnote).padding(.horizontal, 12).padding(.vertical, 9)
                        .background(Color(.systemGray5)).clipShape(Capsule())
                }
                Button("开始构图") { startAnalyzing() }
                    .font(.footnote.bold()).padding(.horizontal, 16).padding(.vertical, 9)
                    .background(Color.green).foregroundColor(.white).clipShape(Capsule())
            }
        }
        .padding(14).background(.white.opacity(0.95)).clipShape(RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    var plansCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Muse 的 3 种拍法 · \(scene.rawValue)").font(.headline)
            ForEach(plans(for: scene)) { plan in
                Button { choose(plan) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(plan.name)  \(String(format: "%.1f", plan.zoom))×").font(.subheadline.bold())
                            Text(plan.tip).font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Text(plan.filter.rawValue).font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Color(.systemGray6)).clipShape(Capsule())
                        Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                    }
                    .padding(12).background(Color(.systemGray6).opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .foregroundColor(.primary)
            }
        }
        .padding(14).background(.white.opacity(0.96)).clipShape(RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    // MARK: 底部控制区
    var controlArea: some View {
        VStack(spacing: 10) {
            if showFilters {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(FilterPreset.allCases, id: \.self) { f in
                            Button { filter = f; showToast("已应用「\(f.rawValue)」· \(f.desc)") } label: {
                                VStack(spacing: 4) {
                                    Circle().fill(LinearGradient(colors: [.cyan, .pink], startPoint: .top, endPoint: .bottom))
                                        .frame(width: 46, height: 46)
                                        .overlay(Circle().stroke(filter == f ? Color.green : .clear, lineWidth: 3))
                                    Text(f.rawValue).font(.caption2)
                                }
                            }.foregroundColor(.white)
                        }
                    }.padding(.horizontal, 16)
                }
            }
            HStack {
                toolButton(icon: "sparkles", label: manualScene == nil ? "自动·\(scene.rawValue)" : scene.rawValue) { cycleScene() }
                toolButton(icon: "grid", label: "辅助线") {
                    let all = GridMode.allCases
                    grid = all[(all.firstIndex(of: grid)! + 1) % all.count]
                    showToast("辅助线：\(grid.rawValue)")
                }
                toolButton(icon: "photo.on.rectangle", label: "作品库 \(works.count)") { showWorks = true }
                toolButton(icon: "arrow.triangle.2.circlepath.camera", label: "翻转") { camera.flip() }
            }
            HStack(alignment: .center) {
                VStack(spacing: 4) {
                    Button { showFilters.toggle() } label: {
                        Image(systemName: "circle.lefthalf.filled").font(.title3)
                            .frame(width: 54, height: 54).background(Color.white.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    Text("相机滤镜·\(filter.rawValue)").font(.caption2)
                }
                Spacer()
                Button { camera.capture() } label: {
                    ZStack {
                        Circle().stroke(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center), lineWidth: 5)
                            .frame(width: 78, height: 78)
                            .shadow(color: stage == .framed ? .green : .clear, radius: stage == .framed ? 16 : 0)
                        VStack(spacing: 1) {
                            Image(systemName: "sparkles").font(.caption)
                            Text("Muse").font(.caption.bold())
                        }
                    }
                }
                Spacer()
                VStack(spacing: 4) {
                    Button {
                        if stage == .idle { startAI() } else { exitGuide() }
                    } label: {
                        Image(systemName: stage == .idle ? "wand.and.stars" : "xmark").font(.title3)
                            .frame(width: 54, height: 54)
                            .background(stage == .idle ? Color.green : Color.white.opacity(0.12))
                            .clipShape(Circle())
                    }
                    Text(stage == .idle ? "AI构图" : "退出构图").font(.caption2)
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 26)
        }
        .padding(.vertical, 12)
        .background(Color.black)
    }

    func toolButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.body)
                Text(label).font(.caption2)
            }.frame(maxWidth: .infinity)
        }.foregroundColor(.white)
    }

    // MARK: 流程
    func cycleScene() {
        if manualScene == nil { manualScene = .portrait }
        else if let i = SceneType.allCases.firstIndex(of: manualScene!), i + 1 < SceneType.allCases.count {
            manualScene = SceneType.allCases[i + 1]
        } else { manualScene = nil }
        showToast(manualScene == nil ? "自动识别场景" : "手动模式：\(manualScene!.rawValue)")
    }

    func startAI() {
        stage = .distance
        hint = "已识别\(scene.rawValue)，先看距离"
    }

    func startAnalyzing() {
        stage = .analyzing
        hint = "正在进行\(scene.rawValue)构图分析，请稳住手机不要移动"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            guard stage == .analyzing else { return }
            stage = .plans
            hint = "选一种拍法，逐个试拍"
        }
    }

    func choose(_ plan: ShotPlan) {
        chosenPlan = plan
        stage = .guiding
        alignedSince = nil
        motion.resetBaseline()
        motion.start()
        // 给一个初始偏移，用户转动手腕把准星挪回圆环
        hint = "慢慢移动手机，让两个圆环重合"
    }

    func enterFramed(plan: ShotPlan) {
        stage = .framed
        camera.setZoom(plan.zoom)
        filter = plan.filter
        score = Int(78 + camera.sceneConfidence * 20)
        hint = "已自动应用「\(plan.filter.rawValue)」· \(plan.filter.desc)，快门发光了按下去"
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func exitGuide() {
        stage = .idle
        chosenPlan = nil
        motion.stop()
        hint = "对准方向，点右下角 AI构图"
    }

    func handlePhoto(_ img: UIImage) {
        originalImage = img
        let useFilter = stage == .framed || filter != .original ? filter : defaultFilter(for: scene)
        if filter == .original { filter = useFilter }
        resultImage = applyFilter(useFilter, to: img)
        score = score == 0 ? Int(75 + camera.sceneConfidence * 22) : score
        showOriginal = false
    }

    func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { if toast == text { toast = nil } }
    }

    // MARK: 结果 / 作品库
    var resultSheet: some View {
        VStack(spacing: 14) {
            Text("Muse 调色 · \(scene.rawValue) · 出片分 \(score)").font(.headline).padding(.top, 18)
            if let img = showOriginal ? originalImage : resultImage {
                Image(uiImage: img).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 16)
            }
            Text("滤镜「\(filter.rawValue)」· \(filter.desc)").font(.footnote).foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button(showOriginal ? "看调色后" : "对比原图") { showOriginal.toggle() }
                    .padding(.horizontal, 14).padding(.vertical, 10).background(Color(.systemGray5)).clipShape(Capsule())
                Button("AI 重新调色") {
                    let all = FilterPreset.allCases.filter { $0 != .original }
                    filter = all[(all.firstIndex(of: filter).map { $0 + 1 } ?? 0) % all.count]
                    if let orig = originalImage { resultImage = applyFilter(filter, to: orig) }
                }
                .padding(.horizontal, 14).padding(.vertical, 10).background(Color(.systemGray5)).clipShape(Capsule())
                Button("保存到相册") { saveToPhotos() }
                    .font(.body.bold()).padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Color.green).foregroundColor(.white).clipShape(Capsule())
            }
            Spacer()
        }
    }

    func saveToPhotos() {
        guard let img = resultImage else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: img)
            } completionHandler: { ok, _ in
                DispatchQueue.main.async {
                    if ok {
                        works.insert(img, at: 0)
                        resultImage = nil
                        exitGuide()
                        showToast("已保存到相册")
                    }
                }
            }
        }
    }

    var worksSheet: some View {
        VStack {
            Text("作品库").font(.headline).padding(.top, 18)
            if works.isEmpty {
                Spacer(); Text("还没有作品，拍一张吧").foregroundColor(.secondary); Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(Array(works.enumerated()), id: \.offset) { _, img in
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(height: 130).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }.padding(14)
                }
            }
        }
    }
}

@main
struct AICameraApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
