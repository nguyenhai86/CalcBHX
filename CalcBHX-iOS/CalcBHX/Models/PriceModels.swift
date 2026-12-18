import Foundation

struct PriceHistoryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let input: String
    let discount: Int?
    let originalPrice: Int
    let finalPrice: Int
    let timestamp: Date

    init(
        id: UUID = UUID(),
        input: String,
        discount: Int?,
        originalPrice: Int,
        finalPrice: Int,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.input = input
        self.discount = discount
        self.originalPrice = originalPrice
        self.finalPrice = finalPrice
        self.timestamp = timestamp
    }
}

struct PriceCalculationResult {
    let typedNumber: Int
    let originalPrice: Int
    let discountedPrice: Int
    let finalPrice: Int

    var savedAmount: Int {
        max(0, originalPrice - finalPrice)
    }
}

enum PriceCalculatorEngine {
    private static let formatter: NumberFormatter = {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.locale = Locale(identifier: "vi_VN")
        nf.groupingSeparator = "."
        return nf
    }()

    static func formatVND(_ value: Int) -> String {
        guard value != 0 else { return "0" }
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// Quy tắc làm tròn giá tem Bách Hóa Xanh:
    /// - Phần lẻ <= 200 -> làm tròn xuống 0
    /// - Phần lẻ <= 500 -> làm tròn lên 500
    /// - Phần lẻ > 500 -> làm tròn lên 1.000
    static func customRounding(_ amount: Int) -> Int {
        let remainder = amount % 1000
        let base = amount - remainder
        if remainder <= 200 {
            return base
        } else if remainder <= 500 {
            return base + 500
        } else {
            return base + 1000
        }
    }

    /// Phép tính số nguyên tuyệt đối:
    /// originalPrice = typedNumber * 100
    /// discountedPrice = originalPrice * (100 - rate) / 100 = typedNumber * (100 - rate)
    static func compute(input: String, discount: Int?) -> PriceCalculationResult {
        let typedNumber = Int(input) ?? 0
        let originalPrice = typedNumber * 100

        if let rate = discount, originalPrice > 0 {
            let discounted = typedNumber * (100 - rate)
            let rounded = customRounding(discounted)
            return PriceCalculationResult(
                typedNumber: typedNumber,
                originalPrice: originalPrice,
                discountedPrice: discounted,
                finalPrice: rounded
            )
        }

        return PriceCalculationResult(
            typedNumber: typedNumber,
            originalPrice: originalPrice,
            discountedPrice: 0,
            finalPrice: originalPrice
        )
    }
}

@MainActor
final class PriceCalculatorViewModel: ObservableObject {
    private static let historyKey = "bhx_ios_price_history"

    @Published var currentInput: String = "0"
    @Published var selectedDiscount: Int? = nil
    @Published var history: [PriceHistoryEntry] = []

    private var shouldResetInput: Bool = false
    private var lastKeyTime: Date = .distantPast

    init() {
        loadHistory()
    }

    var result: PriceCalculationResult {
        PriceCalculatorEngine.compute(input: currentInput, discount: selectedDiscount)
    }

    func toggleDiscount(_ rate: Int, soundEnabled: Bool) {
        FeedbackManager.shared.tapHaptic(enabled: soundEnabled)
        if selectedDiscount == rate {
            selectedDiscount = nil
            shouldResetInput = false
        } else {
            selectedDiscount = rate
            shouldResetInput = true
        }
        lastKeyTime = Date()
    }

    func handleKey(_ key: String, autoResetSeconds: Double, soundEnabled: Bool) {
        let now = Date()
        let isTimeout = autoResetSeconds > 0
            && now.timeIntervalSince(lastKeyTime) > autoResetSeconds
            && currentInput != "0"
        lastKeyTime = now

        if key == "C" {
            saveCurrentToHistory()
            FeedbackManager.shared.clearHaptic(enabled: soundEnabled)
            currentInput = "0"
            shouldResetInput = false
            return
        }

        if key == "BACK" {
            FeedbackManager.shared.tapHaptic(enabled: soundEnabled)
            if shouldResetInput || isTimeout {
                saveCurrentToHistory()
                currentInput = "0"
                shouldResetInput = false
            } else {
                currentInput.removeLast()
                if currentInput.isEmpty { currentInput = "0" }
            }
            return
        }

        if shouldResetInput || isTimeout {
            saveCurrentToHistory()
            FeedbackManager.shared.resetBeepAndHaptic(enabled: soundEnabled)
            currentInput = key
            shouldResetInput = false
        } else {
            FeedbackManager.shared.tapHaptic(enabled: soundEnabled)
            if currentInput == "0" {
                currentInput = key
            } else if currentInput.count < 9 {
                currentInput.append(key)
            }
        }
    }

    func restore(_ entry: PriceHistoryEntry, soundEnabled: Bool) {
        FeedbackManager.shared.tapHaptic(enabled: soundEnabled)
        currentInput = entry.input
        selectedDiscount = entry.discount
        shouldResetInput = true
        lastKeyTime = Date()
    }

    func clearHistory() {
        history.removeAll()
        persistHistory()
    }

    func validateSelectedDiscount(availableRates: [Int]) {
        if let selected = selectedDiscount, !availableRates.contains(selected) {
            selectedDiscount = nil
        }
    }

    private func saveCurrentToHistory() {
        let current = result
        guard current.originalPrice > 0 else { return }

        if let top = history.first,
           top.input == currentInput,
           top.discount == selectedDiscount,
           top.finalPrice == current.finalPrice {
            return
        }

        let entry = PriceHistoryEntry(
            input: currentInput,
            discount: selectedDiscount,
            originalPrice: current.originalPrice,
            finalPrice: current.finalPrice
        )
        history.insert(entry, at: 0)
        if history.count > 8 {
            history = Array(history.prefix(8))
        }
        persistHistory()
    }

    private func loadHistory() {
        guard let data = UserDefaults.standard.data(forKey: Self.historyKey),
              let decoded = try? JSONDecoder().decode([PriceHistoryEntry].self, from: data) else {
            return
        }
        history = decoded
    }

    private func persistHistory() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: Self.historyKey)
    }
}
