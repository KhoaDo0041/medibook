import '../../core/api_client.dart';
import '../../core/dinh_dang.dart';

/// Thông tin đọc được từ mã QR trên căn cước công dân (CCCD gắn chip).
///
/// Chuỗi QR có dạng các trường ngăn cách bởi dấu "|":
/// `số CCCD | số CMND cũ | họ tên | ngày sinh (ddMMyyyy) | giới tính | nơi thường trú | ngày cấp (ddMMyyyy)`
class ThongTinCccd {
  final String soCccd;
  final String hoTen;
  final DateTime? ngaySinh;
  final String gioiTinh;
  final String diaChi;
  final DateTime? ngayCap;

  const ThongTinCccd({
    required this.soCccd,
    required this.hoTen,
    required this.gioiTinh,
    required this.diaChi,
    this.ngaySinh,
    this.ngayCap,
  });

  /// Trả về null nếu chuỗi không phải QR căn cước.
  static ThongTinCccd? doc(String raw) {
    final p = raw.trim().split('|').map((e) => e.trim()).toList();
    if (p.length < 6) return null;
    final so = p[0].replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^[0-9]{12}$').hasMatch(so)) return null;
    return ThongTinCccd(
      soCccd: so,
      hoTen: p[2],
      ngaySinh: _ngay(p[3]),
      gioiTinh: p[4],
      diaChi: p[5],
      ngayCap: p.length > 6 ? _ngay(p[6]) : null,
    );
  }

  /// "01012005" → 2005-01-01
  static DateTime? _ngay(String s) {
    if (!RegExp(r'^[0-9]{8}$').hasMatch(s)) return null;
    final d = int.parse(s.substring(0, 2));
    final m = int.parse(s.substring(2, 4));
    final y = int.parse(s.substring(4));
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime(y, m, d);
  }
}

/// Mức hưởng BHYT suy ra từ mã thẻ 15 ký tự (ký tự thứ 3): 1, 2, 5 → 100%; 3 → 95%; 4 → 80%.
int? mucHuongTuMaThe(String ma) {
  final m = ma.trim().toUpperCase();
  if (!RegExp(r'^[A-Z]{2}[1-5][0-9]{12}$').hasMatch(m)) return null;
  return switch (m[2]) {
    '3' => 95,
    '4' => 80,
    _ => 100,
  };
}

/// CCCD và thẻ BHYT của bệnh nhân (bảng ho_so).
class GiayTo {
  final String hoTen;
  final DateTime? ngaySinh;
  final String? gioiTinh;
  final String? diaChi;
  final String? soCccd;
  final String? maBhyt;
  final DateTime? hanBhyt;
  final int? mucHuong;
  final String? noiDkKcb;

  const GiayTo({
    required this.hoTen,
    this.ngaySinh,
    this.gioiTinh,
    this.diaChi,
    this.soCccd,
    this.maBhyt,
    this.hanBhyt,
    this.mucHuong,
    this.noiDkKcb,
  });

  factory GiayTo.tuJson(Map<String, dynamic> j) {
    DateTime? ngay(String k) => j[k] == null ? null : DateTime.tryParse(j[k] as String);
    return GiayTo(
      hoTen: (j['ho_ten'] as String?) ?? '',
      ngaySinh: ngay('ngay_sinh'),
      gioiTinh: j['gioi_tinh'] as String?,
      diaChi: j['dia_chi'] as String?,
      soCccd: j['so_cccd'] as String?,
      maBhyt: j['ma_bhyt'] as String?,
      hanBhyt: ngay('han_bhyt'),
      mucHuong: (j['muc_huong_bhyt'] as num?)?.toInt(),
      noiDkKcb: j['noi_dk_kcb'] as String?,
    );
  }

  /// Thẻ BHYT còn hạn (dùng được khi khám hôm nay).
  bool get bhytConHan =>
      maBhyt != null && (hanBhyt == null || !hanBhyt!.isBefore(chiNgay(DateTime.now())));

  /// "079 205 012 345" → che bớt giữa khi hiển thị: "0792••••2345"
  String? get cccdChe {
    final s = soCccd;
    if (s == null || s.length != 12) return s;
    return '${s.substring(0, 4)}••••${s.substring(8)}';
  }
}

class LoiGiayTo implements Exception {
  final String thongBao;
  const LoiGiayTo(this.thongBao);
  @override
  String toString() => thongBao;
}

class DichVuGiayTo {
  DichVuGiayTo._();

  static Future<GiayTo> lay() async {
    try {
      final j = await Api.get('/api/tai-khoan/giay-to');
      return GiayTo.tuJson(Map<String, dynamic>.from(j as Map));
    } on LoiApi catch (e) {
      throw LoiGiayTo(e.thongBao);
    }
  }

  static Future<void> luu({
    String? soCccd,
    String? hoTen,
    DateTime? ngaySinh,
    String? gioiTinh,
    String? diaChi,
    String? maBhyt,
    DateTime? hanBhyt,
    int? mucHuong,
    String? noiDkKcb,
  }) async {
    try {
      await Api.post('/api/tai-khoan/giay-to', {
        'soCccd': soCccd,
        'hoTen': hoTen,
        'ngaySinh': ngaySinh == null ? null : ngayISO(ngaySinh),
        'gioiTinh': gioiTinh,
        'diaChi': diaChi,
        'maBhyt': maBhyt,
        'hanBhyt': hanBhyt == null ? null : ngayISO(hanBhyt),
        'mucHuong': mucHuong,
        'noiDkKcb': noiDkKcb,
      });
    } on LoiApi catch (e) {
      throw LoiGiayTo(e.thongBao);
    }
  }
}
