import SwiftUI

private enum HSDMode: String, CaseIterable, Identifiable {
    case calc = "Tính ngày HSD"
    case check = "Kiểm tra cận Date"

    var id: String { rawValue }
}

struct HSDCalculatorView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    @State private var mode: HSDMode = .calc

    // Mode 1: Tính HSD từ NSX
    @State private var nsxDate: Date = Date()
    @State private var durationText: String = ""
    @State private var selectedUnit: HSDUnit = .day
    @State private var includeManufactureDay: Bool = true
    @State private var useRealCalendar: Bool = true

    // Mode 2: Kiểm tra cận Date
    @State private var checkHSDDate: Date = Calendar.current.date(byAdding: .day, value: 10, to: Date()) ?? Date()
    @State private var useCheckNSX: Bool = false
    @State private var checkNSXDate: Date = Calendar.current.date(byAdding: .day, value: -20, to: Date()) ?? Date()

    @FocusState private var isDurationFocused: Bool

    private var green: Color { BHXTheme.primaryGreen(for: colorScheme) }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Sub-tab chuyển chế độ
                HStack(spacing: 4) {
                    ForEach(HSDMode.allCases) { item in
                        let active = mode == item
                        Button {
                            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                mode = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 13, weight: .heavy))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(active ? BHXTheme.cardBackground(for: colorScheme) : Color.clear)
                                )
                                .foregroundStyle(active ? green : Color.secondary)
                        }
                    }
                }
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                )

                if mode == .calc {
                    calcExpiryContent
                } else {
                    checkNearDateContent
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Mode 1: Tính Ngày Hết Hạn

    private var calcExpiryContent: some View {
        let durationVal = Int(durationText.trimmingCharacters(in: .whitespaces)) ?? 0
        let calcResult = HSDCalculatorEngine.calculateExpiry(
            nsx: nsxDate,
            duration: durationVal,
            unit: selectedUnit,
            includeManufactureDay: includeManufactureDay,
            useRealCalendar: useRealCalendar
        )

        return VStack(spacing: 12) {
            // Thẻ kết quả
            VStack(spacing: 10) {
                Text("NGÀY HẾT HẠN")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)

                Text(calcResult?.formattedExpiry ?? "--/--/----")
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(green)

                if let res = calcResult {
                    statusPill(text: res.statusText, tone: res.statusTone)
                }

                VStack(spacing: 8) {
                    detailRow("Ngày SX", value: calcResult?.formattedNSX ?? HSDCalculatorEngine.formatDate(nsxDate))
                    Divider().opacity(0.5)
                    detailRow("Thời hạn", value: calcResult?.durationText ?? "...")
                }
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(BHXTheme.subtleBackground(for: colorScheme))
                )
            }
            .padding(18)
            .background(cardSurface)

            // Form nhập liệu
            VStack(alignment: .leading, spacing: 15) {
                // Ngày SX + nút chọn nhanh
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Ngày sản xuất")
                            .font(.system(size: 14, weight: .heavy))
                        Spacer()
                        HStack(spacing: 6) {
                            quickChip("Hôm qua") {
                                nsxDate = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                            }
                            quickChip("Hôm nay") {
                                nsxDate = Date()
                            }
                        }
                    }

                    DatePicker("", selection: $nsxDate, displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "vi_VN"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(BHXTheme.subtleBackground(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                // Thời hạn + đơn vị
                VStack(alignment: .leading, spacing: 8) {
                    Text("Thời hạn sử dụng")
                        .font(.system(size: 14, weight: .heavy))

                    HStack(spacing: 8) {
                        TextField("Ví dụ: 30", text: $durationText)
                            .keyboardType(.numberPad)
                            .focused($isDurationFocused)
                            .font(.system(size: 17, weight: .bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(BHXTheme.subtleBackground(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        HStack(spacing: 2) {
                            ForEach(HSDUnit.allCases) { unit in
                                let active = selectedUnit == unit
                                Button {
                                    FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                                    selectedUnit = unit
                                } label: {
                                    Text(unit.rawValue)
                                        .font(.system(size: 13, weight: .heavy))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(active ? green : Color.clear)
                                        )
                                        .foregroundStyle(active ? Color.white : Color.secondary)
                                }
                            }
                        }
                        .padding(3)
                        .background(BHXTheme.subtleBackground(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // Preset chọn nhanh
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 6)], spacing: 6) {
                        ForEach(HSDPreset.all) { preset in
                            let isMatched = durationVal == preset.value && selectedUnit == preset.unit
                            Button {
                                FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
                                durationText = "\(preset.value)"
                                selectedUnit = preset.unit
                                isDurationFocused = false
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 12.5, weight: .heavy))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(isMatched ? green : green.opacity(0.13))
                                    )
                                    .foregroundStyle(isMatched ? Color.white : green)
                            }
                        }
                    }
                }

                // 2 tùy chọn tính ngày
                VStack(spacing: 10) {
                    Toggle(isOn: $includeManufactureDay) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tính luôn ngày sản xuất")
                                .font(.system(size: 13.5, weight: .heavy))
                            Text("Ngày SX được tính là ngày thứ 1")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(green)
                    .padding(12)
                    .background(BHXTheme.subtleBackground(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                    Toggle(isOn: $useRealCalendar) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tính lịch thực tế (có 31, 29)")
                                .font(.system(size: 13.5, weight: .heavy))
                            Text("Tắt: mọi tháng đều tính là 30 ngày")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(green)
                    .padding(12)
                    .background(BHXTheme.subtleBackground(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
            }
            .padding(18)
            .background(cardSurface)
        }
    }

    // MARK: - Mode 2: Kiểm Tra Cận Date & % HSD

    private var checkNearDateContent: some View {
        let check = HSDCalculatorEngine.evaluateNearDate(
            hsd: checkHSDDate,
            nsx: useCheckNSX ? checkNSXDate : nil
        )

        return VStack(spacing: 12) {
            VStack(spacing: 10) {
                Text("THỜI GIAN CÒN LẠI")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)

                Text(check.mainText)
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(toneColor(check.statusTone))

                statusPill(text: check.statusText, tone: check.statusTone)

                if let pct = check.remainingPercent {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("% HSD còn lại")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(pct)%")
                                .font(.system(size: 14, weight: .black))
                                .foregroundStyle(percentBarColor(pct))
                        }

                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(BHXTheme.subtleBackground(for: colorScheme))
                                Capsule()
                                    .fill(percentBarColor(pct))
                                    .frame(width: barGeo.size.width * CGFloat(pct) / 100.0)
                                    .animation(.easeInOut(duration: 0.25), value: pct)
                            }
                        }
                        .frame(height: 10)
                    }
                    .padding(.vertical, 4)
                }

                VStack(spacing: 8) {
                    detailRow("Ngày hết hạn", value: check.formattedHSD)
                    Divider().opacity(0.5)
                    detailRow("Tổng thời hạn", value: check.totalDaysText)
                    Divider().opacity(0.5)
                    detailRow("Đã trôi qua", value: check.usedDaysText)
                }
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(BHXTheme.subtleBackground(for: colorScheme))
                )
            }
            .padding(18)
            .background(cardSurface)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ngày hết hạn (HSD trên bao bì)")
                        .font(.system(size: 14, weight: .heavy))

                    DatePicker("", selection: $checkHSDDate, displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "vi_VN"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(BHXTheme.subtleBackground(for: colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Toggle(isOn: $useCheckNSX) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nhập thêm Ngày SX để tính % HSD")
                            .font(.system(size: 13.5, weight: .heavy))
                        Text("Xem ngay còn bao nhiêu % hạn sử dụng")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(green)
                .padding(12)
                .background(BHXTheme.subtleBackground(for: colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                if useCheckNSX {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ngày sản xuất (NSX)")
                            .font(.system(size: 14, weight: .heavy))

                        DatePicker("", selection: $checkNSXDate, displayedComponents: .date)
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .environment(\.locale, Locale(identifier: "vi_VN"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(BHXTheme.subtleBackground(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            .padding(18)
            .background(cardSurface)
        }
    }

    // MARK: - Helpers

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(BHXTheme.cardBackground(for: colorScheme))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(BHXTheme.borderColor(for: colorScheme), lineWidth: 1)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.05), radius: 10, y: 4)
    }

    private func detailRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.heavy)
                .multilineTextAlignment(.trailing)
        }
        .font(.system(size: 14, weight: .semibold))
    }

    private func quickChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            FeedbackManager.shared.tapHaptic(enabled: settings.soundEnabled)
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(green)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(green.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func statusPill(text: String, tone: HSDStatusTone) -> some View {
        let color = toneColor(tone)
        return Text(text)
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(color.opacity(0.14))
            .clipShape(Capsule())
    }

    private func toneColor(_ tone: HSDStatusTone) -> Color {
        switch tone {
        case .safe: return green
        case .warning: return BHXTheme.orange
        case .danger: return BHXTheme.red
        }
    }

    private func percentBarColor(_ pct: Int) -> Color {
        if pct < 20 { return BHXTheme.red }
        if pct <= 50 { return BHXTheme.orange }
        return green
    }
}
