import Foundation

enum HSDUnit: String, CaseIterable, Identifiable {
    case day = "Ngày"
    case month = "Tháng"
    case year = "Năm"

    var id: String { rawValue }
    var lowerLabel: String { rawValue.lowercased() }
}

enum HSDStatusTone {
    case safe
    case warning
    case danger
}

struct HSDPreset: Identifiable, Equatable {
    let id: String
    let value: Int
    let unit: HSDUnit
    let label: String

    static let all: [HSDPreset] = [
        HSDPreset(id: "3d", value: 3, unit: .day, label: "3 ngày"),
        HSDPreset(id: "7d", value: 7, unit: .day, label: "7 ngày"),
        HSDPreset(id: "15d", value: 15, unit: .day, label: "15 ngày"),
        HSDPreset(id: "30d", value: 30, unit: .day, label: "30 ngày"),
        HSDPreset(id: "3m", value: 3, unit: .month, label: "3 tháng"),
        HSDPreset(id: "6m", value: 6, unit: .month, label: "6 tháng"),
        HSDPreset(id: "12m", value: 12, unit: .month, label: "12 tháng")
    ]
}

struct HSDCalculationResult {
    let expiryDate: Date
    let formattedExpiry: String
    let formattedNSX: String
    let durationText: String
    let statusText: String
    let statusTone: HSDStatusTone
}

struct DateCheckResult {
    let mainText: String
    let formattedHSD: String
    let totalDaysText: String
    let usedDaysText: String
    let statusText: String
    let statusTone: HSDStatusTone
    let remainingPercent: Int?
}

enum HSDCalculatorEngine {
    private static let calendar = Calendar(identifier: .gregorian)
    private static let weekdaysVI = ["Chủ Nhật", "Thứ 2", "Thứ 3", "Thứ 4", "Thứ 5", "Thứ 6", "Thứ 7"]

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func weekdayVietnamese(for date: Date) -> String {
        let idx = calendar.component(.weekday, from: date) - 1
        guard idx >= 0 && idx < weekdaysVI.count else { return "" }
        return weekdaysVI[idx]
    }

    static func formatDate(_ date: Date) -> String {
        let comps = calendar.dateComponents([.day, .month, .year], from: date)
        let d = comps.day ?? 1
        let m = comps.month ?? 1
        let y = comps.year ?? 2026
        return String(format: "%02d/%02d/%04d", d, m, y)
    }

    static func diffCalendarDays(from: Date, to: Date) -> Int {
        let start = startOfDay(from)
        let end = startOfDay(to)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    static func addDays30DayCalendar(to date: Date, daysToAdd: Int) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        var y = comps.year ?? 2026
        var m = comps.month ?? 1
        var d = min(comps.day ?? 1, 30)

        var totalDays = d + daysToAdd
        while totalDays > 30 {
            totalDays -= 30
            m += 1
            if m > 12 {
                m = 1
                y += 1
            }
        }

        let maxDay = maxDayInMonth(year: y, month: m)
        let finalDay = min(max(totalDays, 1), maxDay)
        return calendar.date(from: DateComponents(year: y, month: m, day: finalDay)) ?? date
    }

    static func addMonthsRealCalendar(to date: Date, months: Int) -> Date {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let baseYear = comps.year ?? 2026
        let baseMonthZeroBased = (comps.month ?? 1) - 1
        let baseDay = comps.day ?? 1

        let totalMonths = baseMonthZeroBased + months
        let targetYear = baseYear + (totalMonths / 12)
        let targetMonth = (totalMonths % 12) + 1
        let maxDay = maxDayInMonth(year: targetYear, month: targetMonth)
        let clampedDay = min(baseDay, maxDay)

        return calendar.date(from: DateComponents(year: targetYear, month: targetMonth, day: clampedDay)) ?? date
    }

    private static func maxDayInMonth(year: Int, month: Int) -> Int {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: date) else {
            return 30
        }
        return range.count
    }

    static func calculateExpiry(
        nsx: Date,
        duration: Int,
        unit: HSDUnit,
        includeManufactureDay: Bool,
        useRealCalendar: Bool
    ) -> HSDCalculationResult? {
        guard duration > 0 else { return nil }
        let base = startOfDay(nsx)

        let resultDate: Date
        switch unit {
        case .day:
            let daysToAdd = includeManufactureDay ? max(0, duration - 1) : duration
            if useRealCalendar {
                resultDate = calendar.date(byAdding: .day, value: daysToAdd, to: base) ?? base
            } else {
                resultDate = addDays30DayCalendar(to: base, daysToAdd: daysToAdd)
            }
        case .month, .year:
            let totalMonths = unit == .year ? duration * 12 : duration
            if useRealCalendar {
                let added = addMonthsRealCalendar(to: base, months: totalMonths)
                if includeManufactureDay {
                    resultDate = calendar.date(byAdding: .day, value: -1, to: added) ?? added
                } else {
                    resultDate = added
                }
            } else {
                let rawDays = totalMonths * 30
                let daysToAdd = includeManufactureDay ? max(0, rawDays - 1) : rawDays
                resultDate = addDays30DayCalendar(to: base, daysToAdd: daysToAdd)
            }
        }

        let diff = diffCalendarDays(from: Date(), to: resultDate)
        let weekday = weekdayVietnamese(for: resultDate)
        let statusText: String
        let statusTone: HSDStatusTone

        if diff < 0 {
            statusTone = .danger
            statusText = "\(weekday) · Quá hạn \(abs(diff)) ngày"
        } else if diff == 0 {
            statusTone = .danger
            statusText = "\(weekday) · Hết hạn hôm nay!"
        } else if diff <= 7 {
            statusTone = .warning
            statusText = "\(weekday) · Cận date (còn \(diff) ngày)"
        } else {
            statusTone = .safe
            statusText = "\(weekday) · Còn \(diff) ngày"
        }

        return HSDCalculationResult(
            expiryDate: resultDate,
            formattedExpiry: formatDate(resultDate),
            formattedNSX: "\(weekdayVietnamese(for: base)), \(formatDate(base))",
            durationText: "\(duration) \(unit.lowerLabel)",
            statusText: statusText,
            statusTone: statusTone
        )
    }

    static func evaluateNearDate(hsd: Date, nsx: Date?) -> DateCheckResult {
        let today = startOfDay(Date())
        let hsdDay = startOfDay(hsd)
        let daysLeft = diffCalendarDays(from: today, to: hsdDay)

        let mainText: String
        if daysLeft > 0 {
            mainText = "Còn \(daysLeft) ngày"
        } else if daysLeft == 0 {
            mainText = "Hôm nay"
        } else {
            mainText = "Quá \(abs(daysLeft)) ngày"
        }

        var tone: HSDStatusTone = .safe
        var status = "Còn hạn sử dụng"

        if daysLeft < 0 {
            tone = .danger
            status = "Đã hết hạn — Cần hủy / rút kệ"
        } else if daysLeft == 0 {
            tone = .danger
            status = "Hết hạn trong hôm nay!"
        } else if daysLeft <= 3 {
            tone = .danger
            status = "Cận date gấp (≤ 3 ngày)"
        } else if daysLeft <= 7 {
            tone = .warning
            status = "Sắp hết hạn (≤ 7 ngày)"
        }

        var totalText = "Chưa nhập NSX"
        var usedText = "..."
        var percent: Int? = nil

        if let nsxDate = nsx {
            let nsxDay = startOfDay(nsxDate)
            let totalDays = diffCalendarDays(from: nsxDay, to: hsdDay)
            if totalDays > 0 {
                let usedDays = max(0, diffCalendarDays(from: nsxDay, to: today))
                let usedPct = min(100, Int(round(Double(usedDays) / Double(totalDays) * 100.0)))
                let remainPct = max(0, min(100, Int(round(Double(daysLeft) / Double(totalDays) * 100.0))))

                totalText = "\(totalDays) ngày"
                usedText = "\(usedDays) ngày (\(usedPct)%)"
                percent = remainPct

                if remainPct < 20 && daysLeft > 0 && tone == .safe {
                    tone = .danger
                    status = "Cận date (chỉ còn \(remainPct)% HSD)"
                } else if remainPct <= 50 && daysLeft > 0 && tone == .safe {
                    tone = .warning
                    status = "Đã qua quá nửa HSD (còn \(remainPct)%)"
                }
            } else {
                totalText = "NSX phải nhỏ hơn HSD"
            }
        }

        return DateCheckResult(
            mainText: mainText,
            formattedHSD: "\(weekdayVietnamese(for: hsdDay)), \(formatDate(hsdDay))",
            totalDaysText: totalText,
            usedDaysText: usedText,
            statusText: status,
            statusTone: tone,
            remainingPercent: percent
        )
    }
}
