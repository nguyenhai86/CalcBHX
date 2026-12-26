import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct BarcodeScannerView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: BarcodeStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    let isTabActive: Bool
    let onToast: (String) -> Void

    @StateObject private var scanner = BarcodeScannerEngine()
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showClearConfirm: Bool = false
    @State private var isListExpanded: Bool = false
    @State private var showSearchBar: Bool = false

    private var green: Color { BHXTheme.primaryGreen(for: colorScheme) }
    private let zoomPresets: [CGFloat] = [1.0, 1.5, 2.0, 3.0]

    var body: some View {
        VStack(spacing: isListExpanded ? 0 : 8) {
            // Khung camera quét 4K + Vision AI + CoreImage khử mờ (ẩn khi mở rộng danh sách copy)
            if !isListExpanded {
                cameraCard
                    .padding(.horizontal, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            // Danh sách mã vạch đã lưu rộng và dài hơn với nút Copy -> Check Xanh Dương
            savedListCard
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
        }
        .onAppear {
            scanner.setScanMode(settings.scanFilterMode)
            scanner.setSingleShot(settings.singleShotScan)
            scanner.setBlurryBoost(settings.blurryBoostEnabled)
            scanner.onBarcodeDetected = { event in
                FeedbackManager.shared.scanSuccess(enabled: settings.soundEnabled)
                let saved = store.recordScan(
                    code: event.code,
                    symbology: event.symbology,
                    viaEnhancement: event.viaEnhancement,
                    autoCopy: settings.autoCopyOnScan
                )
                if settings.autoCopyOnScan {
                    onToast("Đã quét & copy: \(saved.code)")
                } else if event.viaEnhancement {
                    onToast("Khử mờ AI thành công: \(saved.code)")
                } else {
                    onToast("Đã quét: \(saved.code)")
                }
            }
            if isTabActive && !isListExpanded {
                scanner.checkPermissionAndStart()
            }
        }
        .onDisappear {
            scanner.stopSession()
        }
        .onChange(of: isTabActive) { _, active in
            if active && !isListExpanded {
                scanner.setScanMode(settings.scanFilterMode)
                scanner.setSingleShot(settings.singleShotScan)
                scanner.checkPermissionAndStart()
            } else {
                scanner.stopSession()
            }
        }
        .onChange(of: isListExpanded) { _, expanded in
            if expanded {
                scanner.stopSession()
            } else if isTabActive {
                scanner.setScanMode(settings.scanFilterMode)
                scanner.setSingleShot(settings.singleShotScan)
                scanner.checkPermissionAndStart()
            }
        }
        .onChange(of: settings.blurryBoostEnabled) { _, enabled in
            scanner.setBlurryBoost(enabled)
        }
        .onChange(of: settings.scanFilterMode) { _, mode in
            scanner.setScanMode(mode)
        }
        .onChange(of: settings.singleShotScan) { _, singleShot in
            scanner.setSingleShot(singleShot)
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    scanner.scanStaticImage(uiImage) { event in
                        if let event {
                            FeedbackManager.shared.scanSuccess(enabled: settings.soundEnabled)
                            store.recordScan(
                                code: event.code,
                                symbology: event.symbology,
                                viaEnhancement: event.viaEnhancement,
                                autoCopy: settings.autoCopyOnScan
                            )
                            onToast("Đã nhận diện từ ảnh: \(event.code)")
                        } else {
                            onToast("Không tìm thấy mã vạch trong ảnh này")
                        }
                    }
                }
                selectedPhotoItem = nil
            }
        }
        .alert("Xóa toàn bộ mã đã lưu?", isPresented: $showClearConfirm) {
            Button("Hủy", role: .cancel) {}
            Button("Xóa tất cả", role: .destructive) {
                store.clearAll()
                showSearchBar = false
                onToast("Đã xóa toàn bộ danh sách")
            }
        } message: {
            Text("Hành động này sẽ xóa toàn bộ \(store.items.count) mã vạch đã lưu trong máy.")
        }
    }

    // MARK: - Khung Camera 4K & Công Cụ Phần Cứng iPhone 13

    private var cameraCard: some View {
        VStack(spacing: 7) {
            // Chọn loại mã cần quét: Chỉ Barcode (mặc định) / Chỉ QR / Cả hai
            HStack(spacing: 4) {
                ForEach(ScanFilterMode.allCases) { mode in
                    let isSelected = settings.scanFilterMode == mode
                    Button {
                        guard settings.scanFilterMode != mode else { return }
                        FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                            settings.scanFilterMode = mode
                        }
                        onToast("Chế độ quét: \(mode.rawValue)")
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: mode.iconName)
                                .font(.system(size: 11.5, weight: .bold))
                            Text(mode.rawValue)
                                .font(.system(size: 12, weight: .heavy))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? green : Color.clear)
                        )
                        .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    }
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(BHXTheme.subtleBackground(for: colorScheme))
            )

            ZStack {
                if scanner.authorizationStatus == .authorized {
                    CameraPreviewView(
                        session: scanner.session,
                        onTapFocus: { devicePt, viewPt in
                            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                            scanner.focusAt(devicePoint: devicePt, viewPoint: viewPt)
                        },
                        onPinchZoom: { factor in
                            scanner.setZoom(factor)
                        },
                        currentZoom: { scanner.zoomFactor }
                    )

                    // Khung ngắm mã vạch tối ưu cho vùng ROI trung tâm
                    scannerOverlay

                    // Hiệu ứng chớp xanh khi bắt dính mã
                    if scanner.lastFlashSuccess {
                        Color.green.opacity(0.35)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }

                    // Vòng tròn báo điểm chạm lấy nét
                    if let pt = scanner.focusIndicatorPoint {
                        Circle()
                            .stroke(BHXTheme.amber, lineWidth: 2)
                            .frame(width: 52, height: 52)
                            .position(pt)
                            .allowsHitTesting(false)
                    }

                    // Lớp phủ khi đã quét xong 1 mã hoặc tạm dừng -> chạm bất kỳ đâu để quét mã tiếp
                    if scanner.isPaused {
                        Button {
                            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                            scanner.resumeForNextScan()
                        } label: {
                            ZStack {
                                Color.black.opacity(0.62)
                                VStack(spacing: 6) {
                                    if let code = scanner.lastCapturedCode {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 28))
                                            .foregroundStyle(BHXTheme.greenBright)
                                        Text(code)
                                            .font(.system(size: 14.5, weight: .heavy, design: .monospaced))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                            .padding(.horizontal, 12)
                                        Text("Chạm vào đây để quét sản phẩm tiếp")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 5)
                                            .background(BHXTheme.green)
                                            .clipShape(Capsule())
                                    } else {
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 30))
                                            .foregroundStyle(.white)
                                        Text("Đã tạm dừng · Chạm để quét tiếp")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    cameraPermissionPlaceholder
                }

                // Thanh trạng thái phía trên camera
                VStack {
                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(scanner.isRunning && !scanner.isPaused ? Color.green : BHXTheme.orange)
                                .frame(width: 7, height: 7)
                            Text(scanner.activeResolutionLabel)
                                .font(.system(size: 10.5, weight: .heavy))
                            if scanner.blurryBoostEnabled {
                                Text("· Khử mờ")
                                    .font(.system(size: 10.5, weight: .heavy))
                                    .foregroundStyle(BHXTheme.amber)
                            }
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.black.opacity(0.62))
                        .clipShape(Capsule())

                        Spacer()

                        Button {
                            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                            scanner.setPaused(!scanner.isPaused)
                        } label: {
                            Label(
                                scanner.isPaused ? "Tiếp tục" : "Tạm dừng",
                                systemImage: scanner.isPaused ? "play.fill" : "pause.fill"
                            )
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(scanner.isPaused ? BHXTheme.green : Color.black.opacity(0.55))
                            .clipShape(Capsule())
                        }
                    }
                    .padding(8)

                    Spacer()

                    // Thanh chọn nhanh mức Zoom (ẩn khi đang tạm dừng sau khi quét xong 1 mã)
                    if scanner.authorizationStatus == .authorized && !scanner.isPaused {
                        HStack(spacing: 6) {
                            ForEach(zoomPresets, id: \.self) { level in
                                let isSelected = abs(scanner.zoomFactor - level) < 0.2
                                Button {
                                    FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                                    scanner.setZoom(level)
                                } label: {
                                    Text(level == 1.5 ? "1.5×" : "\(Int(level))×")
                                        .font(.system(size: 11, weight: .black))
                                        .monospacedDigit()
                                        .foregroundStyle(isSelected ? Color.black : Color.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(isSelected ? BHXTheme.amber : Color.black.opacity(0.55))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        .padding(.bottom, 6)
                    }
                }
            }
            .frame(height: settings.scanFilterMode == .qr ? 180 : 152)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
            )

            // Thanh công cụ xử lý quét 1 lần / mã mờ / chói sáng / đèn Flash / chọn ảnh
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    toolPill(
                        title: settings.singleShotScan ? "Quét 1 lần" : "Liên tục",
                        icon: settings.singleShotScan ? "1.circle.fill" : "infinity",
                        active: settings.singleShotScan,
                        activeColor: green
                    ) {
                        FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                        settings.singleShotScan.toggle()
                        onToast(
                            settings.singleShotScan
                                ? "Bật quét 1 lần: tự dừng sau mỗi sản phẩm"
                                : "Quét liên tục: tự khóa mã đang giữ trong khung"
                        )
                    }

                    if scanner.hasTorch {
                        toolPill(
                            title: scanner.torchLevel.label,
                            icon: scanner.torchLevel == .off ? "flashlight.off.fill" : "flashlight.on.fill",
                            active: scanner.torchLevel != .off,
                            activeColor: BHXTheme.amber
                        ) {
                            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                            scanner.cycleTorch()
                        }
                    }

                    toolPill(
                        title: "Khử mờ AI",
                        icon: "wand.and.stars",
                        active: settings.blurryBoostEnabled,
                        activeColor: green
                    ) {
                        FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                        settings.blurryBoostEnabled.toggle()
                        onToast(settings.blurryBoostEnabled ? "Bật tăng cường quét mã mờ" : "Tắt tăng cường mã mờ")
                    }

                    toolPill(
                        title: "Chống chói",
                        icon: "sun.min.fill",
                        active: scanner.antiGlareEnabled,
                        activeColor: BHXTheme.orange
                    ) {
                        FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                        scanner.toggleAntiGlare()
                    }

                    toolPill(
                        title: "Nét tay",
                        icon: "camera.metering.center.weighted",
                        active: scanner.manualFocusEnabled,
                        activeColor: BHXTheme.copiedBlue
                    ) {
                        FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                        scanner.toggleManualFocus()
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 5) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 11.5, weight: .bold))
                            Text("Quét ảnh")
                                .font(.system(size: 11.5, weight: .heavy))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(BHXTheme.subtleBackground(for: colorScheme))
                        .foregroundStyle(.primary)
                        .clipShape(Capsule())
                    }
                }
            }

            // Thanh trượt chỉnh nét thủ công (khi bật Nét tay cho mã siêu gần / siêu mờ)
            if scanner.manualFocusEnabled {
                HStack(spacing: 10) {
                    Text("Gần")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { scanner.manualLensPosition },
                            set: { scanner.setManualLensPosition($0) }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(BHXTheme.copiedBlue)
                    Text("Xa")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BHXTheme.subtleBackground(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(BHXTheme.cardBackground(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.05), radius: 10, y: 4)
        )
    }

    private var scannerOverlay: some View {
        GeometryReader { geo in
            let isQR = settings.scanFilterMode == .qr
            let boxWidth = isQR ? min(geo.size.width * 0.42, 114) : geo.size.width * 0.88
            let boxHeight: CGFloat = isQR ? 106 : 74

            ZStack {
                // Khung ngắm bo góc nổi bật (dạng dải ngang cho Barcode, ô vuông cho QR)
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        scanner.lastFlashSuccess ? Color.green : Color.white.opacity(0.88),
                        lineWidth: 2.2
                    )
                    .frame(width: boxWidth, height: boxHeight)
                    .overlay(
                        Group {
                            if !isQR {
                                Rectangle()
                                    .fill(BHXTheme.greenBright.opacity(0.85))
                                    .frame(width: boxWidth - 16, height: 2)
                                    .shadow(color: BHXTheme.greenBright, radius: 4)
                            }
                        }
                    )
                    .animation(.spring(response: 0.25, dampingFraction: 0.85), value: isQR)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }

    private var cameraPermissionPlaceholder: some View {
        VStack(spacing: 8) {
            Image(systemName: "camera.fill")
                .font(.system(size: 26))
                .foregroundStyle(.secondary)
            Text(scanner.errorMessage ?? "Cần quyền Camera để quét mã vạch")
                .font(.system(size: 13, weight: .bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if scanner.authorizationStatus == .denied || scanner.authorizationStatus == .restricted {
                Button("Mở Cài Đặt iPhone") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .font(.system(size: 12.5, weight: .bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(green)
                .foregroundStyle(.white)
                .clipShape(Capsule())
            } else {
                Button("Cấp quyền Camera") {
                    scanner.checkPermissionAndStart()
                }
                .font(.system(size: 12.5, weight: .bold))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(green)
                .foregroundStyle(.white)
                .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BHXTheme.subtleBackground(for: colorScheme))
    }

    // MARK: - Danh Sách Mã Đã Quét + Nút Copy Check Xanh Dương

    private var savedListCard: some View {
        VStack(spacing: 8) {
            // Header danh sách
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Text("Đã lưu (\(store.items.count))")
                        .font(.system(size: 14.5, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    if store.copiedCount > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10.5, weight: .bold))
                            Text("\(store.copiedCount)")
                                .font(.system(size: 11, weight: .heavy))
                                .monospacedDigit()
                        }
                        .foregroundStyle(BHXTheme.copiedBlue)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(BHXTheme.copiedBlue.opacity(0.14))
                        .clipShape(Capsule())
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    if store.items.count >= 2 || !store.searchText.isEmpty {
                        let searchActive = showSearchBar || !store.searchText.isEmpty
                        Button {
                            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                                if searchActive {
                                    store.searchText = ""
                                    showSearchBar = false
                                } else {
                                    showSearchBar = true
                                }
                            }
                        } label: {
                            Image(systemName: searchActive ? "xmark" : "magnifyingglass")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(searchActive ? Color.white : Color.secondary)
                                .frame(width: 28, height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(searchActive ? green : BHXTheme.subtleBackground(for: colorScheme))
                                )
                        }
                        .accessibilityLabel(searchActive ? "Đóng tìm kiếm" : "Tìm mã")
                    }

                    Button {
                        FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            isListExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isListExpanded ? "camera.fill" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .bold))
                            Text(isListExpanded ? "Quét tiếp" : "Mở rộng")
                                .font(.system(size: 11.5, weight: .heavy))
                        }
                        .foregroundStyle(isListExpanded ? Color.white : green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isListExpanded ? green : green.opacity(0.14))
                        )
                    }
                    .fixedSize()

                    if !store.items.isEmpty {
                        Button {
                            let copied = store.copyAll(soundEnabled: settings.soundEnabled)
                            if copied > 0 {
                                onToast("Đã copy tất cả \(copied) mã!")
                            }
                        } label: {
                            Text("Copy hết")
                                .font(.system(size: 11.5, weight: .heavy))
                                .foregroundStyle(BHXTheme.copiedBlue)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(BHXTheme.copiedBlue.opacity(0.13))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .fixedSize()

                        Button {
                            showClearConfirm = true
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(BHXTheme.red)
                                .frame(width: 28, height: 28)
                                .background(BHXTheme.red.opacity(0.13))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .accessibilityLabel("Xóa tất cả")
                    }
                }
            }

            // Ô tìm kiếm nhanh (mở khi bấm kính lúp để nhường thêm chiều cao cho danh sách)
            if (store.items.count >= 2 && showSearchBar) || !store.searchText.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("Tìm mã đã quét...", text: $store.searchText)
                        .font(.system(size: 14, weight: .medium))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !store.searchText.isEmpty {
                        Button {
                            store.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(BHXTheme.subtleBackground(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Danh sách từng mã đã lưu
            if store.filteredItems.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text(store.searchText.isEmpty ? "Đưa mã vạch vào khung để quét & tự động lưu" : "Không tìm thấy mã phù hợp")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 20)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 8) {
                        ForEach(store.filteredItems) { item in
                            barcodeRow(item)
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(BHXTheme.cardBackground(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.05), radius: 10, y: 4)
        )
    }

    // MARK: - Hàng Mã Đã Lưu (Nút Copy -> Check Xanh Dương #007AFF)

    private func barcodeRow(_ item: ScannedBarcode) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.code)
                    .font(.system(size: 17, weight: .heavy, design: .monospaced))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 5) {
                    Text(item.symbology)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(green)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(green.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                    if item.scanCount > 1 {
                        Text("×\(item.scanCount)")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(BHXTheme.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(BHXTheme.orange.opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }

                    if item.decodedViaEnhancement {
                        Text("AI")
                            .font(.system(size: 9.5, weight: .black))
                            .foregroundStyle(.purple)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.purple.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }

                    Text(item.formattedTime)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // NÚT COPY: Chưa copy -> nút Copy; Đã bấm copy -> CHECK XANH DƯƠNG nổi bật!
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.78)) {
                    store.copyItem(item, soundEnabled: settings.soundEnabled)
                }
                onToast("Đã copy: \(item.code)")
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: item.isCopied ? "checkmark.circle.fill" : "doc.on.doc")
                        .font(.system(size: 15, weight: .bold))
                    Text(item.isCopied ? "Đã copy" : "Copy")
                        .font(.system(size: 13, weight: .heavy))
                }
                .foregroundStyle(item.isCopied ? Color.white : BHXTheme.copiedBlue)
                .padding(.horizontal, 10)
                .padding(.vertical, 11)
                .frame(minWidth: 96)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(item.isCopied ? BHXTheme.copiedBlue : BHXTheme.copiedBlue.opacity(0.14))
                )
            }
            .fixedSize()
            .buttonStyle(TactilePressStyle())

            // Nút xóa từng dòng
            Button {
                FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                withAnimation {
                    store.deleteItem(item)
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(BHXTheme.red)
                    .frame(width: 32, height: 38)
                    .background(BHXTheme.red.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(TactilePressStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(
                    item.isCopied
                        ? BHXTheme.copiedBlue.opacity(colorScheme == .dark ? 0.16 : 0.08)
                        : BHXTheme.subtleBackground(for: colorScheme)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(
                    item.isCopied ? BHXTheme.copiedBlue.opacity(0.55) : Color.clear,
                    lineWidth: 1.5
                )
        )
    }

    private func toolPill(
        title: String,
        icon: String,
        active: Bool,
        activeColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .bold))
                Text(title)
                    .font(.system(size: 11.5, weight: .heavy))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(active ? activeColor : BHXTheme.subtleBackground(for: colorScheme))
            .foregroundStyle(active ? Color.white : Color.primary)
            .clipShape(Capsule())
        }
        .buttonStyle(TactilePressStyle())
    }
}
