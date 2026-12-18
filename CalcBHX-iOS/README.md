# CalcBHX — Ứng Dụng Native iOS (Swift + SwiftUI)

Ứng dụng **Máy Tính Siêu Tốc Bách Hóa Xanh** viết thuần **100% Native iOS** (`Swift`, `SwiftUI`, `AVFoundation`, `Vision`, `CoreImage Metal`, `UIKit Haptics`), không dùng WebView hay thư viện bên thứ 3.

## Tính năng nổi bật

1. **Tab GIÁ TEM**:
   - Nhập nhanh nhân `100` (`155` → `15.500 đ`), tính giảm giá số nguyên tuyệt đối, làm tròn chuẩn BHX (`≤200 → 0`, `≤500 → 500`, `>500 → 1.000`).
   - Lịch sử 8 phép tính gần nhất, quản lý thêm/xóa mức `%` lưu vĩnh viễn, chạm vào giá để copy, tự xóa số sau `1.0s / 1.5s / 2.0s / Tắt`, chế độ tập trung, giữ sáng màn hình (`isIdleTimerDisabled`).
2. **Tab TÍNH HSD**:
   - **Tính ngày HSD**: Chọn nhanh `Hôm nay` / `Hôm qua`, đơn vị `Ngày / Tháng / Năm`, preset `3/7/15/30 ngày`, `3/6/12 tháng`, tùy chọn tính luôn ngày SX & lịch thực tế / tháng 30 ngày.
   - **Kiểm tra cận Date**: Báo số ngày còn lại, cảnh báo cận date và thanh tiến độ `% HSD còn lại`.
3. **Tab QUÉT MÃ (Tối ưu tối đa phần cứng iPhone 13 trên iOS 17–27)**:
   - **Động cơ kép (Dual-Engine)**: Kết hợp `AVCaptureMetadataOutput` (nhanh tức thì cho mã rõ) + **Apple Vision Neural Engine (`VNDetectBarcodesRequest` Revision mới nhất)** + **CoreImage GPU Metal** xử lý mã mờ/nhòe/in nhiệt nhạt theo thời gian thực.
   - **Khử mờ đa tầng cho mã vạch mờ**: Cắt ROI 4K → Chuyển xám & tăng tương phản (`CIColorControls`) → Làm nét cạnh (`CIUnsharpMask`, `CISharpenLuminance`) → Luân phiên kéo sáng (`CIGammaAdjust`) + phóng đại `1.45×` (`CILanczosScaleTransform`) cho tem mờ nặng.
   - **Tối ưu quang học iPhone 13**: Quay **4K 2160p**, khóa lấy nét gần (`autoFocusRangeRestriction = .near`), tắt Smooth AutoFocus để bắt nét tức thì, **Zoom mặc định 1.5×** (điểm ngọt ~16–20cm tránh vượt khoảng cận nét của iPhone 13), chạm lấy nét, trượt **Nét tay**, nút **Chống chói (-0.75 EV)** cho bao bì bóng, **Đèn Flash 3 mức (35% / 70% / 100%)** tránh lóa sáng, và **Quét từ ảnh** trong Thư viện.
   - **Lưu lịch sử & Nút Copy Check Xanh Dương**: Tự động lưu vĩnh viễn danh sách mã đã quét (gom trùng kèm bộ đếm `×2, ×3`), mỗi mã có nút **Copy** — khi bấm Copy sẽ lập tức chuyển sang **dấu check xanh dương (`✓ Đã copy`)** kèm viền xanh dương nổi bật và lưu trạng thái lâu dài.

## Cách build & cài lên iPhone 13

1. Chép thư mục `CalcBHX-iOS` sang máy Mac có cài **Xcode**.
2. Mở file `CalcBHX.xcodeproj`.
3. Chọn target **CalcBHX** → tab **Signing & Capabilities** → chọn **Team** (Apple ID cá nhân hoặc Developer Account) và đổi **Bundle Identifier** nếu cần (VD: `com.tenban.CalcBHX`).
4. Cắm cáp **iPhone 13**, chọn thiết bị iPhone 13 ở thanh trên cùng và bấm **Run (`⌘R`)**.
5. Nếu dùng Apple ID miễn phí: trên iPhone vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** để tin cậy chứng chỉ ứng dụng.
