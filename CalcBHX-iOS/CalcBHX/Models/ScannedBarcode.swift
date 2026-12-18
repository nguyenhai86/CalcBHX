import Foundation
import UIKit

struct ScannedBarcode: Identifiable, Codable, Equatable {
    let id: UUID
    let code: String
    let symbology: String
    var scannedAt: Date
    var scanCount: Int
    var isCopied: Bool
    var copiedAt: Date?
    var decodedViaEnhancement: Bool

    init(
        id: UUID = UUID(),
        code: String,
        symbology: String,
        scannedAt: Date = Date(),
        scanCount: Int = 1,
        isCopied: Bool = false,
        copiedAt: Date? = nil,
        decodedViaEnhancement: Bool = false
    ) {
        self.id = id
        self.code = code
        self.symbology = symbology
        self.scannedAt = scannedAt
        self.scanCount = scanCount
        self.isCopied = isCopied
        self.copiedAt = copiedAt
        self.decodedViaEnhancement = decodedViaEnhancement
    }

    var formattedTime: String {
        Self.timeFormatter.string(from: scannedAt)
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss · dd/MM/yyyy"
        df.locale = Locale(identifier: "vi_VN")
        return df
    }()
}

@MainActor
final class BarcodeStore: ObservableObject {
    private static let storageKey = "bhx_ios_scanned_barcodes_v1"

    @Published var items: [ScannedBarcode] = []
    @Published var latestItem: ScannedBarcode? = nil
    @Published var searchText: String = ""

    init() {
        load()
        latestItem = items.first
    }

    var filteredItems: [ScannedBarcode] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return items }
        return items.filter {
            $0.code.lowercased().contains(keyword) || $0.symbology.lowercased().contains(keyword)
        }
    }

    var copiedCount: Int {
        items.filter(\.isCopied).count
    }

    @discardableResult
    func recordScan(
        code: String,
        symbology: String,
        viaEnhancement: Bool,
        autoCopy: Bool
    ) -> ScannedBarcode {
        let now = Date()

        if autoCopy {
            UIPasteboard.general.string = code
        }

        if let existingIndex = items.firstIndex(where: { $0.code == code }) {
            var existing = items.remove(at: existingIndex)
            existing.scanCount += 1
            existing.scannedAt = now
            existing.decodedViaEnhancement = existing.decodedViaEnhancement || viaEnhancement
            if autoCopy {
                existing.isCopied = true
                existing.copiedAt = now
            }
            items.insert(existing, at: 0)
            latestItem = existing
            persist()
            return existing
        }

        let newItem = ScannedBarcode(
            code: code,
            symbology: symbology,
            scannedAt: now,
            scanCount: 1,
            isCopied: autoCopy,
            copiedAt: autoCopy ? now : nil,
            decodedViaEnhancement: viaEnhancement
        )
        items.insert(newItem, at: 0)
        if items.count > 200 {
            items = Array(items.prefix(200))
        }
        latestItem = newItem
        persist()
        return newItem
    }

    func copyItem(_ item: ScannedBarcode, soundEnabled: Bool) {
        UIPasteboard.general.string = item.code
        FeedbackManager.shared.copySuccess(enabled: soundEnabled)

        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isCopied = true
            items[idx].copiedAt = Date()
            if latestItem?.id == item.id {
                latestItem = items[idx]
            }
            persist()
        }
    }

    func copyAll(soundEnabled: Bool) -> Int {
        let targets = filteredItems
        guard !targets.isEmpty else { return 0 }
        let joined = targets.map(\.code).joined(separator: "\n")
        UIPasteboard.general.string = joined
        FeedbackManager.shared.copySuccess(enabled: soundEnabled)

        let now = Date()
        let targetIDs = Set(targets.map(\.id))
        for idx in items.indices where targetIDs.contains(items[idx].id) {
            items[idx].isCopied = true
            items[idx].copiedAt = now
        }
        if let latestID = latestItem?.id, let refreshed = items.first(where: { $0.id == latestID }) {
            latestItem = refreshed
        }
        persist()
        return targets.count
    }

    func deleteItem(_ item: ScannedBarcode) {
        items.removeAll { $0.id == item.id }
        if latestItem?.id == item.id {
            latestItem = items.first
        }
        persist()
    }

    func clearAll() {
        items.removeAll()
        latestItem = nil
        searchText = ""
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode([ScannedBarcode].self, from: data) else {
            return
        }
        items = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
