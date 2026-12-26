# MediBook — Đặt lịch khám bệnh trực tuyến tích hợp AI

Đồ án chuyên ngành · Đỗ Đăng Khoa (23DTHC3) · GVHD: Trịnh Đồng Thạch Trúc

Bệnh nhân đặt lịch khám qua app và theo dõi số thứ tự theo thời gian thực. Khi được chỉ định cận lâm sàng, app chỉ đường đi trong bệnh viện. Sau khám, bệnh nhân xem đơn thuốc, hoá đơn (đã trừ BHYT) và nhận nhắc uống thuốc. Bác sĩ dùng app hoặc web để gọi số, khám, chỉ định và kê đơn. **AI (Qwen3-VL chạy cục bộ bằng Ollama)** hỗ trợ ở cả 3 giai đoạn **trước – trong – sau khám**.

## Link online

| Thành phần | Link |
|---|---|
| Web API (Swagger) | https://medibook-tsv.onrender.com/swagger |
| Web bác sĩ | https://medibook-web.web.app |
| App Android (bệnh nhân + bác sĩ) | [Tải app-release.apk](https://github.com/KhoaDo0041/medibook/releases/download/v1.0/app-release.apk) · [Releases](https://github.com/KhoaDo0041/medibook/releases) |

> Render bản miễn phí sẽ "ngủ" khi không có truy cập. Lần gọi đầu tiên có thể mất khoảng 30–60 giây.
> Riêng AI chạy trên laptop trong mạng nội bộ nên không có bản online. Khi không kết nối được máy AI, app tự chuyển sang gợi ý theo từ khoá và xếp lịch thuốc theo luật.

## Công nghệ

| Phần | Công nghệ |
|---|---|
| Frontend | Flutter / Dart: app Android cho bệnh nhân và bác sĩ, Flutter Web cho bác sĩ (Firebase Hosting) |
| Backend | ASP.NET Core Web API (.NET 10), Docker, deploy trên Render |
| Cơ sở dữ liệu | PostgreSQL trên Supabase: Row Level Security, Auth (đăng nhập / OTP), Realtime (hàng chờ) |
| AI | Qwen3-VL 4B instruct (tư vấn bệnh nhân) và MedGemma 1.5 4B (gợi ý đọc ảnh kết quả cho bác sĩ), cùng chạy bằng Ollama trên laptop |
| Khác | mobile_scanner (quét QR CCCD), flutter_local_notifications, flutter_tts, geolocator |

```
App Flutter ──HTTPS + token──▶ Web API (Render) ──SQL──▶ PostgreSQL (Supabase)
     │                                                        ▲
     ├── đăng nhập / OTP ─────────── Supabase Auth ───────────┘
     └── hỏi AI ──── mạng nội bộ ──▶ Ollama (laptop)
```

## Chức năng chính

**Bệnh nhân (app Android)**

- Đăng ký bằng email (mã OTP), đăng nhập, quên và đổi mật khẩu.
- Đăng nhập bằng CCCD: quét QR, xác nhận thông tin (chỉ đọc). Chưa có tài khoản thì chỉ cần nhập thêm email và mật khẩu; đã có thì nhập mật khẩu.
- **Trước khám:** trợ lý AI hỏi triệu chứng (bằng chữ hoặc ảnh), gợi ý chuyên khoa và cảnh báo cấp cứu. AI lập **phiếu tiền khám** gửi kèm lịch hẹn.
- Đặt lịch theo thứ tự bệnh viện → khoa → bác sĩ → ca khám, rồi nhận số thứ tự, phòng và tầng.
- **Hàng chờ trực tiếp:** khi tới lượt, điện thoại rung và đọc to số.
- **Cận lâm sàng:**
  - Bệnh nhân xem các chỉ định và thanh toán (mô phỏng, đã trừ BHYT).
  - **Thứ tự đi tối ưu:** khi có nhiều chỉ định, app sắp thứ tự các phòng để tổng quãng đường ngắn nhất (Held–Karp, khoảng cách lấy từ Dijkstra), mục cần nhịn ăn đi trước.
  - **Sơ đồ bệnh viện:** app vẽ hai tuyến đường (nhanh nhất theo Dijkstra và một đường khác), chỉ dẫn từng bước bằng giọng nói. Vị trí được ước lượng theo số bước chân, đi tới đâu đoạn đường đã vẽ ngắn dần tới đó.
  - Làm xong thì quay lại phòng khám và được gọi ưu tiên.
- **CCCD / BHYT:**
  - Quét mã QR trên CCCD để tự điền họ tên, ngày sinh và địa chỉ.
  - Nhập mã thẻ BHYT, app tự suy ra mức hưởng (80 / 95 / 100%).
- **Sau khám:**
  - Xem kết quả, đơn thuốc và lịch sử xét nghiệm.
  - Xem hoá đơn viện phí, rồi được chỉ đường tới nhà thuốc.
  - AI xếp lịch uống thuốc theo giờ sinh hoạt của bệnh nhân, sau đó app kiểm tra lại theo luật, gửi thông báo nhắc uống thuốc và nhắc tái khám.

**Bác sĩ (app + web)**

- Xem ca khám theo ngày, gọi số tiếp theo, tạm hoãn, hoàn tất. Màn hình tự cập nhật theo Realtime.
- Đọc phiếu tiền khám do AI lập và xem lịch sử khám, lịch sử xét nghiệm của bệnh nhân.
- Chỉ định cận lâm sàng, kê đơn thuốc mẫu và hẹn ngày tái khám.
- **AI gợi ý đọc ảnh kết quả** (trên app): MedGemma xem phim X-quang ngực theo từng vùng; Qwen3-VL chép số trên phiếu xét nghiệm, app tự so với khoảng tham chiếu và lọc chỉ số cao / thấp để bác sĩ tham khảo.

**Phân quyền:** RLS trên từng bảng. Mỗi request tới API đều chạy SQL dưới đúng người dùng trong token. Web chỉ cho bác sĩ đăng nhập. Các hàm quản trị chỉ chạy được trong SQL Editor.

## Cấu trúc thư mục

```
lib/                 Frontend Flutter
  core/              theme, gọi API, widget dùng chung
  features/          auth, benh_nhan, dat_lich, bac_si, web_bac_si, tro_ly_ai,
                     thuoc, can_lam_sang (sơ đồ + Dijkstra), giay_to (CCCD/BHYT), vien_phi
api/MediBook.Api/    Backend ASP.NET Core Web API + Dockerfile   (xem api/README.md)
supabase/            Script SQL: bảng, RLS, hàm, dữ liệu mẫu     (xem supabase/README.md)
test/                Unit test (sơ đồ / Dijkstra, đọc QR và đăng nhập CCCD, BHYT)
docs/ollama.md       Hướng dẫn cài máy chủ AI cục bộ
web/, firebase.json  Cấu hình Flutter Web + Firebase Hosting
```

## Cài đặt và chạy

**Yêu cầu:** Flutter 3.47 trở lên (Dart 3.13), .NET 10 SDK, một project Supabase. Muốn dùng AI thì cần thêm Ollama.

1. **Database:** mở Supabase → SQL Editor, chạy lần lượt các file trong `supabase/` theo bảng thứ tự ở [supabase/README.md](supabase/README.md). Các file đã kèm sẵn dữ liệu mẫu.
2. **Web API:**
   ```bash
   cd api/MediBook.Api
   dotnet user-secrets set DB_CONNECTION "<chuỗi kết nối Session pooler của Supabase>"
   dotnet run          # http://localhost:5260/swagger
   ```
   Biến môi trường và cách deploy Render xem ở [api/README.md](api/README.md).
3. **App:** sửa URL và khoá anon trong `lib/core/supabase_config.dart`, địa chỉ API trong `lib/core/api_config.dart`, rồi chạy:
   ```bash
   flutter pub get
   flutter run                          # app Android
   flutter run -d chrome                # web bác sĩ
   flutter test                         # chạy unit test
   ```
4. **Build và deploy:**
   ```bash
   flutter build apk --release                                        # APK (bệnh nhân + bác sĩ)
   flutter build web --release && firebase deploy --only hosting      # web bác sĩ
   ```
5. **AI (tuỳ chọn):** `ollama pull qwen3-vl:4b-instruct`. Sau đó vào app: Trợ lý AI → Lịch sử → Máy chủ AI cục bộ, nhập IP laptop. Chi tiết ở [docs/ollama.md](docs/ollama.md).

## Dữ liệu mẫu và tài khoản thử nghiệm

- Có sẵn 4 bệnh viện thật ở TP.HCM, kèm khoa, bác sĩ và ca khám đến hết **31/12/2026**.
- Có sẵn 10 dịch vụ cận lâm sàng (với kết quả mẫu), sơ đồ bệnh viện 2 toà nhà, 4 tầng và thuốc mẫu Thuốc A–E có đơn giá.
- Để thử tính năng CCCD, dùng QR mẫu với **dữ liệu giả**: `079205099999||Nguyễn Văn Mẫu|01012005|Nam|1 Đường Mẫu, Q.1, TP.HCM|15082021`. Có thể dán chuỗi này bằng nút "Dán chuỗi QR".
- Mã thẻ BHYT mẫu: `DN4797912345678`, mức hưởng 80%.

| Vai trò | Tài khoản | Mật khẩu |
|---|---|---|
| Bác sĩ (app + web) | `bacsi1@medibook.test` … `bacsiN@medibook.test` | Gửi kèm bài nộp |
| Bệnh nhân | Tài khoản demo gửi kèm bài nộp, hoặc tự đăng ký bằng email trong app | — |

Repo để public nên mật khẩu không ghi ở đây. Mật khẩu bác sĩ chỉ đặt trong SQL Editor.

## Bảo mật

- Repo không chứa khoá bí mật. Chuỗi kết nối DB chỉ nằm trong biến môi trường của Render. Khoá anon trong app thì được phép công khai vì quyền truy cập do RLS quyết định.
- Hội thoại AI và lịch uống thuốc chỉ lưu trên điện thoại. Phiếu tiền khám chỉ gửi đi khi bệnh nhân đồng ý.
- AI không chẩn đoán và không kê thuốc. AI chỉ gợi ý khoa, tóm tắt triệu chứng và xếp giờ uống thuốc theo đúng đơn của bác sĩ.
