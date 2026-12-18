import SwiftUI
import UIKit

struct PriceCalculatorView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var vm: PriceCalculatorViewModel
    @Environment(\.colorScheme) private var colorScheme

    let onOpenDiscountManager: () -> Void
    let onToast: (String) -> Void

    private var green: Color { BHXTheme.primaryGreen(for: colorScheme) }

    var body: some View {
        GeometryReader { geo in
            let isCompactHeight = geo.size.height < 560
            let keyHeight: CGFloat = isCompactHeight ? 54 : min(72, max(58, (geo.size.height - 295) / 4))

            VStack(spacing: isCompactHeight ? 8 : 11) {
                resultCard(compact: isCompactHeight)

                if !vm.history.isEmpty {
                    historyStrip
                }

                discountBar

                keypad(keyHeight: keyHeight)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onChange(of: settings.discountRates) { _, newRates in
            vm.validateSelectedDiscount(availableRates: newRates)
        }
    }

    // MARK: - Thẻ Kết Quả Giá Ghi Tem

    private func resultCard(compact: Bool) -> some View {
        let calc = vm.result
        let formattedFinal = PriceCalculatorEngine.formatVND(calc.finalPrice)
        let fontSize: CGFloat = {
            if formattedFinal.count >= 11 { return compact ? 32 : 38 }
            if formattedFinal.count >= 8 { return compact ? 40 : 48 }
            return compact ? 48 : 58
        }()

        return VStack(spacing: compact ? 8 : 12) {
            HStack(spacing: 8) {
                Text("GIÁ GHI TEM")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)

                if let discount = vm.selectedDiscount {
                    let badgeText = calc.originalPrice > 0 && calc.savedAmount > 0
                        ? "-\(discount)% · Giảm \(PriceCalculatorEngine.formatVND(calc.savedAmount)) đ"
                        : "Đang chọn -\(discount)%"

                    Text(badgeText)
                        .font(.system(size: 11.5, weight: .heavy))
                        .foregroundStyle(green)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(green.opacity(0.14))
                        .clipShape(Capsule())
                }
            }

            Button {
                guard calc.finalPrice > 0 else { return }
                UIPasteboard.general.string = formattedFinal
                FeedbackManager.shared.copySuccess(enabled: settings.soundEnabled)
                onToast("Đã copy giá: \(formattedFinal) đ")
            } label: {
                Text(formattedFinal)
                    .font(.system(size: fontSize, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            VStack(spacing: 7) {
                HStack {
                    Text("Giá gốc")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(PriceCalculatorEngine.formatVND(calc.originalPrice)) đ")
                        .fontWeight(.heavy)
                        .monospacedDigit()
                }
                .font(.system(size: 14, weight: .semibold))

                Divider().opacity(0.5)

                HStack {
                    Text("Chưa làm tròn")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(PriceCalculatorEngine.formatVND(calc.discountedPrice)) đ")
                        .fontWeight(.heavy)
                        .monospacedDigit()
                        .foregroundStyle(BHXTheme.orange)
                }
                .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 9 : 11)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(BHXTheme.subtleBackground(for: colorScheme))
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, compact ? 14 : 18)
        .padding(.bottom, compact ? 12 : 16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(BHXTheme.cardBackground(for: colorScheme))
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [BHXTheme.green, BHXTheme.greenBright],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(height: 4)
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 22,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 22
                        )
                    )
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.3 : 0.06), radius: 12, y: 4)
        )
    }

    // MARK: - Lịch sử tính nhanh

    private var historyStrip: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(vm.history) { entry in
                        Button {
                            vm.restore(entry, soundEnabled: settings.soundEnabled)
                        } label: {
                            HStack(spacing: 3) {
                                Text(PriceCalculatorEngine.formatVND(entry.originalPrice))
                                    .foregroundStyle(.secondary)
                                if let disc = entry.discount {
                                    Text("-\(disc)%")
                                        .foregroundStyle(.secondary)
                                }
                                Text("→")
                                    .foregroundStyle(.secondary)
                                Text(PriceCalculatorEngine.formatVND(entry.finalPrice))
                                    .fontWeight(.heavy)
                                    .foregroundStyle(green)
                            }
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(BHXTheme.subtleBackground(for: colorScheme))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                vm.clearHistory()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(BHXTheme.subtleBackground(for: colorScheme))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(BHXTheme.cardBackground(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
                )
        )
    }

    // MARK: - Thanh Chọn Mức Giảm Giá

    private var discountBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(settings.discountRates, id: \.self) { rate in
                        let isActive = vm.selectedDiscount == rate
                        Button {
                            vm.toggleDiscount(rate, soundEnabled: settings.soundEnabled)
                        } label: {
                            Text("\(rate)%")
                                .font(.system(size: 15.5, weight: .heavy))
                                .monospacedDigit()
                                .padding(.horizontal, 17)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(
                                            isActive
                                                ? AnyShapeStyle(BHXTheme.headerGradient())
                                                : AnyShapeStyle(BHXTheme.subtleBackground(for: colorScheme))
                                        )
                                        .shadow(
                                            color: isActive ? BHXTheme.green.opacity(0.3) : .clear,
                                            radius: 6,
                                            y: 3
                                        )
                                )
                                .foregroundStyle(isActive ? Color.white : Color.primary)
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
            }

            Button {
                FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                onOpenDiscountManager()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(green)
                    .frame(width: 40, height: 40)
                    .background(green.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .foregroundStyle(green.opacity(0.7))
                    )
            }
            .buttonStyle(TactilePressStyle())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(BHXTheme.cardBackground(for: colorScheme))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.04), radius: 8, y: 3)
        )
    }

    // MARK: - Bàn Phím Số Tactile

    private func keypad(keyHeight: CGFloat) -> some View {
        let rows: [[String]] = [
            ["1", "2", "3"],
            ["4", "5", "6"],
            ["7", "8", "9"],
            ["C", "0", "BACK"]
        ]

        return VStack(spacing: 9) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 9) {
                    ForEach(row, id: \.self) { key in
                        keypadButton(for: key, height: keyHeight)
                    }
                }
            }
        }
    }

    private func keypadButton(for key: String, height: CGFloat) -> some View {
        Button {
            vm.handleKey(
                key,
                autoResetSeconds: settings.autoReset.rawValue,
                soundEnabled: settings.soundEnabled
            )
        } label: {
            Group {
                if key == "BACK" {
                    Image(systemName: "delete.left.fill")
                        .font(.system(size: 24, weight: .bold))
                } else {
                    Text(key)
                        .font(.system(size: 30, weight: .black, design: .rounded))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(keyBackground(for: key))
            .foregroundStyle(keyForeground(for: key))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(key == "C" || key == "BACK" ? Color.clear : BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
            )
            .shadow(color: keyShadow(for: key), radius: 2, y: 3)
        }
        .buttonStyle(TactilePressStyle())
    }

    private func keyBackground(for key: String) -> Color {
        if key == "C" { return BHXTheme.amber }
        if key == "BACK" { return Color(red: 0.37, green: 0.41, blue: 0.46) }
        return BHXTheme.cardBackground(for: colorScheme)
    }

    private func keyForeground(for key: String) -> Color {
        if key == "C" { return Color(red: 0.12, green: 0.09, blue: 0.0) }
        if key == "BACK" { return .white }
        return .primary
    }

    private func keyShadow(for key: String) -> Color {
        if key == "C" { return BHXTheme.orange.opacity(0.32) }
        if key == "BACK" { return Color.black.opacity(0.25) }
        return Color.black.opacity(colorScheme == .dark ? 0.35 : 0.09)
    }
}

// MARK: - Modal Quản Lý Mức Giảm Giá

struct DiscountManagerSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let onToast: (String) -> Void
    @State private var inputRate: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    TextField("Nhập số % (1–99)", text: $inputRate)
                        .keyboardType(.numberPad)
                        .font(.system(size: 17, weight: .bold))
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 12)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button("Thêm") {
                        addRate()
                    }
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(BHXTheme.green)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                        ForEach(settings.discountRates, id: \.self) { rate in
                            HStack(spacing: 6) {
                                Text("\(rate)%")
                                    .font(.system(size: 15, weight: .heavy))
                                Button {
                                    if let err = settings.removeDiscountRate(rate) {
                                        onToast(err)
                                    } else {
                                        onToast("Đã xóa mức \(rate)%")
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(BHXTheme.red)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }

                Spacer()

                Button {
                    settings.resetDefaultDiscounts()
                    onToast("Đã khôi phục mức giảm mặc định")
                } label: {
                    Text("Khôi phục mặc định")
                        .font(.system(size: 14.5, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(.secondarySystemBackground))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(20)
            .navigationTitle("Quản lý mức giảm (%)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }

    private func addRate() {
        guard let rate = Int(inputRate.trimmingCharacters(in: .whitespaces)) else {
            onToast("Vui lòng nhập số % hợp lệ")
            return
        }
        if let err = settings.addDiscountRate(rate) {
            onToast(err)
        } else {
            inputRate = ""
            onToast("Đã thêm mức giảm \(rate)%")
        }
    }
}

struct TactilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .offset(y: configuration.isPressed ? 1.5 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
