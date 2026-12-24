import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

/// Sơ đồ bệnh viện và thuật toán tìm đường ngắn nhất (Dijkstra).
///
/// Mỗi khu (phòng khám, X-quang, thang máy…) là một NÚT đặt tại cửa ra hành lang;
/// các ngã rẽ trên hành lang cũng là nút. Mỗi LỐI ĐI là một cạnh có độ dài (mét).
/// Thang máy, cầu thang nối các tầng; cầu nối nối toà A (x < 100) với toà B.
/// Toạ độ theo lưới 200 x 140 (1 ô = 0,5 m).

class KhuVuc {
  final String ma;
  final String ten;
  final String moTa;
  final String loai;
  final int tang;
  final Offset cua; // điểm cửa (vị trí nút trên đồ thị)
  final Rect? khung; // khung chữ nhật để vẽ; null với ngã rẽ hành lang

  const KhuVuc({
    required this.ma,
    required this.ten,
    required this.moTa,
    required this.loai,
    required this.tang,
    required this.cua,
    this.khung,
  });

  bool get laHanhLang => loai == 'hanh_lang';
  bool get laThangMay => loai == 'thang_may';
  bool get laCauThang => loai == 'cau_thang';
  String get toa => cua.dx < 100 ? 'Toà A' : 'Toà B';

  factory KhuVuc.tuJson(Map<String, dynamic> j) {
    double d(String k) => (j[k] as num?)?.toDouble() ?? 0;
    final coKhung = j['hx'] != null;
    return KhuVuc(
      ma: j['ma'] as String,
      ten: (j['ten'] as String?) ?? '',
      moTa: (j['mo_ta'] as String?) ?? '',
      loai: (j['loai'] as String?) ?? 'khac',
      tang: (j['tang'] as num?)?.toInt() ?? 1,
      cua: Offset(d('x'), d('y')),
      khung: coKhung ? Rect.fromLTWH(d('hx'), d('hy'), d('hw'), d('hh')) : null,
    );
  }
}

/// Kết quả tìm đường: danh sách nút đi qua và tổng quãng đường.
class DuongDi {
  final List<String> nut;
  final double tongMet;

  const DuongDi(this.nut, this.tongMet);

  /// Đi bộ trong bệnh viện khoảng 40 m/phút (thang máy đã quy đổi ra mét).
  int get soPhut => max(1, (tongMet / 40).ceil());
}

/// Màu của hai tuyến: xanh lá là tuyến nhanh nhất, cam là tuyến chậm hơn.
const mauTuyenNhanh = Color(0xFF15A34A);
const mauTuyenCham = Color(0xFFEA7A0C);

/// Thời gian đi [met] mét (40 m/phút), làm tròn 5 giây: "45 giây", "2 phút 10 giây".
String thoiGianDi(double met) {
  final giay = max(5, (met * 1.5 / 5).round() * 5);
  final p = giay ~/ 60, g = giay % 60;
  return [if (p > 0) '$p phút', if (g > 0) '$g giây'].join(' ');
}

/// "Chậm hơn 25 giây"; hai tuyến gần như bằng nhau thì ghi "Tương đương".
String soSanhTuyen(double cham, double nhanh) =>
    cham - nhanh < 2.5 ? 'Tương đương' : 'Chậm hơn ${thoiGianDi(cham - nhanh)}';

/// Một bước chỉ dẫn, ứng với đoạn từ mét thứ [tu] tới mét thứ [den] trên đường đi.
class BuocDi {
  final String loi;
  final double tu;
  final double den;
  final bool laThangMay; // trong thang máy không đếm được bước chân
  final bool laCauThang;

  const BuocDi(
    this.loi,
    this.tu,
    this.den, {
    this.laThangMay = false,
    this.laCauThang = false,
  });
}

/// Vị trí trên đường đi: tầng, toạ độ và đang ở cạnh thứ mấy (cạnh i nối nút i với nút i + 1).
class ViTri {
  final int tang;
  final Offset diem;
  final int canh;

  const ViTri(this.tang, this.diem, this.canh);
}

class SoDoBenhVien {
  final Map<String, KhuVuc> khu;
  final Map<String, List<(String, double)>> _ke; // danh sách kề: nút → [(nút kề, độ dài)]

  SoDoBenhVien(this.khu, this._ke);

  factory SoDoBenhVien.tuJson(Map<String, dynamic> j) {
    final khu = <String, KhuVuc>{
      for (final k in (j['khu'] as List? ?? const []))
        (k as Map)['ma'] as String: KhuVuc.tuJson(Map<String, dynamic>.from(k)),
    };
    final ke = <String, List<(String, double)>>{};
    for (final c in (j['loi_di'] as List? ?? const [])) {
      final m = c as Map;
      final tu = m['tu'] as String, den = m['den'] as String;
      final dai = (m['do_dai'] as num).toDouble();
      (ke[tu] ??= []).add((den, dai)); // lối đi hai chiều
      (ke[den] ??= []).add((tu, dai));
    }
    return SoDoBenhVien(khu, ke);
  }

  List<int> get cacTang => (khu.values.map((k) => k.tang).toSet().toList())..sort();

  List<KhuVuc> khuCuaTang(int tang) =>
      khu.values.where((k) => k.tang == tang && !k.laHanhLang).toList();

  /// Các lối đi giữa hai ngã rẽ hành lang trên một tầng (để vẽ mặt sàn hành lang).
  Iterable<(KhuVuc, KhuVuc)> hanhLangCuaTang(int tang) sync* {
    for (final MapEntry(key: tu, value: ds) in _ke.entries) {
      final a = khu[tu];
      if (a == null || a.tang != tang || !a.laHanhLang) continue;
      for (final (den, _) in ds) {
        final b = khu[den];
        if (b != null && b.tang == tang && b.laHanhLang && tu.compareTo(den) < 0) yield (a, b);
      }
    }
  }

  /// Thuật toán Dijkstra: đường ngắn nhất từ [tu] tới [den].
  /// Mỗi vòng chỉ duyệt các nút ở "biên" (đã chạm tới, chưa chốt); biên luôn chỉ vài nút.
  /// [cam] là lối đi không được dùng (để tìm đường khác).
  DuongDi? timDuong(String tu, String den, {(String, String)? cam}) {
    if (!khu.containsKey(tu) || !khu.containsKey(den)) return null;
    if (tu == den) return DuongDi([tu], 0);

    final khoangCach = <String, double>{tu: 0};
    final truoc = <String, String>{};
    final bien = <String>{tu};

    while (true) {
      // 1. Lấy nút chưa xét có khoảng cách tạm nhỏ nhất
      String? u;
      for (final m in bien) {
        if (u == null || khoangCach[m]! < khoangCach[u]!) u = m;
      }
      if (u == null) return null; // không còn đường
      if (u == den) break;
      bien.remove(u);

      // 2. Cập nhật các nút kề (nới lỏng cạnh)
      for (final (v, dai) in _ke[u] ?? const <(String, double)>[]) {
        if (cam != null && ((u, v) == cam || (v, u) == cam)) continue;
        final moi = khoangCach[u]! + dai;
        if (moi < (khoangCach[v] ?? double.infinity)) {
          khoangCach[v] = moi;
          truoc[v] = u;
          bien.add(v);
        }
      }
    }

    // 3. Lần ngược từ đích về nguồn để có đường đi
    final duong = <String>[den];
    while (duong.last != tu) {
      duong.add(truoc[duong.last]!);
    }
    return DuongDi(duong.reversed.toList(), khoangCach[den]!);
  }

  double _doDai(String a, String b) {
    for (final (v, d) in _ke[a] ?? const <(String, double)>[]) {
      if (v == b) return d;
    }
    return 0;
  }

  /// Tuyến còn lại để người dùng so sánh với [d].
  /// - Nếu [d] chưa phải đường ngắn nhất: trả về đường ngắn nhất.
  /// - Nếu [d] đã ngắn nhất: lần lượt "đóng" từng lối đi của nó rồi chạy lại Dijkstra, lấy
  ///   đường ngắn nhất trong số những đường khác hẳn (ít nhất 30% quãng đường không trùng) và
  ///   chậm hơn thấy rõ (từ 10 m); không có thì mới lấy đường gần bằng.
  /// Trả về null khi không có đường nào khác đáng đi (dài hơn cả 3 lần lẫn 60 m thì bỏ).
  DuongDi? duongKhac(DuongDi d) {
    if (d.nut.length < 2) return null;
    final tu = d.nut.first, den = d.nut.last;
    final nhanh = timDuong(tu, den);
    if (nhanh != null && nhanh.tongMet < d.tongMet - 0.5) return nhanh;

    final canh = {for (var i = 1; i < d.nut.length; i++) _khoa(d.nut[i - 1], d.nut[i])};
    DuongDi? tot, ganBang;
    for (var i = 1; i < d.nut.length; i++) {
      final k = timDuong(tu, den, cam: (d.nut[i - 1], d.nut[i]));
      if (k == null || k.tongMet > max(d.tongMet * 3, d.tongMet + 60)) continue;
      final roRang = k.tongMet >= d.tongMet + 10;
      final cu = roRang ? tot : ganBang;
      if (cu != null && k.tongMet >= cu.tongMet) continue;
      var trung = 0.0;
      for (var j = 1; j < k.nut.length; j++) {
        if (canh.contains(_khoa(k.nut[j - 1], k.nut[j]))) trung += _doDai(k.nut[j - 1], k.nut[j]);
      }
      if (trung <= d.tongMet * 0.7) roRang ? tot = k : ganBang = k;
    }
    return tot ?? ganBang;
  }

  static String _khoa(String a, String b) => a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';

  /// Đặc điểm để phân biệt hai tuyến: "Thang máy A", "Cầu thang bộ B, cầu nối tầng 2"…
  String dacDiem(DuongDi d) {
    final qua = [for (final m in d.nut) khu[m]!];
    final y = <String>{};
    for (var i = 1; i < qua.length; i++) {
      final a = qua[i - 1], b = qua[i];
      if (a.tang != b.tang) {
        y.add(y.isEmpty ? b.ten : _thuong(b.ten));
      } else if (a.toa != b.toa) {
        y.add('${y.isEmpty ? 'Cầu' : 'cầu'} nối tầng ${a.tang}');
      }
    }
    if (y.isNotEmpty) return y.join(', ');
    return qua.any((k) => k.ten == 'Hành lang phụ') ? 'Qua hành lang phụ' : 'Hành lang chính';
  }

  /// Vị trí sau khi đã đi [met] mét trên đường [d].
  ViTri viTri(DuongDi d, double met) {
    var con = met;
    for (var i = 1; i < d.nut.length; i++) {
      final a = khu[d.nut[i - 1]]!, b = khu[d.nut[i]]!;
      final dai = _doDai(a.ma, b.ma);
      if (con < dai) {
        final t = con <= 0 ? 0.0 : con / dai;
        return ViTri(t < 0.5 ? a.tang : b.tang, Offset.lerp(a.cua, b.cua, t)!, i - 1);
      }
      con -= dai;
    }
    final cuoi = khu[d.nut.last]!;
    return ViTri(cuoi.tang, cuoi.cua, max(0, d.nut.length - 1));
  }

  /// Quãng đường từ đầu tuyến tới nút thứ [i].
  double metToiNut(DuongDi d, int i) {
    var m = 0.0;
    for (var j = 1; j <= i && j < d.nut.length; j++) {
      m += _doDai(d.nut[j - 1], d.nut[j]);
    }
    return m;
  }

  /// Phần còn lại của tuyến, tính từ nút thứ [i].
  DuongDi conLai(DuongDi d, int i) =>
      DuongDi(d.nut.sublist(min(i, d.nut.length - 1)), d.tongMet - metToiNut(d, i));

  /// Hướng dẫn bằng lời.
  List<String> huongDan(DuongDi d) => [for (final b in cacBuoc(d)) b.loi];

  /// Chia đường đi thành các bước: đi thẳng, rẽ trái / phải, đi thang.
  List<BuocDi> cacBuoc(DuongDi d) {
    if (d.nut.length < 2) return const [BuocDi('Bạn đang ở ngay khu này.', 0, 0)];

    // 1. Gộp các cạnh liền nhau cùng hướng (hoặc cùng đi thang) thành một chặng
    final chang = <_Chang>[];
    var met = 0.0;
    for (var i = 1; i < d.nut.length; i++) {
      final a = khu[d.nut[i - 1]]!, b = khu[d.nut[i]]!;
      final doiTang = a.tang != b.tang;
      final v = b.cua - a.cua;
      final huong = doiTang || v.distance == 0 ? Offset.zero : v / v.distance;
      final sau = met + _doDai(a.ma, b.ma);
      final cu = chang.lastOrNull;
      if (cu != null && cu.doiTang == doiTang && (cu.huong - huong).distance < 0.1) {
        cu
          ..cuoi = b
          ..den = sau;
      } else {
        chang.add(_Chang(a, b, huong, doiTang, met, sau));
      }
      met = sau;
    }

    // 2. Viết thành lời
    final kq = <BuocDi>[];
    for (var i = 0; i < chang.length; i++) {
      final c = chang[i];
      if (c.doiTang) {
        final bo = c.dau.laCauThang;
        kq.add(BuocDi(
          'Đi ${_thuong(c.dau.ten)} ${c.cuoi.tang > c.dau.tang ? 'lên' : 'xuống'} tầng ${c.cuoi.tang}.',
          c.tu,
          c.den,
          laThangMay: !bo,
          laCauThang: bo,
        ));
        continue;
      }
      final truoc = i > 0 && !chang[i - 1].doiTang ? chang[i - 1] : null;
      final sau = i + 1 < chang.length && !chang[i + 1].doiTang ? chang[i + 1] : null;
      final toi = _tenMoc(c.cuoi, laDich: i == chang.length - 1);

      // Đoạn ngắn từ cửa phòng / cửa thang ra hành lang: gộp với chặng sau
      if (truoc == null && sau != null && !c.dau.laHanhLang && c.den - c.tu <= 3.5) {
        final ra = c.dau.laThangMay
            ? 'Ra khỏi thang máy'
            : c.dau.laCauThang
            ? 'Ra khỏi cầu thang'
            : 'Ra hành lang';
        final sauLaCuoi = !sau.cuoi.laHanhLang && sau.den - sau.tu <= 3.5;
        kq.add(sauLaCuoi
            ? BuocDi('$ra, ${_re(c, sau)} là tới ${_tenMoc(sau.cuoi, laDich: i + 1 == chang.length - 1)}.', c.tu, sau.den)
            : BuocDi('$ra, ${_re(c, sau)}, đi thẳng ${(sau.den - sau.tu).round()} m${_sangToa(sau)}.', c.tu, sau.den));
        i++;
        continue;
      }
      if (truoc == null) {
        kq.add(BuocDi(
          'Đi thẳng ${(c.den - c.tu).round()} m${_sangToa(c)}${toi == null ? '' : ' tới $toi'}.',
          c.tu,
          c.den,
        ));
        continue;
      }
      final re = _hoa(_re(truoc, c));
      if (toi != null && c.den - c.tu <= 3.5) {
        kq.add(BuocDi('$re là tới $toi.', c.tu, c.den));
      } else {
        final phu = c.cuoi.ten == 'Hành lang phụ' && c.dau.ten != 'Hành lang phụ';
        kq.add(BuocDi(
          '$re, đi thẳng ${(c.den - c.tu).round()} m${_sangToa(c)}${toi != null ? ' tới $toi' : phu && c.dau.toa == c.cuoi.toa ? ' sang hành lang phụ' : ''}.',
          c.tu,
          c.den,
        ));
      }
    }
    return kq;
  }

  static String? _tenMoc(KhuVuc k, {required bool laDich}) => k.laHanhLang
      ? null
      : k.laThangMay || k.laCauThang
      ? _thuong(k.ten)
      : laDich
      ? k.ten
      : null;

  /// Trục y của sơ đồ hướng xuống nên tích có hướng dương nghĩa là rẽ phải.
  static String _re(_Chang a, _Chang b) =>
      a.huong.dx * b.huong.dy - a.huong.dy * b.huong.dx > 0 ? 'rẽ phải' : 'rẽ trái';

  static String _sangToa(_Chang c) =>
      c.dau.toa == c.cuoi.toa ? '' : ' qua cầu nối sang ${c.cuoi.toa}';

  static String _thuong(String s) => s[0].toLowerCase() + s.substring(1);

  static String _hoa(String s) => s[0].toUpperCase() + s.substring(1);

  /// Khu (không phải hành lang) chứa điểm chạm trên tầng đang xem.
  KhuVuc? khuTaiDiem(int tang, Offset diem) {
    for (final k in khuCuaTang(tang)) {
      if (k.khung != null && k.khung!.contains(diem)) return k;
    }
    return null;
  }
}

/// Một chặng đi thẳng (hoặc đi thang) dùng khi chia bước chỉ dẫn.
class _Chang {
  final KhuVuc dau;
  KhuVuc cuoi;
  final Offset huong;
  final bool doiTang;
  final double tu;
  double den;

  _Chang(this.dau, this.cuoi, this.huong, this.doiTang, this.tu, this.den);
}

/// Bản đồ một tầng, phóng to và kéo được bằng tay: đường đang chọn (chỉ phần CHƯA đi), tuyến
/// khác vẽ mờ bên dưới, chấm "Bạn đang ở đây" và ghim điểm đến.
/// Khi [bamTheo] thì khung nhìn đi theo chấm vị trí, cho tới khi người dùng tự kéo bản đồ.
class BanDoTang extends StatefulWidget {
  final SoDoBenhVien soDo;
  final int tang;
  final DuongDi? duong;
  final double daDi; // số mét đã đi trên [duong]; phần này không vẽ nữa
  final DuongDi? khac;
  final bool duongLaNhanh; // [duong] là tuyến nhanh nhất (quyết định màu của hai tuyến)
  final String? nhanDuong, nhanKhac; // nhãn gắn trên hai tuyến, VD "Nhanh nhất"
  final String? maTu;
  final String? maDen;
  final String? nhanDen; // VD "Phòng 215" thay cho tên khu phòng khám
  final bool bamTheo;
  final ValueChanged<KhuVuc>? onChamKhu;

  const BanDoTang({
    super.key,
    required this.soDo,
    required this.tang,
    this.duong,
    this.daDi = 0,
    this.khac,
    this.duongLaNhanh = true,
    this.nhanDuong,
    this.nhanKhac,
    this.maTu,
    this.maDen,
    this.nhanDen,
    this.bamTheo = false,
    this.onChamKhu,
  });

  static const rongLuoi = 200.0;
  static const caoLuoi = 140.0;

  @override
  State<BanDoTang> createState() => _BanDoTangState();
}

class _BanDoTangState extends State<BanDoTang> with SingleTickerProviderStateMixin {
  final _nhin = TransformationController();
  late final _hoatHinh = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  )..addListener(_chayHoatHinh);
  Matrix4Tween? _tween;
  Size? _khung;
  bool _tuKeo = false; // người dùng đã tự kéo / phóng bản đồ

  @override
  void dispose() {
    _hoatHinh.dispose();
    _nhin.dispose();
    super.dispose();
  }

  void _chayHoatHinh() {
    final t = _tween;
    if (t != null) _nhin.value = t.transform(Curves.easeOut.transform(_hoatHinh.value));
  }

  // Bản đồ nằm giữa khung: 1 ô lưới = _s px khi chưa phóng
  double get _s => _khung!.width / BanDoTang.rongLuoi;
  Offset get _le => Offset(0, (_khung!.height - BanDoTang.caoLuoi * _s) / 2);

  @override
  void didUpdateWidget(covariant BanDoTang cu) {
    super.didUpdateWidget(cu);
    if (_khung == null) return;
    final doiTuyen = !identical(cu.duong, widget.duong);
    if (doiTuyen || cu.tang != widget.tang || cu.bamTheo != widget.bamTheo) {
      _tuKeo = false;
      _canKhung();
    } else if (widget.bamTheo && !_tuKeo && cu.daDi != widget.daDi && !_hoatHinh.isAnimating) {
      _nhin.value = _maTran(_viTri ?? _giuaTang, _nhin.value.getMaxScaleOnAxis());
    }
  }

  Offset get _giuaTang => const Offset(BanDoTang.rongLuoi / 2, BanDoTang.caoLuoi / 2);

  Offset? get _viTri {
    final d = widget.duong;
    if (d == null) return null;
    final v = widget.soDo.viTri(d, widget.daDi);
    return v.tang == widget.tang ? v.diem : null;
  }

  /// Khung nhìn: đang đi thì phóng to quanh vị trí; còn lại thì vừa đủ cả hai tuyến trên tầng này.
  void _canKhung({bool ngay = false}) {
    final Matrix4 dich;
    final vt = _viTri;
    if (widget.bamTheo && vt != null) {
      dich = _maTran(vt, 2.2);
    } else {
      final diem = [
        for (final d in [widget.duong, widget.khac])
          if (d != null)
            for (final m in d.nut)
              if (widget.soDo.khu[m] case final k? when k.tang == widget.tang) k.cua,
      ];
      if (diem.isEmpty) {
        dich = Matrix4.identity();
      } else {
        var o = Rect.fromPoints(diem.first, diem.first);
        for (final d in diem) {
          o = o.expandToInclude(Rect.fromPoints(d, d));
        }
        o = o.inflate(24); // chừa chỗ để thấy tên phòng hai bên
        final to = min(_khung!.width / (o.width * _s), _khung!.height / (o.height * _s));
        dich = _maTran(o.center, to.clamp(1.0, 2.2));
      }
    }
    if (ngay) {
      _nhin.value = dich;
    } else {
      _tween = Matrix4Tween(begin: _nhin.value.clone(), end: dich);
      _hoatHinh.forward(from: 0);
    }
  }

  /// Ma trận đưa điểm [tam] (toạ độ lưới) vào giữa khung với độ phóng [to], không để hở mép.
  Matrix4 _maTran(Offset tam, double to) {
    final k = _khung!;
    final p = (tam * _s + _le) * to;
    final x = (k.width / 2 - p.dx).clamp(k.width - k.width * to, 0.0);
    // Bản đồ thấp hơn khung thì đặt giữa, cao hơn thì chỉ kéo tới mép
    final tren = _le.dy * to, cao = BanDoTang.caoLuoi * _s * to;
    final y = cao <= k.height
        ? (k.height - cao) / 2 - tren
        : (k.height / 2 - p.dy).clamp(k.height - cao - tren, -tren);
    return Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(to, to, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, kt) {
        final moi = kt.biggest;
        if (moi != _khung) {
          final lanDau = _khung == null;
          _khung = moi;
          if (lanDau) {
            _canKhung(ngay: true);
          } else {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_tuKeo) _canKhung();
            });
          }
        }
        return Stack(
          children: [
            InteractiveViewer(
              transformationController: _nhin,
              minScale: 1,
              maxScale: 5,
              onInteractionStart: (_) {
                _hoatHinh.stop();
                if (!_tuKeo) setState(() => _tuKeo = true);
              },
              child: GestureDetector(
                onTapUp: widget.onChamKhu == null
                    ? null
                    : (e) {
                        final k = widget.soDo.khuTaiDiem(
                          widget.tang,
                          (e.localPosition - _le) / _s,
                        );
                        if (k != null) widget.onChamKhu!(k);
                      },
                child: CustomPaint(
                  size: moi,
                  painter: _VeTang(
                    soDo: widget.soDo,
                    tang: widget.tang,
                    duong: widget.duong,
                    daDi: widget.daDi,
                    khac: widget.khac,
                    duongLaNhanh: widget.duongLaNhanh,
                    nhanDuong: widget.nhanDuong,
                    nhanKhac: widget.nhanKhac,
                    maTu: widget.maTu,
                    maDen: widget.maDen,
                    nhanDen: widget.nhanDen,
                  ),
                ),
              ),
            ),
            if (_tuKeo)
              Positioned(
                right: 10,
                bottom: 10,
                child: Material(
                  color: Colors.white,
                  elevation: 3,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Về vị trí của tôi',
                    onPressed: () {
                      setState(() => _tuKeo = false);
                      _canKhung();
                    },
                    icon: const Icon(Icons.my_location_rounded, color: AppTheme.mauChinhDam),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VeTang extends CustomPainter {
  final SoDoBenhVien soDo;
  final int tang;
  final DuongDi? duong;
  final double daDi;
  final DuongDi? khac;
  final bool duongLaNhanh;
  final String? nhanDuong, nhanKhac;
  final String? maTu, maDen, nhanDen;

  _VeTang({
    required this.soDo,
    required this.tang,
    this.duong,
    this.daDi = 0,
    this.khac,
    this.duongLaNhanh = true,
    this.nhanDuong,
    this.nhanKhac,
    this.maTu,
    this.maDen,
    this.nhanDen,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / BanDoTang.rongLuoi;
    Offset p(Offset o) => o * s;

    // Khoảng sân quanh hai toà nhà
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE3EBF2));
    canvas.save();
    canvas.translate(0, (size.height - BanDoTang.caoLuoi * s) / 2);

    // Mặt bằng hai toà
    for (final (ten, trai) in [('TOÀ A', 1.0), ('TOÀ B', 101.0)]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(trai * s, 0, 98 * s, 126 * s),
          Radius.circular(4 * s),
        ),
        Paint()..color = const Color(0xFFF8FBFD),
      );
      _giua(canvas, ten, p(Offset(trai + 49, 4)), 98 * s,
          TextStyle(fontSize: 3.4 * s, fontWeight: FontWeight.w800, color: AppTheme.mauChuNhat));
    }

    // Hành lang chính của mỗi toà
    final matSan = Paint()..color = const Color(0xFFE1E9F0);
    for (final x in [50.0, 150.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB((x - 4) * s, 8 * s, (x + 4) * s, (tang == 1 && x == 50 ? 128 : 122) * s),
          Radius.circular(3 * s),
        ),
        matSan,
      );
    }
    // Hành lang phụ và cầu nối: vẽ theo các lối đi nối hai ngã rẽ
    final san = Paint()
      ..color = const Color(0xFFE1E9F0)
      ..strokeWidth = 5 * s
      ..strokeCap = StrokeCap.round;
    for (final (a, b) in soDo.hanhLangCuaTang(tang)) {
      if (a.cua.dx == b.cua.dx && a.cua.dx % 100 == 50) continue; // hành lang chính đã vẽ
      canvas.drawLine(p(a.cua), p(b.cua), san);
    }

    // Các khu
    for (final k in soDo.khuCuaTang(tang)) {
      final khung = k.khung;
      if (khung == null) continue;
      final laDen = k.ma == maDen, laTu = k.ma == maTu;
      final (nen, vien) = laDen
          ? (AppTheme.mauNhanNhat, AppTheme.mauNhan)
          : laTu
          ? (AppTheme.mauChinhNhat, AppTheme.mauChinh)
          : k.loai == 'cong'
          ? (AppTheme.mauChuDam, AppTheme.mauChuDam)
          : (Colors.white, const Color(0xFFDCE6EF));
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(khung.left * s, khung.top * s, khung.width * s, khung.height * s),
        Radius.circular(3.5 * s),
      );
      canvas.drawRRect(r, Paint()..color = nen);
      canvas.drawRRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = laDen || laTu ? 2 : 1
          ..color = vien,
      );
      // Ô nhỏ (thang máy, cầu thang, nhà vệ sinh): biểu tượng + tên ngắn
      final bieuTuong = switch (k.loai) {
        'thang_may' => Icons.elevator_outlined,
        'cau_thang' => Icons.stairs_outlined,
        'wc' => Icons.wc_rounded,
        _ => null,
      };
      if (bieuTuong != null) {
        final mau = laDen || laTu ? vien : AppTheme.mauChuNhat;
        final giua = Offset(khung.center.dx * s, khung.center.dy * s);
        _giua(canvas, String.fromCharCode(bieuTuong.codePoint), giua - Offset(0, 2 * s), khung.width * s,
            TextStyle(fontFamily: bieuTuong.fontFamily, fontSize: 7 * s, color: mau));
        _giua(canvas, k.loai == 'wc' ? 'WC' : k.ten.replaceFirst(' bộ', ''), giua + Offset(0, 4.5 * s), khung.width * s,
            TextStyle(fontSize: 2.9 * s, fontWeight: FontWeight.w600, color: mau));
        continue;
      }
      final ten = laDen && nhanDen != null ? nhanDen! : k.ten;
      final chu = k.loai == 'cong'
          ? Colors.white
          : laDen
          ? const Color(0xFF8E2160)
          : laTu
          ? AppTheme.mauChinhDam
          : AppTheme.mauChuDam;
      _chu(
        canvas,
        ten,
        Offset(khung.left * s + 2.5 * s, khung.top * s + 2.5 * s),
        khung.width * s - 5 * s,
        TextStyle(fontSize: 4.4 * s, fontWeight: FontWeight.w700, color: chu, height: 1.2),
        dong: khung.height < 16 ? 1 : 2,
      );
      final moTa = laDen && nhanDen != null ? k.ten : k.moTa;
      if (moTa.isNotEmpty && khung.height >= 16) {
        _chu(
          canvas,
          moTa,
          Offset(khung.left * s + 2.5 * s, khung.top * s + 14.5 * s),
          khung.width * s - 5 * s,
          TextStyle(fontSize: 3.4 * s, color: chu.withValues(alpha: 0.7), height: 1.2),
        );
      }
    }

    // Tuyến khác (mờ, nét đứt) rồi tới tuyến đang chọn (đậm, viền trắng), chỉ vẽ phần chưa đi
    final mauDuong = duongLaNhanh ? mauTuyenNhanh : mauTuyenCham;
    final mauKhac = duongLaNhanh ? mauTuyenCham : mauTuyenNhanh;
    final k = khac;
    if (k != null) {
      final but = Paint()
        ..color = mauKhac
        ..strokeWidth = 1.7 * s
        ..strokeCap = StrokeCap.round;
      for (final (a, b) in _doan(k, 0)) {
        _netDut(canvas, p(a), p(b), but, 1.6 * s, 3 * s);
      }
    }
    final d = duong;
    if (d != null && d.nut.length > 1) {
      final doan = _doan(d, daDi).toList();
      for (final (mau, rong) in [(Colors.white, 4.0), (mauDuong, 2.5)]) {
        final but = Paint()
          ..color = mau
          ..strokeWidth = rong * s
          ..strokeCap = StrokeCap.round;
        for (final (a, b) in doan) {
          canvas.drawLine(p(a), p(b), but);
        }
      }
    }

    // Vị trí hiện tại và ghim điểm đến
    final tu = soDo.khu[maTu];
    final viTri = d != null && d.nut.length > 1
        ? soDo.viTri(d, daDi)
        : tu == null
        ? null
        : ViTri(tu.tang, tu.cua, 0);
    if (viTri != null && viTri.tang == tang) {
      final o = p(viTri.diem);
      canvas.drawCircle(o, 6 * s, Paint()..color = AppTheme.mauChinh.withValues(alpha: 0.2));
      canvas.drawCircle(o, 3.4 * s, Paint()..color = Colors.white);
      canvas.drawCircle(o, 2.5 * s, Paint()..color = AppTheme.mauChinhDam);
    }
    final den = soDo.khu[maDen];
    if (den != null && den.tang == tang && den.ma != maTu) {
      final o = p(den.cua);
      final ghim = Path()
        ..moveTo(o.dx, o.dy)
        ..cubicTo(o.dx - 7 * s, o.dy - 8 * s, o.dx - 5 * s, o.dy - 14 * s, o.dx, o.dy - 14 * s)
        ..cubicTo(o.dx + 5 * s, o.dy - 14 * s, o.dx + 7 * s, o.dy - 8 * s, o.dx, o.dy)
        ..close();
      canvas.drawPath(ghim, Paint()..color = AppTheme.mauNhan);
      canvas.drawCircle(Offset(o.dx, o.dy - 9.5 * s), 1.8 * s, Paint()..color = Colors.white);
    }
    // Nhãn đặt ở đoạn dài nhất mà hai tuyến không đi chung
    if (d != null && k != null) {
      final a = _doan(d, daDi).toList(), b = _doan(k, 0).toList();
      _nhanTuyen(canvas, s, nhanKhac, mauKhac, b, a);
      _nhanTuyen(canvas, s, nhanDuong, mauDuong, a, b);
    }
    canvas.restore();
  }

  void _nhanTuyen(
    Canvas canvas,
    double s,
    String? nhan,
    Color mau,
    List<(Offset, Offset)> tuyen,
    List<(Offset, Offset)> kia,
  ) {
    if (nhan == null) return;
    final rieng = [
      for (final (a, b) in tuyen)
        if (!kia.any((k) => k.$2 == b && (k.$1 - a).distance < (b - a).distance + 0.01)) (a, b),
    ];
    // Gộp các đoạn thẳng hàng liền nhau rồi lấy đoạn dài nhất
    (Offset, Offset)? dai;
    for (var i = 0; i < rieng.length; i++) {
      final dau = rieng[i].$1;
      var cuoi = rieng[i].$2;
      while (i + 1 < rieng.length &&
          rieng[i + 1].$1 == cuoi &&
          (rieng[i + 1].$2.dx == dau.dx || rieng[i + 1].$2.dy == dau.dy)) {
        cuoi = rieng[++i].$2;
      }
      if (dai == null || (cuoi - dau).distance > (dai.$2 - dai.$1).distance) dai = (dau, cuoi);
    }
    if (dai == null || (dai.$2 - dai.$1).distance < 6) return;
    final tp = TextPainter(
      text: TextSpan(
        text: nhan,
        style: TextStyle(fontSize: 4 * s, fontWeight: FontWeight.w800, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final o = (dai.$1 + dai.$2) / 2 * s;
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(center: o, width: tp.width + 5 * s, height: tp.height + 2.4 * s),
      Radius.circular(3 * s),
    );
    canvas.drawRRect(r.inflate(0.7 * s), Paint()..color = Colors.white);
    canvas.drawRRect(r, Paint()..color = mau);
    tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
  }

  /// Các đoạn thẳng của tuyến [d] nằm trên tầng đang vẽ, bỏ [boQua] mét đầu.
  Iterable<(Offset, Offset)> _doan(DuongDi d, double boQua) sync* {
    final vt = soDo.viTri(d, boQua);
    for (var i = vt.canh; i + 1 < d.nut.length; i++) {
      final a = soDo.khu[d.nut[i]]!, b = soDo.khu[d.nut[i + 1]]!;
      if (a.tang != tang || b.tang != tang) continue;
      yield (i == vt.canh ? vt.diem : a.cua, b.cua);
    }
  }

  void _giua(Canvas c, String text, Offset tam, double rong, TextStyle kieu) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: kieu),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 1,
    )..layout(maxWidth: rong);
    tp.paint(c, tam - Offset(tp.width / 2, tp.height / 2));
  }

  void _netDut(Canvas c, Offset a, Offset b, Paint but, double dai, double cach) {
    final tong = (b - a).distance;
    if (tong == 0) return;
    final huong = (b - a) / tong;
    var t = 0.0;
    while (t < tong) {
      final cuoi = min(t + dai, tong);
      c.drawLine(a + huong * t, a + huong * cuoi, but);
      t += dai + cach;
    }
  }

  void _chu(Canvas c, String text, Offset o, double rong, TextStyle kieu, {int dong = 2}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: kieu),
      textDirection: TextDirection.ltr,
      maxLines: dong,
      ellipsis: '…',
    )..layout(maxWidth: max(0, rong));
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant _VeTang old) =>
      old.tang != tang ||
      old.duong != duong ||
      old.daDi != daDi ||
      old.khac != khac ||
      old.duongLaNhanh != duongLaNhanh ||
      old.nhanDuong != nhanDuong ||
      old.nhanKhac != nhanKhac ||
      old.maTu != maTu ||
      old.maDen != maDen;
}
