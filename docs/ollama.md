# Cài đặt máy chủ AI cục bộ (Ollama + Qwen3-VL)

AI chạy trên một máy tính (laptop) trong **cùng mạng wifi / hotspot** với điện thoại. Điện thoại gửi câu hỏi tới máy này
qua cổng `11434`. Không cần khoá API, dữ liệu sức khoẻ không rời khỏi mạng nội bộ.

**Cấu hình khuyến nghị:** GPU NVIDIA ~4 GB VRAM trở lên (đã chạy tốt trên Quadro P1000 4 GB), RAM 16 GB.
Không có GPU vẫn chạy được bằng CPU nhưng chậm hơn (mỗi câu trả lời ~30–60 giây).

## Bước 1 — Cài Ollama và tải model

Tải Ollama tại https://ollama.com/download (Windows: chạy `irm https://ollama.com/install.ps1 | iex` trong PowerShell).
Khi mở lần đầu, chọn **"No thanks, I'll use Ollama locally"** (không dùng bản cloud).

```powershell
ollama pull qwen3-vl:4b-instruct      # ~3,3 GB, đọc được cả chữ và ảnh
ollama run qwen3-vl:4b-instruct       # thử chat, gõ /bye để thoát
```

> Dùng bản **`-instruct`**. Bản `qwen3-vl:4b` mặc định là bản "Thinking", suy luận dài trước khi trả lời nên rất chậm.
> Không dùng các bản có đuôi `-cloud` (chạy trên máy chủ của Ollama, không phải cục bộ).

Tuỳ chọn — lưu model sang ổ khác: `setx OLLAMA_MODELS "D:\ollama_models"` rồi khởi động lại Ollama.

## Bước 2 — Cho phép điện thoại kết nối tới Ollama

Mặc định Ollama chỉ nhận kết nối từ chính máy đó.

**Windows**

```powershell
# PowerShell thường
setx OLLAMA_HOST "0.0.0.0"
```
Thoát Ollama (chuột phải biểu tượng con lạc đà ở khay hệ thống → **Quit Ollama**) rồi mở lại.

```powershell
# PowerShell chạy bằng quyền Administrator: mở cổng 11434 cho mạng riêng
New-NetFirewallRule -DisplayName "Ollama MediBook" -Direction Inbound -Protocol TCP -LocalPort 11434 -Action Allow -Profile Private,Domain
```
Đặt mạng wifi đang dùng là **Private**: Settings → Network & internet → Wi-Fi → (tên mạng) → Network profile type: Private.

**macOS / Linux**

```bash
# macOS
launchctl setenv OLLAMA_HOST "0.0.0.0"     # rồi mở lại app Ollama
# Linux (systemd)
sudo systemctl edit ollama                  # thêm: [Service]  Environment="OLLAMA_HOST=0.0.0.0"
sudo systemctl restart ollama
```

## Bước 3 — Lấy IP của máy và kiểm tra

```powershell
ipconfig        # Windows: lấy "IPv4 Address" của Wi-Fi, VD 192.168.1.5
```
Trên điện thoại (cùng wifi), mở trình duyệt vào `http://<IP>:11434` → thấy **"Ollama is running"** là thông.

## Bước 4 — Nhập địa chỉ trong app

App bệnh nhân → tab **Trợ lý AI** → nút **🕘 Lịch sử** → **Máy chủ AI cục bộ** → nhập IP (VD `192.168.1.5`)
→ **Kiểm tra** → **Lưu**. Đổi mạng (VD dùng hotspot khi demo) thì chỉ cần sửa IP ở đây, không phải build lại app.

Địa chỉ và tên model mặc định nằm ở `lib/features/tro_ly_ai/cau_hinh_ai.dart`.

## Gỡ lỗi nhanh

| Hiện tượng | Cách xử lý |
|---|---|
| App báo "Máy chủ AI đang không kết nối được…" | Kiểm tra Ollama đang chạy, cùng wifi, IP đúng (IP có thể đổi sau khi khởi động lại máy) |
| Điện thoại mở `http://IP:11434` không được | Đã `setx OLLAMA_HOST` và **khởi động lại Ollama** chưa; tường lửa; mạng có để Private không |
| Wifi trường / quán cà phê không kết nối được | Nhiều mạng công cộng chặn các máy nói chuyện với nhau → dùng hotspot của điện thoại |
| `ollama list` trống sau khi đổi `OLLAMA_MODELS` | Model vẫn ở thư mục cũ: chép sang thư mục mới hoặc `ollama pull` lại |
| Câu trả lời đầu tiên rất lâu | Lần đầu phải nạp model vào GPU (~15–30 giây); app tự "khởi động" model khi mở tab Trợ lý AI |
