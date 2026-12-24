import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'so_do.dart';

/// Trạng thái dẫn đường: tuyến đang đi, đã đi được bao nhiêu mét, tuyến khác để so sánh.
///
/// Trong toà nhà không có GPS nên vị trí là ƯỚC LƯỢNG theo số bước chân dọc tuyến đã chọn;
/// người dùng chỉnh lại cho đúng bằng nút xác nhận tại mốc hoặc chạm vào khu đang đứng.
class DanDuong extends ChangeNotifier {
  final SoDoBenhVien soDo;
  final String maDen;

  DanDuong(this.soDo, String maTu, this.maDen) {
    datViTri(maTu);
  }

  DuongDi? _duong;
  DuongDi? _khac;
  List<BuocDi> _buoc = const [];
  double _daDi = 0;
  int _canhTinhKhac = -1; // đã tính tuyến khác khi đang ở cạnh nào

  DuongDi? get duong => _duong;
  DuongDi? get khac => _khac;
  List<BuocDi> get cacBuoc => _buoc;
  double get daDi => _daDi;
  double get conLai => max(0, (_duong?.tongMet ?? 0) - _daDi);
  bool get daDen => _duong != null && conLai < 0.05;
  int? get tang => _duong == null ? null : soDo.viTri(_duong!, _daDi).tang;

  /// Tuyến đang chọn có phải tuyến nhanh nhất (so với tuyến còn lại) không.
  bool get dangDiNhanhNhat => _khac == null || conLai <= metTuyenKhac + 0.5;

  /// Quãng đường nếu đổi sang tuyến khác ngay bây giờ (tính cả đoạn quay lại ngã rẽ vừa qua).
  double get metTuyenKhac {
    final d = _duong, k = _khac;
    if (d == null || k == null) return 0;
    final canh = soDo.viTri(d, _daDi).canh;
    final le = _daDi - soDo.metToiNut(d, canh);
    return _cungCanh(d, canh, k) ? k.tongMet - le : k.tongMet + le;
  }

  /// Bước đang thực hiện.
  int get chiSoBuoc {
    final i = _buoc.indexWhere((b) => b.den > _daDi + 0.05);
    return i < 0 ? _buoc.length - 1 : i;
  }

  BuocDi? get buocHienTai => _buoc.isEmpty || daDen ? null : _buoc[chiSoBuoc];

  /// Đặt lại vị trí (người dùng chạm vào khu đang đứng) và tính lại cả hai tuyến.
  void datViTri(String ma) => _dat(soDo.timDuong(ma, maDen), 0);

  /// Đổi sang tuyến khác, tính từ ngã rẽ vừa đi qua.
  void doiTuyen() {
    final d = _duong, k = _khac;
    if (d == null || k == null) return;
    final canh = soDo.viTri(d, _daDi).canh;
    final le = _daDi - soDo.metToiNut(d, canh);
    _dat(k, _cungCanh(d, canh, k) ? le : 0);
  }

  bool _cungCanh(DuongDi d, int canh, DuongDi k) =>
      canh + 1 < d.nut.length && k.nut.length > 1 && k.nut[1] == d.nut[canh + 1];

  void _dat(DuongDi? d, double daDi) {
    _duong = d;
    _daDi = daDi;
    _buoc = d == null ? const [] : soDo.cacBuoc(d);
    _canhTinhKhac = -1;
    _tinhKhac();
    notifyListeners();
  }

  /// Tiến thêm [met] mét. Khi đếm bước chân ([quaThangMay] = false) thì dừng ở cửa thang máy,
  /// vì đứng trong thang máy không có bước chân nào: người dùng tự bấm xác nhận đã ra.
  void tien(double met, {bool quaThangMay = false}) {
    final d = _duong;
    if (d == null) return;
    var toi = min(d.tongMet, _daDi + met);
    if (!quaThangMay) {
      for (final b in _buoc) {
        if (b.laThangMay && _daDi < b.den - 0.05 && toi > b.tu) toi = max(_daDi, b.tu);
      }
    }
    if (toi == _daDi) return;
    _daDi = toi;
    _tinhKhac();
    notifyListeners();
  }

  /// Người dùng xác nhận đã làm xong bước hiện tại: đưa vị trí về đúng mốc.
  void xongBuoc() {
    final b = buocHienTai;
    if (b != null) tien(b.den - _daDi, quaThangMay: true);
  }

  /// Mỗi khi qua một ngã rẽ thì tính lại tuyến khác từ ngã rẽ đó.
  void _tinhKhac() {
    final d = _duong;
    if (d == null) {
      _khac = null;
      return;
    }
    final canh = soDo.viTri(d, _daDi).canh;
    if (canh == _canhTinhKhac) return;
    _canhTinhKhac = canh;
    final con = soDo.conLai(d, canh);
    _khac = con.tongMet < 10 ? null : soDo.duongKhac(con); // sắp tới nơi thì thôi
  }
}

/// Đếm bước chân từ gia tốc kế: mỗi bước tạo một đỉnh trong độ lớn gia tốc.
class DemBuoc {
  static const _nguongTren = 1.1; // m/s², đỉnh của một bước đi bộ thường
  static const _nguongDuoi = 0.3;
  static const _cachToiThieu = Duration(milliseconds: 330); // không ai đi quá 3 bước / giây

  double? _nen; // trung bình trượt, xấp xỉ trọng lực
  bool _dangTren = false;
  DateTime? _buocTruoc;

  /// Nhận một mẫu gia tốc; trả về true nếu vừa có một bước chân.
  bool mau(double x, double y, double z, DateTime luc) {
    final doLon = sqrt(x * x + y * y + z * z);
    final nen = _nen = _nen == null ? doLon : _nen! * 0.95 + doLon * 0.05;
    final lech = doLon - nen;
    if (_dangTren) {
      if (lech < _nguongDuoi) _dangTren = false;
      return false;
    }
    if (lech < _nguongTren) return false;
    _dangTren = true;
    final truoc = _buocTruoc;
    if (truoc != null && luc.difference(truoc) < _cachToiThieu) return false;
    _buocTruoc = luc;
    return true;
  }

  /// Nghe cảm biến của điện thoại. [loi] được gọi nếu máy không có gia tốc kế (VD máy ảo cũ).
  static StreamSubscription<AccelerometerEvent> nghe({
    required VoidCallback coBuoc,
    required VoidCallback loi,
  }) {
    final dem = DemBuoc();
    return accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
      (e) {
        if (dem.mau(e.x, e.y, e.z, e.timestamp)) coBuoc();
      },
      onError: (_) => loi(),
      cancelOnError: true,
    );
  }
}
