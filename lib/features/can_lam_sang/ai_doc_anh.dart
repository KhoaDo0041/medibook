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
/// trên cùng laptop với Qwen3-VL. Chỉ dành cho BÁC SĨ, chỉ đưa GỢI Ý THAM KHẢO.
/// Ảnh gửi thẳng từ điện thoại tới laptop, không lưu lên máy chủ.
///
/// Chia việc theo thế mạnh (đã thử trên model thật):
/// - X-quang ngực: MedGemma nhìn phim tốt nhưng viết tiếng Việt y khoa rất kém. Vì vậy hỏi bằng
///   tiếng Anh, bắt trả lời bằng MÃ dấu hiệu + bên + vùng, rồi app đổi mã sang tiếng Việt.
/// - Ảnh phiếu xét nghiệm: dùng Qwen3-VL. MedGemma thu mọi ảnh về 896px nên phiếu chụp nghiêng, chữ
///   nhỏ là chép sai số; Qwen giữ độ phân giải ảnh nên chép đúng. AI chỉ chép bảng, còn so với
///   khoảng tham chiếu là việc của code.
/// - Kết quả dạng chữ: AI tóm tắt trực tiếp.
enum LoaiAnhKetQua {
  xQuangNguc,
  phieuXetNghiem,
  khongHoTro;

  /// Siêu âm, điện tim, nội soi… chưa kiểm chứng được độ tin cậy nên không cho AI đọc ảnh.
  static LoaiAnhKetQua cua(String tenDichVu) {
    final t = tenDichVu.toLowerCase();
    if (t.contains('x-quang') && t.contains('ngực')) return xQuangNguc;
    if (t.contains('xét nghiệm') || t.contains('phân tích nước tiểu')) return phieuXetNghiem;
    return khongHoTro;
  }
}

class AiDocAnh {
  AiDocAnh._();

  static const String model = CauHinhAi.modelDocAnh;
  static const _numCtx = 2048;

  /// Đọc kết quả. [anh] = null thì đọc kết quả dạng chữ [ketQuaChu].
  /// Lỗi thì ném [LoiAiDocAnh] với câu báo đúng nguyên nhân.
  static Future<GoiYDocKetQua> doc(
    Uint8List? anh, {
    required String tenDichVu,
    String? ketQuaChu,
  }) async {
    if (anh == null) {
      return _khongRong(
        GoiYDocKetQua.tuChu(await _hoi(_nhacChu(tenDichVu, ketQuaChu ?? ''), _khuonChu)),
      );
    }
    return switch (LoaiAnhKetQua.cua(tenDichVu)) {
      LoaiAnhKetQua.xQuangNguc => await _docXQuang(anh),
      LoaiAnhKetQua.phieuXetNghiem => _khongRong(
        GoiYDocKetQua.tuPhieu(
          await _hoi(_nhacPhieu, _khuonPhieu, anh: anh, toiDa: 1300, bangQwen: true),
        ),
      ),
      LoaiAnhKetQua.khongHoTro => throw const LoiAiDocAnh(
        'AI chỉ đọc được ảnh X-quang ngực và phiếu xét nghiệm.',
      ),
    };
  }

  /// Hỏi hai lượt. Nếu gộp chung, câu "đọc phim này" làm model tin luôn đó là phim: đưa nhầm phiếu
  /// xét nghiệm vào mà nó vẫn trả lời "phổi bình thường".
  static Future<GoiYDocKetQua> _docXQuang(Uint8List anh) async {
    final loai = await _hoi(_nhacLoaiAnh, _khuonLoaiAnh, anh: anh, toiDa: 80);
    if (!GoiYDocKetQua.laPhimNguc(loai)) return GoiYDocKetQua.khongPhaiPhim;
    return _khongRong(GoiYDocKetQua.tuXQuang(await _hoi(_nhacXQuang, _khuonXQuang, anh: anh)));
  }

  static GoiYDocKetQua _khongRong(GoiYDocKetQua? kq) =>
      kq ?? (throw const LoiAiDocAnh('AI không đọc được kết quả này. Hãy thử lại với ảnh rõ hơn.'));

  // ---------- câu lệnh và khuôn trả lời ----------

  static const _nhacLoaiAnh =
      'What is this image? "image_description": at most 10 words. '
      '"image_type": choose the best match.';

  static const _khuonLoaiAnh = {
    'type': 'object',
    'properties': {
      'image_description': {'type': 'string'},
      'image_type': {
        'type': 'string',
        'enum': ['chest_xray', 'xray_of_other_body_part', 'document_or_table', 'photo', 'other'],
      },
    },
    'required': ['image_description', 'image_type'],
  };

  static const _nhacXQuang = '''
You are assisting a radiologist. Look at this chest X-ray.
"report": the findings in 3 to 5 short sentences in English. Cover the right lung, the left lung, the pleura, the heart, the mediastinum and the bones. For every abnormality state its type, side (the patient's left/right) and zone.
"regions": the status of each region, consistent with your report.
"findings": only the abnormalities stated in your report, each listed once, using the patient's left/right. Use an empty list if the chest X-ray is normal.''';

  static const _tinhTrang = {
    'type': 'string',
    'enum': ['normal', 'abnormal', 'cannot_assess'],
  };

  static const _khuonXQuang = {
    'type': 'object',
    'properties': {
      'report': {'type': 'string'},
      'regions': {
        'type': 'object',
        'properties': {
          'right_lung': _tinhTrang,
          'left_lung': _tinhTrang,
          'pleura': _tinhTrang,
          'heart': _tinhTrang,
          'mediastinum': _tinhTrang,
          'bones': _tinhTrang,
        },
        'required': ['right_lung', 'left_lung', 'pleura', 'heart', 'mediastinum', 'bones'],
      },
      'findings': {
        'type': 'array',
        'maxItems': 3,
        'items': {
          'type': 'object',
          'properties': {
            'finding': {
              'type': 'string',
              'enum': [
                'consolidation',
                'opacity',
                'mass',
                'nodule',
                'cavity',
                'pleural_effusion',
                'pneumothorax',
                'atelectasis',
                'cardiomegaly',
                'pulmonary_edema',
                'interstitial_infiltrate',
                'hilar_enlargement',
                'fracture',
                'other',
              ],
            },
            'side': {
              'type': 'string',
              'enum': ['right', 'left', 'both', 'midline'],
            },
            'zone': {
              'type': 'string',
              'enum': ['upper', 'middle', 'lower', 'whole', 'not_applicable'],
            },
          },
          'required': ['finding', 'side', 'zone'],
        },
      },
    },
    'required': ['report', 'regions', 'findings'],
  };

  static const _nhacPhieu = '''
This image should be a laboratory report. Extract every row of the results table exactly as printed: n = test name, v = value, u = unit, r = reference range. Do not add rows that are not in the image and do not change any number. If there is no results table, return an empty list.''';

  static const _khuonPhieu = {
    'type': 'object',
    'properties': {
      'rows': {
        'type': 'array',
        'maxItems': 30,
        'items': {
          'type': 'object',
          'properties': {
            'n': {'type': 'string'},
            'v': {'type': 'string'},
            'u': {'type': 'string'},
            'r': {'type': 'string'},
          },
          'required': ['n', 'v', 'u', 'r'],
        },
      },
    },
    'required': ['rows'],
  };

  static String _nhacChu(String tenDichVu, String ketQuaChu) =>
      '''
Bạn hỗ trợ bác sĩ Việt Nam đọc sơ bộ kết quả cận lâm sàng. Dịch vụ: "$tenDichVu".
Kết quả của phòng thực hiện: "${ketQuaChu.replaceAll(RegExp(r'\s*\(Kết quả mẫu[^)]*\)'), '').trim()}". Chỉ dựa vào kết quả này.
Viết hoàn toàn bằng tiếng Việt, câu ngắn, không dùng ký hiệu định dạng. Điền các mục:
- mo_ta: một câu tóm tắt kết quả.
- diem_chu_y: tối đa 3 ý, chỉ ghi điểm BẤT THƯỜNG, không ghi mục bình thường; không có thì để danh sách rỗng.
- goi_y: tối đa 2 ý, việc bác sĩ nên kiểm tra hoặc đối chiếu thêm.
Không kết luận chẩn đoán, không kê thuốc.''';

  static const _danhSach = {
    'type': 'array',
    'items': {'type': 'string'},
    'maxItems': 3,
  };
  static const _khuonChu = {
    'type': 'object',
    'properties': {
      'mo_ta': {'type': 'string'},
      'diem_chu_y': _danhSach,
      'goi_y': _danhSach,
    },
    'required': ['mo_ta', 'diem_chu_y', 'goi_y'],
  };

  // ---------- gọi Ollama ----------

  static Future<String> _hoi(
    String nhac,
    Map<String, Object> khuon, {
    Uint8List? anh,
    int toiDa = 500,
    bool bangQwen = false,
  }) async {
    final model = bangQwen ? CauHinhAi.model : AiDocAnh.model;
    // Qwen phải dùng đúng cỡ ngữ cảnh của phần tư vấn, khác đi là Ollama nạp lại model
    final numCtx = bangQwen ? MayChuAi.numCtx : _numCtx;
    final http.Response res;
    try {
      // Máy 4 GB VRAM: Ollama (OLLAMA_MAX_LOADED_MODELS=1) tự đẩy Qwen ra để nạp MedGemma
      await MayChuAi.nap(model, numCtx: numCtx);
      res = await http
          .post(
            Uri.parse('${CauHinhAi.mayChu}/api/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'stream': false,
              'format': khuon,
              'keep_alive': bangQwen ? MayChuAi.giuModel : '10m',
              // temperature 0: cùng một ảnh thì lần nào cũng ra cùng kết quả
              'options': {'temperature': 0, 'num_ctx': numCtx, 'num_predict': toiDa},
              'messages': [
                {
                  'role': 'user',
                  'content': nhac,
                  if (anh != null) 'images': [base64Encode(anh)],
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 300));
    } on TimeoutException {
      throw const LoiAiDocAnh(
        'AI phản hồi quá lâu. Hãy cắm sạc laptop, tắt bớt ứng dụng nặng rồi thử lại.',
      );
    } on ThieuModelAi {
      throw LoiAiDocAnh('Máy chủ AI chưa có model đọc ảnh. Trên laptop chạy: ollama pull $model');
    } catch (_) {
      throw LoiAiDocAnh(
        'Không kết nối được máy chủ AI ${CauHinhAi.mayChu}. '
        'Kiểm tra laptop đã bật Ollama và cùng mạng với điện thoại.',
      );
    }
    if (res.statusCode != 200) {
      throw LoiAiDocAnh(
        'Máy chủ AI báo lỗi ${res.statusCode}. '
        'Có thể laptop không đủ bộ nhớ, hãy tắt bớt ứng dụng rồi thử lại.',
      );
    }
    return ((jsonDecode(utf8.decode(res.bodyBytes)) as Map)['message']?['content'] as String?)
            ?.trim() ??
        '';
  }
}

/// Một dòng trên phiếu xét nghiệm, đã so với khoảng tham chiếu in trên phiếu.
class ChiSoXetNghiem {
  final String ten;
  final String giaTri;
  final String donVi;
  final String thamChieu;

  /// -1 thấp, 0 bình thường, 1 cao; null nếu không so được (VD "Âm tính").
  final int? lech;

  ChiSoXetNghiem(this.ten, this.giaTri, this.donVi, this.thamChieu)
    : lech = soThamChieu(giaTri, thamChieu);

  /// So một giá trị với khoảng tham chiếu dạng "4.0 - 10.0", "< 5,2", "≥ 40".
  static int? soThamChieu(String giaTri, String khoang) {
    double? so(String? s) => s == null ? null : double.tryParse(s.replaceAll(',', '.'));
    const mauSo = r'\d+(?:[.,]\d+)?';
    final v = so(RegExp('^\\s*($mauSo)').firstMatch(giaTri)?.group(1));
    if (v == null) return null;
    final kep = RegExp('($mauSo)\\s*(?:-|–|—|~|đến)\\s*($mauSo)').firstMatch(khoang);
    if (kep != null) {
      final a = so(kep.group(1))!, b = so(kep.group(2))!;
      if (a > b) return null; // đọc nhầm khoảng
      return v < a
          ? -1
          : v > b
          ? 1
          : 0;
    }
    final mot = RegExp('([<>≤≥])\\s*=?\\s*($mauSo)').firstMatch(khoang);
    if (mot == null) return null;
    final moc = so(mot.group(2))!;
    return switch (mot.group(1)) {
      '<' || '≤' => v > moc ? 1 : 0,
      _ => v < moc ? -1 : 0,
    };
  }
}

/// Gợi ý chia sẵn thành ba mục để hiển thị gọn.
class GoiYDocKetQua {
  final String moTa;
  final List<String> diemChuY;
  final List<String> goiY;
  final List<ChiSoXetNghiem> chiSo; // chỉ có khi đọc ảnh phiếu xét nghiệm
  final List<(String, bool?)>
  vung; // X-quang: (tên vùng, có bất thường?), null = không đánh giá được
  final bool nhacChonLai; // chưa đọc được gì: không hiện mục "không thấy bất thường"

  const GoiYDocKetQua({
    required this.moTa,
    this.diemChuY = const [],
    this.goiY = const [],
    this.chiSo = const [],
    this.vung = const [],
    this.nhacChonLai = false,
  });

  // ---------- X-quang ngực: đổi mã sang tiếng Việt ----------

  static const _dauHieu = {
    'consolidation': 'Đám mờ dạng đông đặc',
    'opacity': 'Đám mờ',
    'mass': 'Nghi khối mờ',
    'nodule': 'Nốt mờ',
    'cavity': 'Nghi hình hang',
    'pleural_effusion': 'Nghi tràn dịch màng phổi',
    'pneumothorax': 'Nghi tràn khí màng phổi',
    'atelectasis': 'Nghi xẹp phổi',
    'cardiomegaly': 'Bóng tim to',
    'pulmonary_edema': 'Nghi phù phổi',
    'interstitial_infiltrate': 'Mờ dạng thâm nhiễm mô kẽ',
    'hilar_enlargement': 'Rốn phổi đậm hoặc to',
    'fracture': 'Nghi gãy xương vùng ngực',
    'other': 'Có điểm bất thường khác, cần xem kỹ lại phim',
  };

  /// Gợi ý do nhóm soạn sẵn theo dấu hiệu, không phải AI tự nghĩ ra.
  static const _nenLam = {
    'consolidation': 'Đối chiếu sốt, ho, công thức máu và phim cũ',
    'opacity': 'Đối chiếu sốt, ho, công thức máu và phim cũ',
    'interstitial_infiltrate': 'Đối chiếu sốt, ho, công thức máu và phim cũ',
    'mass': 'Cân nhắc chụp CT ngực để xem rõ hơn',
    'nodule': 'Cân nhắc chụp CT ngực để xem rõ hơn',
    'cavity': 'Cân nhắc chụp CT ngực và xét nghiệm đờm',
    'atelectasis': 'So với phim cũ, cân nhắc chụp CT ngực',
    'hilar_enlargement': 'So với phim cũ, cân nhắc chụp CT ngực',
    'pleural_effusion': 'Cân nhắc siêu âm màng phổi',
    'pneumothorax': 'Đối chiếu ngay với tình trạng khó thở của bệnh nhân',
    'cardiomegaly': 'Cân nhắc siêu âm tim (phim chụp nằm có thể làm bóng tim to hơn thật)',
    'pulmonary_edema': 'Đối chiếu tình trạng khó thở, cân nhắc siêu âm tim',
    'fracture': 'Khám lại điểm đau, cân nhắc chụp thêm tư thế nghiêng',
    'other': 'Nhờ bác sĩ chẩn đoán hình ảnh đọc lại phim',
  };

  /// MedGemma hay mô tả đúng "A chest X-ray…" nhưng lại chọn loại "xray_of_other_body_part",
  /// nên xét cả câu mô tả. Giấy tờ (phiếu xét nghiệm) thì luôn từ chối.
  static bool laPhimNguc(String tho) {
    final j = _json(tho);
    final loai = j?['image_type'];
    if (loai == 'chest_xray') return true;
    if (loai == null || loai == 'document_or_table') return false;
    final moTa = '${j!['image_description'] ?? ''}'.toLowerCase();
    return RegExp(r'x-?\s?ray|radiograph').hasMatch(moTa) &&
        RegExp(r'chest|lung|thora').hasMatch(moTa);
  }

  static const khongPhaiPhim = GoiYDocKetQua(
    moTa: 'Ảnh này có vẻ không phải X-quang ngực nên AI không đọc.',
    nhacChonLai: true,
    goiY: ['Chọn lại đúng ảnh phim, chụp thẳng và đủ sáng'],
  );

  static const _tenVung = {
    'right_lung': 'Phổi phải',
    'left_lung': 'Phổi trái',
    'pleura': 'Màng phổi',
    'heart': 'Tim',
    'mediastinum': 'Trung thất',
    'bones': 'Xương lồng ngực',
  };

  /// Dấu hiệu nằm ở vùng nào, để bảng từng vùng không trái với danh sách dấu hiệu.
  static Set<String> _vungCua(Object? ma, Object? ben) => switch (ma) {
    'pleural_effusion' || 'pneumothorax' => {'pleura'},
    'cardiomegaly' => {'heart'},
    'fracture' => {'bones'},
    'other' => {},
    _ => switch (ben) {
      'right' => {'right_lung'},
      'left' => {'left_lung'},
      'both' => {'right_lung', 'left_lung'},
      _ => {'mediastinum'},
    },
  };

  /// Từ khoá tiếng Anh trong phần mô tả → mã dấu hiệu.
  static final _tuKhoa = {
    'consolidation': RegExp('consolidat|pneumonia'),
    'pleural_effusion': RegExp('effusion'),
    'pneumothorax': RegExp('pneumothora'),
    'atelectasis': RegExp('atelecta|collapse'),
    'pulmonary_edema': RegExp('edema'),
    'cavity': RegExp('cavit'),
    'mass': RegExp(r'\bmass'),
    'nodule': RegExp('nodul'),
    'cardiomegaly': RegExp('cardiomegal|enlarged (heart|cardiac)|(heart|cardiac).*enlarged'),
    'hilar_enlargement': RegExp('hil(ar|um|a).*(enlarged|prominen)|enlarged hil'),
    'fracture': RegExp('fracture'),
    'interstitial_infiltrate': RegExp('interstitial|infiltrat'),
    'opacity': RegExp('opaci'),
  };

  /// Model bỏ trống danh sách (hoặc chỉ ghi "other") nhưng phần mô tả có nêu dấu hiệu: lấy từ mô tả.
  static List<Map<String, dynamic>> _tuMoTa(String baoCao) => [
    for (final cau in _cauBatThuong(baoCao))
      if (_tuKhoa.entries.where((e) => e.value.hasMatch(cau)).firstOrNull case final e?)
        {
          'finding': e.key,
          'side': cau.contains('bilateral') || cau.contains('both')
              ? 'both'
              : cau.contains('right')
              ? 'right'
              : cau.contains('left')
              ? 'left'
              : null,
          'zone': RegExp('upper|apex|apical').hasMatch(cau)
              ? 'upper'
              : RegExp('lower|base|basal|basilar').hasMatch(cau)
              ? 'lower'
              : cau.contains('mid')
              ? 'middle'
              : null,
        },
  ];

  static GoiYDocKetQua? tuXQuang(String tho) {
    final j = _json(tho);
    if (j == null) return null;
    final baoCao = '${j['report'] ?? ''}';
    var ds = (j['findings'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((f) => _dauHieu.containsKey(f['finding']))
        .toList();
    if (ds.every((f) => f['finding'] == 'other')) {
      final them = _tuMoTa(baoCao);
      if (them.isNotEmpty) ds = them;
    }

    final y = <String>{}, lam = <String>{}, vungLoi = <String>{};
    for (final f in ds) {
      final ma = f['finding'];
      // Bóng tim và mục "khác" không có bên / vùng
      final viTri = ma == 'cardiomegaly' || ma == 'other' ? '' : _viTri(f['side'], f['zone']);
      y.add('${_dauHieu[ma]!}$viTri');
      lam.add(_nenLam[ma]!);
      // Không rõ bên nào thì không gán vào vùng nào
      if (f['side'] != null || ma == 'cardiomegaly') vungLoi.addAll(_vungCua(ma, f['side']));
    }

    final kv = j['regions'];
    final vung = <(String, bool?)>[];
    if (kv is Map) {
      for (final MapEntry(key: ma, value: ten) in _tenVung.entries) {
        final loi = vungLoi.contains(ma) || kv[ma] == 'abnormal';
        vung.add((ten, loi ? true : (kv[ma] == 'normal' ? false : null)));
        // AI đánh dấu bất thường mà không gọi được tên: nói rõ ít nhất là ở vùng nào
        if (kv[ma] == 'abnormal' && !vungLoi.contains(ma) && y.length < 4) {
          y.add('$ten: có hình ảnh bất thường, AI chưa xác định được loại');
          lam.add(_nenLam['other']!);
        }
      }
    }
    // Đã có ý cụ thể thì bỏ câu chung chung
    if (y.length > 1) y.remove(_dauHieu['other']);

    // Danh sách trống nhưng phần mô tả lại nêu bất thường thì không được báo "bình thường"
    if (y.isEmpty && _cauBatThuong(baoCao).isNotEmpty) {
      y.add(_dauHieu['other']!);
      lam.add(_nenLam['other']!);
    }
    return GoiYDocKetQua(
      moTa: y.isEmpty
          ? 'AI không thấy dấu hiệu bất thường rõ trên phim.'
          : 'AI thấy ${y.length} điểm cần xem lại trên phim.',
      diemChuY: y.toList(),
      vung: vung,
      goiY: y.isEmpty
          ? const ['Vẫn cần bác sĩ xem phim, tổn thương nhỏ AI có thể bỏ sót']
          : lam.toList(),
    );
  }

  /// Các câu nêu bất thường trong phần mô tả tiếng Anh (bỏ câu phủ định).
  static List<String> _cauBatThuong(String baoCao) => baoCao
      .toLowerCase()
      .split(RegExp(r'[.;]'))
      .where(
        (cau) =>
            RegExp(
              r'consolidat|opacit|mass|nodul|cavit|effusion|pneumothora|atelecta|cardiomegal|'
              r'enlarged|edema|infiltrat|fracture|pneumonia|collapse',
            ).hasMatch(cau) &&
            !RegExp(r'\b(no|without|normal|clear|not)\b').hasMatch(cau),
      )
      .toList();

  static String _viTri(Object? ben, Object? vung) {
    final v = switch (vung) {
      'upper' => ' vùng trên',
      'middle' => ' vùng giữa',
      'lower' => ' vùng dưới',
      _ => '',
    };
    return switch (ben) {
      'right' => ',$v phổi phải',
      'left' => ',$v phổi trái',
      'both' => ',$v hai phổi',
      'midline' => ', vùng trung thất',
      _ => '',
    };
  }

  // ---------- phiếu xét nghiệm: code so khoảng tham chiếu ----------

  static GoiYDocKetQua? tuPhieu(String tho) {
    final cs = <ChiSoXetNghiem>[
      for (final m in _dong(tho))
        if (_sach('${m['n'] ?? ''}').isNotEmpty && _sach('${m['v'] ?? ''}').isNotEmpty)
          ChiSoXetNghiem(
            _tenChiSo('${m['n']}'),
            _sach('${m['v']}'),
            _sach('${m['u'] ?? ''}'),
            // Không qua _sach: dấu < > trong khoảng tham chiếu có nghĩa
            '${m['r'] ?? ''}'.trim(),
          ),
    ];
    if (cs.isEmpty) return null;
    final lech = cs.where((c) => c.lech != null && c.lech != 0).toList();
    final khongSo = cs.where((c) => c.lech == null).length;
    return GoiYDocKetQua(
      moTa: [
        'Đọc được ${cs.length} chỉ số, ${lech.isEmpty ? 'không có chỉ số nào' : '${lech.length} chỉ số'} ngoài khoảng tham chiếu.',
        if (khongSo > 0) '$khongSo chỉ số không so được, bác sĩ tự xem.',
      ].join(' '),
      diemChuY: [
        for (final c in lech)
          '${c.ten}: ${c.giaTri} ${c.donVi} ${c.lech! > 0 ? '↑ cao' : '↓ thấp'} (${c.thamChieu})',
      ],
      goiY: const ['So lại số với phiếu gốc, AI có thể đọc nhầm khi ảnh mờ'],
      chiSo: cs,
    );
  }

  /// "3. Đo hoạt độ AST (GOT) [Máu]" → "Đo hoạt độ AST", "WBC (Bạch cầu)" → "WBC": phần tiếng Việt trong ngoặc model hay chép sai chữ.
  static String _tenChiSo(String s) {
    final goc = _sach(s).replaceFirst(RegExp(r'^\d{1,2}\s*[.)]\s+'), '');
    final ngan = goc.replaceAll(RegExp(r'\s*(\([^)]*\)?|\[[^\]]*\]?)'), '').trim();
    return ngan.isEmpty ? goc : ngan;
  }

  /// Các dòng của bảng. Phiếu dài làm JSON bị cắt giữa chừng thì vẫn lấy những dòng đã đủ.
  static Iterable<Map<String, dynamic>> _dong(String tho) {
    final j = _json(tho);
    if (j != null) return (j['rows'] as List? ?? const []).whereType<Map<String, dynamic>>();
    return [for (final m in RegExp(r'\{[^{}]*\}').allMatches(tho)) ?_json(m.group(0)!)];
  }

  // ---------- kết quả dạng chữ ----------

  /// Thường là JSON đúng khuôn; nếu model trả chữ tự do hoặc JSON bị cắt giữa chừng thì hiện
  /// phần chữ đã lọc ký hiệu. Trả về null nếu không có nội dung.
  static GoiYDocKetQua? tuChu(String tho) {
    final j = _json(tho);
    if (j == null) {
      final chu = _sach(tho.replaceAll(RegExp(r'["{}\[\]]|mo_ta|diem_chu_y|goi_y'), ' '));
      return chu.replaceAll(RegExp(r'[\s:,]'), '').isEmpty ? null : GoiYDocKetQua(moTa: chu);
    }
    List<String> ds(String k) => [
      for (final x in (j[k] as List? ?? const []))
        if (_sach('$x').replaceFirst(RegExp(r'\.$'), '') case final y when y.isNotEmpty) y,
    ];
    final kq = GoiYDocKetQua(
      moTa: _sach('${j['mo_ta'] ?? ''}'),
      // Model hay liệt kê cả mục bình thường vào đây
      diemChuY: ds('diem_chu_y').where((y) => !_cauBinhThuong.hasMatch(y)).toList(),
      goiY: ds('goi_y'),
    );
    return kq.moTa.isEmpty && kq.diemChuY.isEmpty && kq.goiY.isEmpty ? null : kq;
  }

  static final _cauBinhThuong = RegExp(
    r'^(?!.*(ngoài|tăng|giảm|cao|thấp|không trong|bất thường)).*(trong giới hạn|bình thường)',
    caseSensitive: false,
  );

  static Map<String, dynamic>? _json(String s) {
    try {
      final j = jsonDecode(s);
      return j is Map<String, dynamic> ? j : null;
    } on FormatException {
      return null;
    }
  }

  /// Bỏ thẻ nội bộ của model (`<start_of_image>`…), dấu markdown và gạch đầu dòng.
  static String _sach(String s) => s
      .replaceAll(RegExp(r'<[a-z_/|]+>'), ' ')
      .replaceAll(RegExp(r'[*#`]+'), '')
      .replaceAll(RegExp(r'^\s*[-•]\s+', multiLine: true), '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\s*\n\s*'), '\n')
      .trim();

  /// Bản chữ để sao chép.
  String get vanBan => [
    moTa,
    for (final (ten, loi) in vung)
      '- $ten: ${loi == null
          ? 'không đánh giá được'
          : loi
          ? 'có bất thường'
          : 'chưa thấy bất thường'}',
    if (diemChuY.isNotEmpty) 'Điểm đáng chú ý: ${diemChuY.join('; ')}',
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
    final f = await ImagePicker().pickImage(
      source: nguon,
      maxWidth: 1280,
      maxHeight: 1920, // ảnh dài hơn nữa thì vượt ngữ cảnh của Qwen
      imageQuality: 90,
    );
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
  late final _loai = LoaiAnhKetQua.cua(widget.tenDichVu);

  /// Phiếu xét nghiệm do Qwen chép, còn lại là MedGemma.
  String get _tenAi =>
      _anh != null && _loai == LoaiAnhKetQua.phieuXetNghiem ? 'Qwen3-VL' : 'MedGemma';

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
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'AI gợi ý đọc kết quả',
                style: chu.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                '${widget.tenDichVu} · $_tenAi',
                style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
              ),
              // Đọc ảnh thì ẩn kết quả chữ: AI không dùng nó, để cạnh nhau dễ hiểu nhầm
              if (_coChu && anh == null) ...[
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
                  child: Image.memory(
                    anh,
                    height: _ketQua == null ? 220 : 130,
                    fit: BoxFit.contain,
                  ),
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
                    switch (_loai) {
                      LoaiAnhKetQua.xQuangNguc => 'Chọn ảnh phim X-quang ngực để AI xem',
                      LoaiAnhKetQua.phieuXetNghiem => 'Chụp phiếu xét nghiệm để AI đọc từng chỉ số',
                      LoaiAnhKetQua.khongHoTro => 'Loại này AI chỉ đọc kết quả chữ.\nẢnh chỉ hỗ trợ X-quang ngực và phiếu xét nghiệm.',
                    },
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
                        onPressed: _dangDoc || _loai == LoaiAnhKetQua.khongHoTro
                            ? null
                            : () => _chon(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Thư viện'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _dangDoc || _loai == LoaiAnhKetQua.khongHoTro
                            ? null
                            : () => _chon(ImageSource.camera),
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
                          ? 'Đang nạp $_tenAi trên máy chủ, lần đầu có thể mất vài phút…'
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
                if (!kq.nhacChonLai)
                  _Muc(
                    icon: kq.diemChuY.isEmpty
                        ? Icons.check_circle_outline_rounded
                        : Icons.error_outline_rounded,
                    mau: kq.diemChuY.isEmpty ? const Color(0xFF15803D) : AppTheme.mauNhan,
                    ten: 'Điểm đáng chú ý',
                    y: kq.diemChuY.isEmpty ? const ['Không thấy bất thường rõ'] : kq.diemChuY,
                  ),
                if (kq.vung.isNotEmpty) _BangVung(kq.vung),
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

/// X-quang ngực: tình trạng từng vùng AI đã xem.
class _BangVung extends StatelessWidget {
  final List<(String, bool?)> vung;

  const _BangVung(this.vung);

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.mauNen,
        borderRadius: BorderRadius.circular(AppTheme.boGoc),
        border: Border.all(color: AppTheme.mauVien),
      ),
      child: Column(
        children: [
          for (final (ten, loi) in vung)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(child: Text(ten, style: chu.bodyMedium)),
                  Text(
                    loi == null
                        ? 'Không đánh giá được'
                        : loi
                        ? 'Có bất thường'
                        : 'Chưa thấy bất thường',
                    style: chu.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: loi == null
                          ? AppTheme.mauChuNhat
                          : loi
                          ? AppTheme.mauNhan
                          : const Color(0xFF15803D),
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
                Text(
                  ten,
                  style: chu.titleSmall?.copyWith(color: mau, fontWeight: FontWeight.w800),
                ),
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
