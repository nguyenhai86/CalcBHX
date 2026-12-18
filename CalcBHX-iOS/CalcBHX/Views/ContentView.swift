import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case price = "GIÁ TEM"
    case hsd = "TÍNH HSD"
    case scan = "QUÉT MÃ"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .price: return "tag.fill"
        case .hsd: return "calendar.badge.clock"
        case .scan: return "barcode.viewfinder"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var priceVM: PriceCalculatorViewModel
    @EnvironmentObject private var barcodeStore: BarcodeStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedTab: AppTab = .price
    @State private var showSettingsSheet = false
    @State private var showDiscountSheet = false
    @State private var toastMessage: String? = nil
    @State private var toastWorkItem: DispatchWorkItem? = nil

    var body: some View {
        ZStack(alignment: .bottom) {
            BHXTheme.pageBackground(for: colorScheme)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                if !settings.isCompactFocusMode || selectedTab != .price {
                    headerBar
                        .padding(.horizontal, 14)
                        .padding(.top, 6)

                    tabSwitcher
                        .padding(.horizontal, 14)
                } else {
                    HStack {
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                settings.isCompactFocusMode = false
                            }
                            showToast("Đã tắt chế độ tập trung")
                        } label: {
                            Label("Mở khóa giao diện", systemImage: "lock.open.fill")
                                .font(.system(size: 12.5, weight: .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(BHXTheme.orange.opacity(0.16))
                                .foregroundStyle(BHXTheme.orange)
                                .clipShape(Capsule())
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                }

                // Nội dung tab hiện tại
                Group {
                    switch selectedTab {
                    case .price:
                        PriceCalculatorView(
                            onOpenDiscountManager: { showDiscountSheet = true },
                            onToast: showToast
                        )
                    case .hsd:
                        HSDCalculatorView()
                    case .scan:
                        BarcodeScannerView(
                            isTabActive: selectedTab == .scan,
                            onToast: showToast
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Toast thông báo nổi
            if let message = toastMessage {
                Text(message)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(colorScheme == .dark ? Color.white.opacity(0.95) : Color.black.opacity(0.88))
                            .shadow(color: .black.opacity(0.22), radius: 12, y: 5)
                    )
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(99)
            }
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsSheetView(
                selectedTab: selectedTab,
                onOpenDiscountManager: {
                    showSettingsSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        showDiscountSheet = true
                    }
                },
                onToast: showToast
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showDiscountSheet) {
            DiscountManagerSheet(onToast: showToast)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Header Tích Hợp

    private var headerBar: some View {
        HStack {
            // Nút Menu cài đặt + chấm báo giữ sáng màn hình
            Button {
                FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                showSettingsSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.white.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )

                    Circle()
                        .fill(settings.keepScreenAwake ? Color.green : Color.red)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(BHXTheme.greenDark, lineWidth: 1.5))
                        .offset(x: 2, y: -2)
                }
            }

            Spacer()

            // Logo Bách Hóa Xanh
            Image("BHXLogo")
                .resizable()
                .scaledToFit()
                .frame(height: 30)

            Spacer()

            // Nút chuyển nhanh Dark Mode
            Button {
                FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                withAnimation(.easeInOut(duration: 0.2)) {
                    settings.darkMode.toggle()
                }
            } label: {
                Image(systemName: settings.darkMode ? "sun.max.fill" : "moon.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(BHXTheme.headerGradient())
                .shadow(color: BHXTheme.green.opacity(0.28), radius: 10, y: 4)
        )
    }

    // MARK: - Thanh 3 Tab (Giá Tem / Tính HSD / Quét Mã)

    private var tabSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    guard selectedTab != tab else { return }
                    FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                        selectedTab = tab
                        if tab != .price && settings.isCompactFocusMode {
                            settings.isCompactFocusMode = false
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 13, weight: .bold))
                        Text(tab.rawValue)
                            .font(.system(size: 12.5, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? BHXTheme.cardBackground(for: colorScheme) : Color.clear)
                            .shadow(color: isSelected ? .black.opacity(0.08) : .clear, radius: 4, y: 2)
                    )
                    .foregroundStyle(isSelected ? BHXTheme.primaryGreen(for: colorScheme) : Color.secondary)
                }
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
        )
    }

    // MARK: - Toast Helper

    func showToast(_ message: String) {
        toastWorkItem?.cancel()
        withAnimation(.easeOut(duration: 0.18)) {
            toastMessage = message
        }
        let item = DispatchWorkItem {
            withAnimation(.easeIn(duration: 0.2)) {
                toastMessage = nil
            }
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }
}

// MARK: - Settings Sheet

private struct SettingsSheetView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let selectedTab: AppTab
    let onOpenDiscountManager: () -> Void
    let onToast: (String) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("Tính giá tem") {
                    Button {
                        onOpenDiscountManager()
                    } label: {
                        Label("Quản lý mức giảm (%)", systemImage: "percent")
                    }

                    Button {
                        settings.autoReset = settings.autoReset.next
                        onToast("Tự xóa số sau: \(settings.autoReset.label)")
                    } label: {
                        HStack {
                            Label("Tự động xóa số mới", systemImage: "timer")
                            Spacer()
                            Text(settings.autoReset.label)
                                .fontWeight(.bold)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if selectedTab == .price {
                        Toggle(isOn: $settings.isCompactFocusMode) {
                            Label("Chế độ tập trung (ẩn tiêu đề)", systemImage: "lock.fill")
                        }
                        .tint(BHXTheme.green)
                    }
                }

                Section("Quét mã vạch (iPhone 13)") {
                    Picker("Loại mã quét", selection: $settings.scanFilterMode) {
                        ForEach(ScanFilterMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    Toggle(isOn: $settings.singleShotScan) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Quét 1 lần rồi dừng", systemImage: "1.circle.fill")
                            Text("Mỗi sản phẩm chỉ quét 1 lần, chạm camera để quét tiếp")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(BHXTheme.green)

                    Toggle(isOn: $settings.blurryBoostEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Tăng cường quét mã mờ (AI + GPU)", systemImage: "wand.and.stars")
                            Text("Dùng CoreImage Metal + Vision khử mờ & tăng tương phản")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(BHXTheme.green)

                    Toggle(isOn: $settings.autoCopyOnScan) {
                        Label("Tự động copy ngay khi quét", systemImage: "doc.on.clipboard")
                    }
                    .tint(BHXTheme.copiedBlue)
                }

                Section("Hệ thống") {
                    Toggle(isOn: $settings.keepScreenAwake) {
                        Label("Giữ màn hình luôn sáng", systemImage: "sun.min.fill")
                    }
                    .tint(BHXTheme.green)

                    Toggle(isOn: $settings.soundEnabled) {
                        Label("Âm thanh & Rung phản hồi", systemImage: "speaker.wave.2.fill")
                    }
                    .tint(BHXTheme.green)

                    Toggle(isOn: $settings.darkMode) {
                        Label("Chế độ tối (Dark Mode)", systemImage: "moon.fill")
                    }
                    .tint(BHXTheme.green)
                }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }
}
