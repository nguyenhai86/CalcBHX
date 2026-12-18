import SwiftUI
import UIKit

enum AutoResetDuration: Double, CaseIterable, Identifiable {
    case oneSecond = 1.0
    case oneHalfSecond = 1.5
    case twoSeconds = 2.0
    case off = 0.0

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .oneSecond: return "1.0s"
        case .oneHalfSecond: return "1.5s"
        case .twoSeconds: return "2.0s"
        case .off: return "Tắt"
        }
    }

    var next: AutoResetDuration {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .oneSecond }
        return all[(idx + 1) % all.count]
    }
}

enum ScanFilterMode: String, CaseIterable, Identifiable, Sendable {
    case barcode = "Barcode"
    case qr = "QR"
    case both = "Cả hai"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .barcode: return "barcode"
        case .qr: return "qrcode"
        case .both: return "viewfinder"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let defaultDiscountRates: [Int] = [20, 25, 30, 33, 40, 50]

    private enum Keys {
        static let discountRates = "bhx_ios_discount_rates"
        static let soundEnabled = "bhx_ios_sound_enabled"
        static let darkMode = "bhx_ios_dark_mode"
        static let autoReset = "bhx_ios_auto_reset"
        static let keepScreenAwake = "bhx_ios_keep_screen_awake"
        static let autoCopyScan = "bhx_ios_auto_copy_scan"
        static let blurryBoost = "bhx_ios_blurry_boost"
        static let scanFilterMode = "bhx_ios_scan_filter_mode"
        static let singleShotScan = "bhx_ios_single_shot_scan"
    }

    @Published var discountRates: [Int] {
        didSet { saveDiscountRates() }
    }

    @Published var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: Keys.soundEnabled) }
    }

    @Published var darkMode: Bool {
        didSet { UserDefaults.standard.set(darkMode, forKey: Keys.darkMode) }
    }

    @Published var autoReset: AutoResetDuration {
        didSet { UserDefaults.standard.set(autoReset.rawValue, forKey: Keys.autoReset) }
    }

    @Published var keepScreenAwake: Bool {
        didSet {
            UserDefaults.standard.set(keepScreenAwake, forKey: Keys.keepScreenAwake)
            applyIdleTimer()
        }
    }

    @Published var autoCopyOnScan: Bool {
        didSet { UserDefaults.standard.set(autoCopyOnScan, forKey: Keys.autoCopyScan) }
    }

    @Published var blurryBoostEnabled: Bool {
        didSet { UserDefaults.standard.set(blurryBoostEnabled, forKey: Keys.blurryBoost) }
    }

    @Published var scanFilterMode: ScanFilterMode {
        didSet { UserDefaults.standard.set(scanFilterMode.rawValue, forKey: Keys.scanFilterMode) }
    }

    @Published var singleShotScan: Bool {
        didSet { UserDefaults.standard.set(singleShotScan, forKey: Keys.singleShotScan) }
    }

    @Published var isCompactFocusMode: Bool = false

    init() {
        let defaults = UserDefaults.standard

        if let saved = defaults.array(forKey: Keys.discountRates) as? [Int], !saved.isEmpty {
            self.discountRates = saved.sorted()
        } else {
            self.discountRates = Self.defaultDiscountRates
        }

        if defaults.object(forKey: Keys.soundEnabled) != nil {
            self.soundEnabled = defaults.bool(forKey: Keys.soundEnabled)
        } else {
            self.soundEnabled = true
        }

        self.darkMode = defaults.bool(forKey: Keys.darkMode)

        if defaults.object(forKey: Keys.autoReset) != nil,
           let duration = AutoResetDuration(rawValue: defaults.double(forKey: Keys.autoReset)) {
            self.autoReset = duration
        } else {
            self.autoReset = .oneSecond
        }

        if defaults.object(forKey: Keys.keepScreenAwake) != nil {
            self.keepScreenAwake = defaults.bool(forKey: Keys.keepScreenAwake)
        } else {
            self.keepScreenAwake = true
        }

        self.autoCopyOnScan = defaults.bool(forKey: Keys.autoCopyScan)

        if defaults.object(forKey: Keys.blurryBoost) != nil {
            self.blurryBoostEnabled = defaults.bool(forKey: Keys.blurryBoost)
        } else {
            self.blurryBoostEnabled = true
        }

        if let savedMode = defaults.string(forKey: Keys.scanFilterMode),
           let mode = ScanFilterMode(rawValue: savedMode) {
            self.scanFilterMode = mode
        } else {
            // Mặc định chỉ quét Barcode
            self.scanFilterMode = .barcode
        }

        if defaults.object(forKey: Keys.singleShotScan) != nil {
            self.singleShotScan = defaults.bool(forKey: Keys.singleShotScan)
        } else {
            // Mặc định quét 1 lần rồi tự khóa để tránh quét lặp liên tục
            self.singleShotScan = true
        }

        applyIdleTimer()
    }

    func applyIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = keepScreenAwake
    }

    func addDiscountRate(_ rate: Int) -> String? {
        guard rate >= 1 && rate <= 99 else {
            return "Vui lòng nhập số % từ 1 đến 99"
        }
        guard !discountRates.contains(rate) else {
            return "Mức \(rate)% đã tồn tại"
        }
        discountRates = (discountRates + [rate]).sorted()
        return nil
    }

    func removeDiscountRate(_ rate: Int) -> String? {
        guard discountRates.count > 1 else {
            return "Cần giữ lại ít nhất 1 mức giảm"
        }
        discountRates.removeAll { $0 == rate }
        return nil
    }

    func resetDefaultDiscounts() {
        discountRates = Self.defaultDiscountRates
    }

    private func saveDiscountRates() {
        UserDefaults.standard.set(discountRates, forKey: Keys.discountRates)
    }
}
