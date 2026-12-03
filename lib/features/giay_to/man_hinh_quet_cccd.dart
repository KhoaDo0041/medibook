import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/app_theme.dart';
import 'giay_to.dart';

/// Quét mã QR ở mặt trước CCCD gắn chip. Trả về [ThongTinCccd] khi đọc được.
/// Có thêm 2 cách dự phòng: chọn ảnh chụp sẵn mã QR, hoặc dán chuỗi QR (dùng khi test trên máy ảo).
class ManHinhQuetCccd extends StatefulWidget {
  const ManHinhQuetCccd({super.key});

  @override
  State<ManHinhQuetCccd> createState() => _ManHinhQuetCccdState();
}

class _ManHinhQuetCccdState extends State<ManHinhQuetCccd> {
  final _may = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _daXong = false;
  String? _canhBao;

  @override
  void dispose() {
    _may.dispose();
    super.dispose();
  }

  void _xuLy(String? raw) {
    if (_daXong || raw == null) return;
    final tt = ThongTinCccd.doc(raw);
    if (tt == null) {
      setState(() => _canhBao = 'Mã QR này không phải mã trên căn cước. Hãy quét mã ở mặt trước CCCD.');
      return;
    }
    _daXong = true;
    HapticFeedback.mediumImpact();
    Navigator.pop(context, tt);
  }

  Future<void> _chonAnh() async {
    final anh = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (anh == null) return;
    final kq = await _may.analyzeImage(anh.path);
    final raw = kq?.barcodes.isEmpty ?? true ? null : kq!.barcodes.first.rawValue;
    if (raw == null) {
      if (mounted) setState(() => _canhBao = 'Không tìm thấy mã QR trong ảnh. Hãy chụp gần và rõ hơn.');
      return;
    }
    _xuLy(raw);
  }

  Future<void> _danChuoi() async {
    final o = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dán nội dung mã QR'),
        content: TextField(
          controller: o,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: '079205012345||Họ Tên|01012005|Nam|Địa chỉ|15082021',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, o.text), child: const Text('Đọc')),
        ],
      ),
    );
    o.dispose();
    _xuLy(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Quét mã QR trên CCCD'),
        actions: [
          IconButton(
            tooltip: 'Bật/tắt đèn',
            onPressed: () => _may.toggleTorch(),
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _may,
            onDetect: (cap) => _xuLy(cap.barcodes.isEmpty ? null : cap.barcodes.first.rawValue),
            errorBuilder: (_, loi) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Không mở được camera (${loi.errorCode.name}).\n'
                  'Bạn có thể chọn ảnh có mã QR hoặc dán chuỗi QR bên dưới.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          // Khung ngắm
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.mauNhan, width: 3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _canhBao ?? 'Đưa mã QR ở góc trên bên phải mặt trước CCCD vào khung.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _canhBao == null ? Colors.white : const Color(0xFFFCA5A5),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        onPressed: _chonAnh,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Chọn ảnh'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white54),
                        ),
                        onPressed: _danChuoi,
                        icon: const Icon(Icons.content_paste_rounded),
                        label: const Text('Dán chuỗi QR'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
