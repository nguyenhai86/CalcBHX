import AVFoundation
import CoreImage
import Metal
import SwiftUI
import UIKit
import Vision

enum TorchLevel: Int, CaseIterable {
    case off = 0
    case low = 1
    case medium = 2
    case high = 3

    var next: TorchLevel {
        TorchLevel(rawValue: (rawValue + 1) % Self.allCases.count) ?? .off
    }

    var levelValue: Float {
        switch self {
        case .off: return 0.0
        case .low: return 0.35
        case .medium: return 0.70
        case .high: return 1.0
        }
    }

    var label: String {
        switch self {
        case .off: return "Đèn: Tắt"
        case .low: return "Đèn: 35%"
        case .medium: return "Đèn: 70%"
        case .high: return "Đèn: 100%"
        }
    }
}

struct BarcodeDetectionEvent: Equatable, Sendable {
    let id = UUID()
    let code: String
    let symbology: String
    let viaEnhancement: Bool
}

/// Động cơ quét mã vạch tối ưu phần cứng iPhone 13 (4K ISP + Vision Neural Engine + Metal CoreImage khử mờ)
final class BarcodeScannerEngine: NSObject, ObservableObject, @unchecked Sendable {
    // MARK: - Published UI State (cập nhật trên Main Thread)
    @Published var authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @Published var isRunning: Bool = false
    @Published var isPaused: Bool = false
    @Published var zoomFactor: CGFloat = 1.5
    @Published var maxZoomFactor: CGFloat = 5.0
    @Published var torchLevel: TorchLevel = .off
    @Published var hasTorch: Bool = false
    @Published var antiGlareEnabled: Bool = false
    @Published var manualFocusEnabled: Bool = false
    @Published var manualLensPosition: Float = 0.25
    @Published var blurryBoostEnabled: Bool = true
    @Published var scanMode: ScanFilterMode = .barcode
    @Published var singleShotEnabled: Bool = true
    @Published var lastCapturedCode: String? = nil
    @Published var activeResolutionLabel: String = "4K · Vision AI"
    @Published var focusIndicatorPoint: CGPoint? = nil
    @Published var lastFlashSuccess: Bool = false
    @Published var errorMessage: String? = nil

    /// Callback phát khi nhận diện thành công mã mới (đã chống trùng 1.8s)
    var onBarcodeDetected: (@MainActor (BarcodeDetectionEvent) -> Void)?

    // MARK: - Capture Session & Queues
    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.bhx.scanner.session", qos: .userInteractive)
    private let visionQueue = DispatchQueue(label: "com.bhx.scanner.vision", qos: .userInteractive)

    private var videoDevice: AVCaptureDevice?
    private let metadataOutput = AVCaptureMetadataOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()

    private var isConfigured = false
    private var isProcessingFrame = false
    private var frameCounter: UInt64 = 0
    private var recentSeenTimes: [String: CFTimeInterval] = [:]
    private var internalPaused: Bool = false
    private var internalBlurryBoost: Bool = true
    private var internalScanMode: ScanFilterMode = .barcode
    private var internalSingleShot: Bool = true

    // Metal-backed CIContext tái sử dụng trên GPU A15 để khử mờ + tăng tương phản siêu tốc (<10ms)
    private lazy var ciContext: CIContext = {
        if let metalDevice = MTLCreateSystemDefaultDevice() {
            return CIContext(
                mtlDevice: metalDevice,
                options: [.cacheIntermediates: false]
            )
        }
        return CIContext(options: [.useSoftwareRenderer: false, .cacheIntermediates: false])
    }()

    private static let barcodeVisionSymbologies: [VNBarcodeSymbology] = [
        .ean13,
        .ean8,
        .code128,
        .code39,
        .upce,
        .itf14,
        .i2of5
    ]

    private static let qrVisionSymbologies: [VNBarcodeSymbology] = [
        .qr,
        .dataMatrix
    ]

    private static let barcodeMetadataTypes: [AVMetadataObject.ObjectType] = [
        .ean13,
        .ean8,
        .code128,
        .code39,
        .upce,
        .itf14,
        .interleaved2of5
    ]

    private static let qrMetadataTypes: [AVMetadataObject.ObjectType] = [
        .qr,
        .dataMatrix
    ]

    private func visionSymbologies(for mode: ScanFilterMode) -> [VNBarcodeSymbology] {
        switch mode {
        case .barcode: return Self.barcodeVisionSymbologies
        case .qr: return Self.qrVisionSymbologies
        case .both: return Self.barcodeVisionSymbologies + Self.qrVisionSymbologies
        }
    }

    private func metadataTypes(for mode: ScanFilterMode) -> [AVMetadataObject.ObjectType] {
        switch mode {
        case .barcode: return Self.barcodeMetadataTypes
        case .qr: return Self.qrMetadataTypes
        case .both: return Self.barcodeMetadataTypes + Self.qrMetadataTypes
        }
    }

    override init() {
        super.init()
    }

    // MARK: - Permission & Lifecycle

    func checkPermissionAndStart() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        DispatchQueue.main.async {
            self.authorizationStatus = status
        }

        switch status {
        case .authorized:
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.authorizationStatus = granted ? .authorized : .denied
                }
                if granted {
                    self?.startSession()
                }
            }
        case .denied, .restricted:
            break
        @unknown default:
            break
        }
    }

    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession()
            }
            guard self.isConfigured else { return }
            if !self.session.isRunning {
                self.session.startRunning()
                self.applyInitialCameraTuning()
                DispatchQueue.main.async {
                    self.isRunning = true
                }
            }
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.setTorchLocked(.off)
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isRunning = false
                self.torchLevel = .off
            }
        }
    }

    func setPaused(_ paused: Bool) {
        visionQueue.async { [weak self] in
            guard let self else { return }
            self.internalPaused = paused
            if !paused {
                self.recentSeenTimes.removeAll()
            }
        }
        DispatchQueue.main.async {
            self.isPaused = paused
            if !paused {
                self.lastCapturedCode = nil
            }
        }
    }

    func resumeForNextScan() {
        setPaused(false)
    }

    func setBlurryBoost(_ enabled: Bool) {
        visionQueue.async { [weak self] in
            self?.internalBlurryBoost = enabled
        }
        DispatchQueue.main.async {
            self.blurryBoostEnabled = enabled
        }
    }

    func setSingleShot(_ enabled: Bool) {
        visionQueue.async { [weak self] in
            guard let self else { return }
            self.internalSingleShot = enabled
            if !enabled && self.internalPaused {
                self.internalPaused = false
            }
        }
        DispatchQueue.main.async {
            self.singleShotEnabled = enabled
            if !enabled && self.isPaused {
                self.isPaused = false
                self.lastCapturedCode = nil
            }
        }
    }

    func setScanMode(_ mode: ScanFilterMode) {
        visionQueue.async { [weak self] in
            guard let self else { return }
            self.internalScanMode = mode
            self.recentSeenTimes.removeAll()
        }
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured else { return }
            self.applyMetadataTypesLocked(for: mode)
        }
        DispatchQueue.main.async {
            self.scanMode = mode
        }
    }

    private func applyMetadataTypesLocked(for mode: ScanFilterMode) {
        let available = Set(metadataOutput.availableMetadataObjectTypes)
        let desired = metadataTypes(for: mode)
        metadataOutput.metadataObjectTypes = desired.filter { available.contains($0) }
    }

    // MARK: - Session Configuration (Tối ưu tối đa cho iPhone 13)

    private func configureSession() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // Ưu tiên 4K 3840x2160 để tăng gấp 4 lần mật độ điểm ảnh trên các vạch mã EAN-13 nhỏ/mờ
        var resLabel = "HD · Vision AI"
        if session.canSetSessionPreset(.hd4K3840x2160) {
            session.sessionPreset = .hd4K3840x2160
            resLabel = "4K · Vision AI"
        } else if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
            resLabel = "1080p · Vision AI"
        } else {
            session.sessionPreset = .high
        }

        // Camera góc rộng chính (f/1.6, cảm biến lớn + chống rung Sensor-Shift trên iPhone 13)
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video) else {
            DispatchQueue.main.async {
                self.errorMessage = "Không tìm thấy camera sau trên thiết bị."
            }
            return
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                DispatchQueue.main.async {
                    self.errorMessage = "Không thể kết nối đầu vào camera."
                }
                return
            }
            session.addInput(input)
            self.videoDevice = device
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Lỗi khởi tạo camera: \(error.localizedDescription)"
            }
            return
        }

        // Output 1: Hardware Metadata (cực nhanh cho mã rõ, lọc đúng chế độ Barcode / QR / Cả hai)
        if session.canAddOutput(metadataOutput) {
            session.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: visionQueue)
            applyMetadataTypesLocked(for: internalScanMode)
        }

        // Output 2: VideoDataOutput 4K cho Vision Neural Engine + Metal CoreImage khử mờ
        videoDataOutput.alwaysDiscardsLateVideoFrames = true
        videoDataOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        if session.canAddOutput(videoDataOutput) {
            session.addOutput(videoDataOutput)
            videoDataOutput.setSampleBufferDelegate(self, queue: visionQueue)
        }

        let maxZoom = min(device.activeFormat.videoMaxZoomFactor, 5.0)
        let hasTorchCap = device.hasTorch

        DispatchQueue.main.async {
            self.activeResolutionLabel = resLabel
            self.maxZoomFactor = maxZoom
            self.hasTorch = hasTorchCap
            self.errorMessage = nil
        }

        isConfigured = true
    }

    private func applyInitialCameraTuning() {
        guard let device = videoDevice else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            // Khóa vùng lấy nét gần (CỰC QUAN TRỌNG trên iPhone 13 để không bị trượt nét ra hậu cảnh)
            if device.isAutoFocusRangeRestrictionSupported {
                device.autoFocusRangeRestriction = .near
            }
            // Tắt Smooth AutoFocus để ống kính khóa nét tức thì khi lia qua sản phẩm
            if device.isSmoothAutoFocusSupported {
                device.isSmoothAutoFocusEnabled = false
            }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            if device.isLowLightBoostSupported {
                device.automaticallyEnablesLowLightBoostWhenAvailable = true
            }
            device.isSubjectAreaChangeMonitoringEnabled = true

            // Đặt zoom mặc định 1.5x (điểm ngọt của iPhone 13 để giữ khoảng cách ~16-20cm sắc nét nhất)
            let initialZoom = min(max(1.5, device.minAvailableVideoZoomFactor), min(device.activeFormat.videoMaxZoomFactor, 5.0))
            device.videoZoomFactor = initialZoom

            DispatchQueue.main.async {
                self.zoomFactor = initialZoom
            }
        } catch {
            // Không ảnh hưởng luồng quét nếu 1 thông số không khóa được
        }
    }

    // MARK: - Camera Hardware Controls

    func setZoom(_ factor: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            let clamped = min(
                max(factor, device.minAvailableVideoZoomFactor),
                min(device.activeFormat.videoMaxZoomFactor, 5.0)
            )
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.zoomFactor = clamped
                }
            } catch {}
        }
    }

    func cycleTorch() {
        let next = torchLevel.next
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.setTorchLocked(next)
        }
    }

    private func setTorchLocked(_ level: TorchLevel) {
        guard let device = videoDevice, device.hasTorch, device.isTorchAvailable else { return }
        do {
            try device.lockForConfiguration()
            if level == .off {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: level.levelValue)
            }
            device.unlockForConfiguration()
            DispatchQueue.main.async {
                self.torchLevel = level
            }
        } catch {}
    }

    func toggleAntiGlare() {
        let nextState = !antiGlareEnabled
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            let targetBias: Float = nextState ? -0.75 : 0.0
            let clamped = min(max(targetBias, device.minExposureTargetBias), device.maxExposureTargetBias)
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(clamped, completionHandler: nil)
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.antiGlareEnabled = nextState
                }
            } catch {}
        }
    }

    func toggleManualFocus() {
        let nextState = !manualFocusEnabled
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                if nextState, device.isLockingFocusWithCustomLensPositionSupported {
                    let pos = device.lensPosition
                    device.setFocusModeLocked(lensPosition: pos, completionHandler: nil)
                    DispatchQueue.main.async {
                        self.manualLensPosition = pos
                        self.manualFocusEnabled = true
                    }
                } else {
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isAutoFocusRangeRestrictionSupported {
                        device.autoFocusRangeRestriction = .near
                    }
                    DispatchQueue.main.async {
                        self.manualFocusEnabled = false
                    }
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func setManualLensPosition(_ position: Float) {
        let clamped = min(max(position, 0.0), 1.0)
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice,
                  device.isLockingFocusWithCustomLensPositionSupported else { return }
            do {
                try device.lockForConfiguration()
                device.setFocusModeLocked(lensPosition: clamped, completionHandler: nil)
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.manualLensPosition = clamped
                    self.manualFocusEnabled = true
                }
            } catch {}
        }
    }

    func focusAt(devicePoint: CGPoint, viewPoint: CGPoint) {
        DispatchQueue.main.async {
            self.focusIndicatorPoint = viewPoint
            self.manualFocusEnabled = false
        }

        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    }
                }
                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                }
                device.unlockForConfiguration()

                // Trả lại continuousAutoFocus sau 1.2s để lia sang mã khác vẫn tự bắt nét
                self.sessionQueue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                    guard let self, let dev = self.videoDevice, !self.manualFocusEnabled else { return }
                    do {
                        try dev.lockForConfiguration()
                        if dev.isFocusModeSupported(.continuousAutoFocus) {
                            dev.focusMode = .continuousAutoFocus
                        }
                        if dev.isAutoFocusRangeRestrictionSupported {
                            dev.autoFocusRangeRestriction = .near
                        }
                        dev.unlockForConfiguration()
                    } catch {}
                }
            } catch {}
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [weak self] in
            self?.focusIndicatorPoint = nil
        }
    }

    // MARK: - Static Image Scanning (Quét mã từ ảnh chụp / thư viện)

    func scanStaticImage(_ image: UIImage, completion: @escaping @MainActor (BarcodeDetectionEvent?) -> Void) {
        visionQueue.async { [weak self] in
            guard let self, let cgImage = image.cgImage else {
                Task { @MainActor in completion(nil) }
                return
            }

            // Pass 1: Ảnh gốc
            if let hit = self.runVision(on: cgImage, viaEnhancement: false) {
                Task { @MainActor in completion(hit) }
                return
            }

            // Pass 2: Tăng tương phản + khử mờ bằng CoreImage GPU
            let ci = CIImage(cgImage: cgImage)
            if let enhanced = self.enhanceImage(ci, aggressive: false),
               let hit = self.runVision(on: enhanced, viaEnhancement: true) {
                Task { @MainActor in completion(hit) }
                return
            }

            // Pass 3: Tăng sáng + phóng đại 1.5x + khử mờ mạnh
            if let enhancedHeavy = self.enhanceImage(ci, aggressive: true),
               let hit = self.runVision(on: enhancedHeavy, viaEnhancement: true) {
                Task { @MainActor in completion(hit) }
                return
            }

            Task { @MainActor in completion(nil) }
        }
    }

    // MARK: - Vision + CoreImage Deblur / Contrast Pipeline

    private func makeVisionRequest() -> VNDetectBarcodesRequest {
        let request = VNDetectBarcodesRequest()
        request.symbologies = visionSymbologies(for: internalScanMode)
        // Tự động chọn Revision mới nhất của hệ điều hành (iOS 17 -> iOS 26 / iOS 27 Neural Engine)
        if let latestRevision = VNDetectBarcodesRequest.supportedRevisions.max() {
            request.revision = latestRevision
        }
        return request
    }

    private func runVision(on pixelBuffer: CVPixelBuffer) -> BarcodeDetectionEvent? {
        let request = makeVisionRequest()
        // Tập trung mật độ tính toán vào vùng ngắm trung tâm
        request.regionOfInterest = CGRect(x: 0.06, y: 0.24, width: 0.88, height: 0.52)

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        do {
            try handler.perform([request])
            return extractBestObservation(from: request.results, viaEnhancement: false)
        } catch {
            return nil
        }
    }

    private func runVision(on cgImage: CGImage, viaEnhancement: Bool) -> BarcodeDetectionEvent? {
        let request = makeVisionRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            return extractBestObservation(from: request.results, viaEnhancement: viaEnhancement)
        } catch {
            return nil
        }
    }

    private func extractBestObservation(
        from observations: [VNBarcodeObservation]?,
        viaEnhancement: Bool
    ) -> BarcodeDetectionEvent? {
        guard let observations, !observations.isEmpty else { return nil }

        // Ưu tiên kết quả có độ tin cậy cao nhất và nằm gần tâm khung ngắm nhất
        let sorted = observations
            .filter { ($0.payloadStringValue?.isEmpty == false) }
            .sorted { lhs, rhs in
                if lhs.confidence != rhs.confidence {
                    return lhs.confidence > rhs.confidence
                }
                let lDist = hypot(lhs.boundingBox.midX - 0.5, lhs.boundingBox.midY - 0.5)
                let rDist = hypot(rhs.boundingBox.midX - 0.5, rhs.boundingBox.midY - 0.5)
                return lDist < rDist
            }

        guard let best = sorted.first, let payload = best.payloadStringValue else { return nil }
        return BarcodeDetectionEvent(
            code: payload,
            symbology: Self.displayName(for: best.symbology),
            viaEnhancement: viaEnhancement
        )
    }

    /// Bộ lọc GPU Metal xử lý mã vạch mờ / nhòe / in nhiệt nhạt / phản quang trên iPhone 13
    private func enhancePixelBufferROI(_ pixelBuffer: CVPixelBuffer, aggressive: Bool) -> CGImage? {
        let upright = CIImage(cvPixelBuffer: pixelBuffer).oriented(.right)
        let extent = upright.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        // Cắt đúng vùng ngắm trung tâm để GPU xử lý siêu nhanh ở độ phân giải 4K
        let cropRect = CGRect(
            x: extent.width * 0.06,
            y: extent.height * 0.28,
            width: extent.width * 0.88,
            height: extent.height * 0.44
        ).integral

        let cropped = upright.cropped(to: cropRect)
        return enhanceImage(cropped, aggressive: aggressive)
    }

    private func enhanceImage(_ input: CIImage, aggressive: Bool) -> CGImage? {
        var working = input

        if aggressive {
            // Chế độ khử mờ mạnh + kéo sáng cho tem in nhiệt mờ hoặc góc thiếu sáng
            working = working.applyingFilter(
                "CIGammaAdjust",
                parameters: ["inputPower": 0.82]
            )
            working = working.applyingFilter(
                "CIColorControls",
                parameters: [
                    kCIInputSaturationKey: 0.0,
                    kCIInputContrastKey: 2.55,
                    kCIInputBrightnessKey: 0.05
                ]
            )
            // Phóng nhẹ 1.45x giúp Vision tách rạch ròi các vạch nhỏ bị nhòe dính vào nhau
            working = working.applyingFilter(
                "CILanczosScaleTransform",
                parameters: [
                    kCIInputScaleKey: 1.45,
                    kCIInputAspectRatioKey: 1.0
                ]
            )
            working = working.applyingFilter(
                "CIUnsharpMask",
                parameters: [
                    kCIInputRadiusKey: 3.2,
                    kCIInputIntensityKey: 2.0
                ]
            )
        } else {
            // Chế độ cân bằng tốc độ cao: trắng đen + tăng tương phản + sắc nét cạnh vạch
            working = working.applyingFilter(
                "CIColorControls",
                parameters: [
                    kCIInputSaturationKey: 0.0,
                    kCIInputContrastKey: 2.0,
                    kCIInputBrightnessKey: 0.03
                ]
            )
            working = working.applyingFilter(
                "CIUnsharpMask",
                parameters: [
                    kCIInputRadiusKey: 2.4,
                    kCIInputIntensityKey: 1.5
                ]
            )
            working = working.applyingFilter(
                "CISharpenLuminance",
                parameters: [kCIInputSharpnessKey: 0.9]
            )
        }

        return ciContext.createCGImage(working, from: working.extent)
    }

    // MARK: - Debounced & Presence-Locked Emission (Chống quét lặp tuyệt đối)

    private func emitIfAccepted(_ event: BarcodeDetectionEvent) {
        guard !internalPaused else { return }

        let now = CACurrentMediaTime()
        // Xóa các mã đã rời khỏi khung ngắm lâu hơn 3.5 giây
        recentSeenTimes = recentSeenTimes.filter { (now - $0.value) < 3.5 }

        // Nếu mã này vẫn đang trong khung / vừa quét trong 3.5s -> chỉ gia hạn thời gian thấy, KHÔNG phát lặp
        if recentSeenTimes[event.code] != nil {
            recentSeenTimes[event.code] = now
            return
        }

        // Chấp nhận quét đúng 1 lần
        recentSeenTimes[event.code] = now

        let shouldAutoPause = internalSingleShot
        if shouldAutoPause {
            internalPaused = true
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.lastFlashSuccess = true
            if shouldAutoPause {
                self.isPaused = true
                self.lastCapturedCode = event.code
            }
            self.onBarcodeDetected?(event)
            try? await Task.sleep(nanoseconds: 250_000_000)
            self.lastFlashSuccess = false
        }
    }

    private static func displayName(for symbology: VNBarcodeSymbology) -> String {
        switch symbology {
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .code128: return "CODE-128"
        case .code39: return "CODE-39"
        case .upce: return "UPC-E"
        case .itf14: return "ITF-14"
        case .i2of5: return "ITF"
        case .qr: return "QR"
        case .dataMatrix: return "DataMatrix"
        default: return "BARCODE"
        }
    }

    private static func displayName(for objectType: AVMetadataObject.ObjectType) -> String {
        switch objectType {
        case .ean13: return "EAN-13"
        case .ean8: return "EAN-8"
        case .code128: return "CODE-128"
        case .code39: return "CODE-39"
        case .upce: return "UPC-E"
        case .itf14: return "ITF-14"
        case .interleaved2of5: return "ITF"
        case .qr: return "QR"
        case .dataMatrix: return "DataMatrix"
        default: return "BARCODE"
        }
    }
}

// MARK: - AVCaptureMetadataOutputObjectsDelegate (Fast Hardware Path)

extension BarcodeScannerEngine: AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !internalPaused else { return }
        guard let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let code = readable.stringValue,
              !code.isEmpty else {
            return
        }

        let event = BarcodeDetectionEvent(
            code: code,
            symbology: Self.displayName(for: readable.type),
            viaEnhancement: false
        )
        emitIfAccepted(event)
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate (Vision AI + CoreImage Deblur Path)

extension BarcodeScannerEngine: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !internalPaused, !isProcessingFrame else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        isProcessingFrame = true
        frameCounter &+= 1
        defer { isProcessingFrame = false }

        // Pass 1: Vision Neural Engine trực tiếp trên khung 4K
        if let rawHit = runVision(on: pixelBuffer) {
            emitIfAccepted(rawHit)
            return
        }

        // Pass 2: Khi mã bị mờ/nhạt/phản quang -> GPU CoreImage khử mờ + tăng tương phản
        guard internalBlurryBoost else { return }
        // Xen kẽ bộ lọc chuẩn (2/3 frame) và bộ lọc khử mờ mạnh + phóng đại (1/3 frame)
        let useAggressive = (frameCounter % 3 == 0)
        if let enhancedCG = enhancePixelBufferROI(pixelBuffer, aggressive: useAggressive),
           let enhancedHit = runVision(on: enhancedCG, viaEnhancement: true) {
            emitIfAccepted(enhancedHit)
        }
    }
}

// MARK: - SwiftUI Camera Preview View (UIViewRepresentable với Tap-to-Focus & Pinch-to-Zoom)

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let onTapFocus: (CGPoint, CGPoint) -> Void
    let onPinchZoom: (CGFloat) -> Void
    let currentZoom: () -> CGFloat

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject {
        private let parent: CameraPreviewView
        private var pinchStartZoom: CGFloat = 1.5

        init(parent: CameraPreviewView) {
            self.parent = parent
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? PreviewContainerView else { return }
            let viewPoint = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: viewPoint)
            parent.onTapFocus(devicePoint, viewPoint)
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began:
                pinchStartZoom = parent.currentZoom()
            case .changed:
                parent.onPinchZoom(pinchStartZoom * gesture.scale)
            default:
                break
            }
        }
    }

    final class PreviewContainerView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var previewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}
