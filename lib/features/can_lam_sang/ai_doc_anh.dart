import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../../core/app_theme.dart';
import '../tro_ly_ai/cau_hinh_ai.dart';
import '../tro_ly_ai/may_chu_ai.dart';

/// AI thứ hai của MediBook: MedGemma 1.5 4B (Google, huấn luyện trên ảnh y khoa) chạy bằng Ollama
/// trên cùng laptop với Qwen3-VL. Chỉ dành cho BÁC SĨ: đọc sơ bộ ảnh kết quả cận lâm sàng
/// (phim X-quang, ảnh siêu âm, ảnh phiếu xét nghiệm…) và đưa ra GỢI Ý THAM KHẢO.
/// Bác sĩ là người kết luận; ảnh gửi thẳng từ điện thoại tới laptop, không lưu lên máy chủ.
class AiDocAnh {
  AiDocAnh._();

  static const String model = CauHinhAi.modelDocAnh;
  static const _numCtx = 2048;

  /// Câu dặn AI. Khi có ảnh thì KHÔNG gửi kèm kết quả chữ của phòng xét nghiệm: model sẽ chép lại
  /// kết quả đó thay vì tự nhìn ảnh, và gợi ý không còn là ý kiến độc lập để bác sĩ đối chiếu.
  static String _loiNhac(String tenDichVu, String? ketQuaChu, {required bool coAnh}) => '''
Bạn hỗ trợ bác sĩ Việt Nam đọc sơ bộ kết quả cận lâm sàng. Dịch vụ: "$tenDichVu".
${coAnh ? 'Hãy nhìn ảnh đính kèm và chỉ nêu những gì thật sự thấy trong ảnh.' : 'Kết quả của phòng xét nghiệm: "${ketQuaChu!.trim()}". Chỉ dựa vào kết quả này.'}
Viết hoàn toàn bằng tiếng Việt, câu ngắn, không dùng ký hiệu định dạng. Điền các mục:
- mo_ta: ${coAnh ? 'một câu cho biết đây là ảnh gì, vùng nào, chất lượng ảnh.' : 'một câu tóm tắt kết quả.'}
- diem_chu_y: tối đa 3 ý, ${coAnh ? 'dấu hiệu nghi bất thường' : 'chỉ số nằm ngoài khoảng tham chiếu, kèm khoảng tham chiếu'}; không có thì để danh sách rỗng.
- goi_y: tối đa 2 ý, việc bác sĩ nên kiểm tra hoặc đối chiếu thêm.
Không kết luận chẩn đoán, không kê thuốc.${coAnh ? ' Nếu không phải ảnh y khoa thì ghi điều đó ở mo_ta và để hai mục kia rỗng.' : ''}''';

  static const _danhSach = {
    'type': 'array',
    'items': {'type': 'string'},
    'maxItems': 3,
  };
  static const _khuon = {
    'type': 'object',
    'properties': {
      'mo_ta': {'type': 'string'},
      'diem_chu_y': _danhSach,
      'goi_y': _danhSach,
    },
    'required': ['mo_ta', 'diem_chu_y', 'goi_y'],
  };

  /// Gửi ảnh cho MedGemma. Lỗi thì ném [LoiAiDocAnh] với câu báo đúng nguyên nhân.
  /// [anh] = null: chỉ đọc kết quả dạng chữ ([ketQuaChu]), không cần ảnh.
  static Future<GoiYDocKetQua> doc(
    Uint8List? anh, {
    required String tenDichVu,
    String? ketQuaChu,
  }) async {
    final http.Response res;
    try {
      // Máy 4 GB VRAM: Ollama (OLLAMA_MAX_LOADED_MODELS=1) tự đẩy Qwen ra để nạp MedGemma
      await MayChuAi.nap(model, numCtx: _numCtx);
      res = await http
          .post(
            Uri.parse('${CauHinhAi.mayChu}/api/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'stream': false,
              'format': _khuon,
              'keep_alive': '10m',
              'options': {'temperature': 0.2, 'num_ctx': _numCtx, 'num_predict': 600},
              'messages': [
                {
                  'role': 'user',
                  'content': _loiNhac(tenDichVu, ketQuaChu, coAnh: anh != null),
                  if (anh != null) 'images': [base64Encode(anh)],
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 180));
    } on TimeoutException {
      throw const LoiAiDocAnh(
        'AI phản hồi quá lâu. Hãy cắm sạc laptop, tắt bớt ứng dụng nặng rồi thử lại.',
      );
    } on ThieuModelAi {
      throw const LoiAiDocAnh(
        'Máy chủ AI chưa có model đọc ảnh. Trên laptop chạy: ollama pull $model',
      );
    } catch (_) {
      throw LoiAiDocAnh('Không kết nối được máy chủ AI ${CauHinhAi.mayChu}. '
          'Kiểm tra laptop đã bật Ollama và cùng mạng với điện thoại.');
    }

    if (res.statusCode == 404) {
      throw const LoiAiDocAnh(
        'Máy chủ AI chưa có model đọc ảnh. Trên laptop chạy: ollama pull $model',
      );
    }
    if (res.statusCode != 200) {
      throw LoiAiDocAnh('Máy chủ AI báo lỗi ${res.statusCode}. '
          'Có thể laptop không đủ bộ nhớ, hãy tắt bớt ứng dụng rồi thử lại.');
    }
    final noiDung =
        ((jsonDecode(utf8.decode(res.bodyBytes)) as Map)['message']?['content'] as String?)
            ?.trim() ??
        '';
    final kq = GoiYDocKetQua.doc(noiDung);
    if (kq == null) throw const LoiAiDocAnh('AI không trả lời. Hãy thử lại.');
    return kq;
  }
}

/// Gợi ý của AI, chia sẵn thành ba mục để hiển thị gọn.
class GoiYDocKetQua {
  final String moTa;
  final List<String> diemChuY;
  final List<String> goiY;

  const GoiYDocKetQua({required this.moTa, this.diemChuY = const [], this.goiY = const []});

  /// Đọc câu trả lời của model. Thường là JSON đúng khuôn; nếu model trả chữ tự do hoặc JSON bị
  /// cắt giữa chừng thì hiện phần chữ đã lọc ký hiệu. Trả về null nếu không có nội dung.
  static GoiYDocKetQua? doc(String tho) {
    try {
      final j = jsonDecode(tho) as Map<String, dynamic>;
      List<String> ds(String k) => [
        for (final x in (j[k] as List? ?? const []))
          if (_sach('$x') case final y when y.isNotEmpty) y,
      ];
      final kq = GoiYDocKetQua(
        moTa: _sach('${j['mo_ta'] ?? ''}'),
        diemChuY: ds('diem_chu_y'),
        goiY: ds('goi_y'),
      );
      return kq.moTa.isEmpty && kq.diemChuY.isEmpty && kq.goiY.isEmpty ? null : kq;
    } catch (_) {
      final chu = _sach(tho.replaceAll(RegExp(r'["{}\[\]]|mo_ta|diem_chu_y|goi_y'), ' '));
      return chu.replaceAll(RegExp(r'[\s:,]'), '').isEmpty ? null : GoiYDocKetQua(moTa: chu);
    }
  }

  /// Bỏ thẻ nội bộ của model (`<start_of_image>`…), dấu markdown và gạch đầu dòng.
  static String _sach(String s) => s
      .replaceAll(RegExp(r'<[a-z_/|]+>'), ' ')
      .replaceAll(RegExp(r'[*#`]+'), '')
      .replaceAll(RegExp(r'^\s*[-•]\s*', multiLine: true), '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\s*\n\s*'), '\n')
      .trim();

  /// Bản chữ để sao chép.
  String get vanBan => [
    'Mô tả: $moTa',
    'Điểm đáng chú ý: ${diemChuY.isEmpty ? 'không thấy bất thường rõ' : diemChuY.join('; ')}',
    if (goiY.isNotEmpty) 'Gợi ý: ${goiY.join('; ')}',
    '(AI gợi ý, chỉ để tham khảo)',
  ].join('\n');
}

class LoiAiDocAnh implements Exception {
  final String thongBao;
  const LoiAiDocAnh(this.thongBao);
  @override
  String toString() => thongBao;
}

/// Nút nhỏ đặt dưới một kết quả cận lâm sàng: mở bảng chọn ảnh → AI đọc → hiện gợi ý.
/// Không hiện trên web (trang https không gọi được Ollama http trong mạng nội bộ).
class NutAiDocAnh extends StatelessWidget {
  final String tenDichVu;
  final String? ketQuaChu;

  const NutAiDocAnh({super.key, required this.tenDichVu, this.ketQuaChu});

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: AppTheme.mauNhan,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 36),
        ),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => _BangDocAnh(tenDichVu: tenDichVu, ketQuaChu: ketQuaChu),
        ),
        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
        label: const Text('AI gợi ý đọc kết quả'),
      ),
    );
  }
}

class _BangDocAnh extends StatefulWidget {
  final String tenDichVu;
  final String? ketQuaChu;

  const _BangDocAnh({required this.tenDichVu, this.ketQuaChu});

  @override
  State<_BangDocAnh> createState() => _BangDocAnhState();
}

class _BangDocAnhState extends State<_BangDocAnh> {
  Uint8List? _anh;
  bool _dangDoc = false;
  GoiYDocKetQua? _ketQua;
  bool _daChep = false;
  String? _loi;

  Future<void> _chon(ImageSource nguon) async {
    final f = await ImagePicker().pickImage(source: nguon, maxWidth: 1024, imageQuality: 85);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (!mounted) return;
    setState(() {
      _anh = b;
      _ketQua = null;
      _loi = null;
    });
  }

  bool get _coChu => (widget.ketQuaChu ?? '').trim().isNotEmpty;

  /// Có ảnh → đọc ảnh (kèm kết quả chữ làm ngữ cảnh); không có ảnh → chỉ đọc kết quả chữ.
  Future<void> _doc() async {
    final anh = _anh;
    if ((anh == null && !_coChu) || _dangDoc) return;
    setState(() {
      _dangDoc = true;
      _daChep = false;
      _loi = null;
      _ketQua = null;
    });
    try {
      final kq = await AiDocAnh.doc(anh, tenDichVu: widget.tenDichVu, ketQuaChu: widget.ketQuaChu);
      if (mounted) setState(() => _ketQua = kq);
    } on LoiAiDocAnh catch (e) {
      if (mounted) setState(() => _loi = e.thongBao);
    } finally {
      if (mounted) setState(() => _dangDoc = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    final anh = _anh;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'AI gợi ý đọc kết quả',
                style: chu.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                '${widget.tenDichVu} · MedGemma',
                style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
              ),
              if (_coChu) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.mauNen,
                    borderRadius: BorderRadius.circular(AppTheme.boGoc),
                  ),
                  child: Text('Kết quả: ${widget.ketQuaChu!.trim()}', style: chu.bodyMedium),
                ),
              ],
              const SizedBox(height: 12),
              if (anh != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.boGoc),
                  child: Image.memory(anh, height: _ketQua == null ? 220 : 130, fit: BoxFit.contain),
                )
              else if (_ketQua == null)
                Container(
                  height: 120,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.mauNen,
                    borderRadius: BorderRadius.circular(AppTheme.boGoc),
                  ),
                  child: Text(
                    _coChu
                        ? 'Có thể thêm ảnh phim / phiếu xét nghiệm,\nhoặc để AI đọc riêng kết quả ở trên'
                        : 'Chọn ảnh phim X-quang, siêu âm hoặc phiếu xét nghiệm',
                    style: chu.bodyMedium?.copyWith(color: AppTheme.mauChuNhat),
                    textAlign: TextAlign.center,
                  ),
                ),
              // Có kết quả rồi thì cất các nút chọn ảnh cho gọn
              if (_ketQua == null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _dangDoc ? null : () => _chon(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Thư viện'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _dangDoc ? null : () => _chon(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Chụp ảnh'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.mauNhan),
                  onPressed: (anh == null && !_coChu) || _dangDoc ? null : _doc,
                  icon: _dangDoc
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.auto_awesome_rounded),
                  label: Text(
                    _dangDoc
                        ? 'AI đang đọc…'
                        : anh != null
                        ? 'Phân tích ảnh'
                        : 'Phân tích kết quả (không cần ảnh)',
                  ),
                ),
              ],
              if (_dangDoc)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ValueListenableBuilder(
                    valueListenable: MayChuAi.dangNap,
                    builder: (_, dangNap, _) => Text(
                      dangNap
                          ? 'Đang nạp MedGemma trên máy chủ, lần đầu có thể mất vài phút…'
                          : 'Thường mất khoảng 1 phút.',
                      style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              if (_loi != null)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(AppTheme.boGoc),
                  ),
                  child: Text(_loi!, style: const TextStyle(color: Color(0xFFB91C1C))),
                ),
              if (_ketQua case final kq?) ...[
                const SizedBox(height: 14),
                Text(kq.moTa, style: chu.bodyMedium?.copyWith(height: 1.4)),
                _Muc(
                  icon: kq.diemChuY.isEmpty
                      ? Icons.check_circle_outline_rounded
                      : Icons.error_outline_rounded,
                  mau: kq.diemChuY.isEmpty ? const Color(0xFF15803D) : AppTheme.mauNhan,
                  ten: 'Điểm đáng chú ý',
                  y: kq.diemChuY.isEmpty ? const ['Không thấy bất thường rõ'] : kq.diemChuY,
                ),
                if (kq.goiY.isNotEmpty)
                  _Muc(
                    icon: Icons.lightbulb_outline_rounded,
                    mau: AppTheme.mauChinhDam,
                    ten: 'Nên kiểm tra thêm',
                    y: kq.goiY,
                  ),
                const SizedBox(height: 14),
                Text(
                  'AI gợi ý để tham khảo, bác sĩ là người kết luận.',
                  style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                ),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _ketQua = null;
                        _anh = null;
                      }),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Đọc ảnh khác'),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: kq.vanBan));
                        setState(() => _daChep = true);
                      },
                      icon: Icon(_daChep ? Icons.check_rounded : Icons.copy_rounded, size: 18),
                      label: Text(_daChep ? 'Đã sao chép' : 'Sao chép'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Một mục trong gợi ý: tiêu đề có biểu tượng và các ý gạch đầu dòng.
class _Muc extends StatelessWidget {
  final IconData icon;
  final Color mau;
  final String ten;
  final List<String> y;

  const _Muc({required this.icon, required this.mau, required this.ten, required this.y});

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: mau),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ten, style: chu.titleSmall?.copyWith(color: mau, fontWeight: FontWeight.w800)),
                for (final d in y)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      y.length > 1 ? '• $d' : d,
                      style: chu.bodyMedium?.copyWith(height: 1.35),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
