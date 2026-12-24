import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:sensors_plus/sensors_plus.dart' show AccelerometerEvent;

import '../../core/app_theme.dart';
import '../../core/giong_noi.dart';
import 'dan_duong.dart';
import 'dich_vu_cls.dart';
import 'so_do.dart';

/// Sơ đồ bệnh viện: vẽ hai tuyến từ [maTu] tới [maDen] (nhanh nhất và một đường khác), rồi dẫn
/// đường: vị trí tiến dần theo bước chân, đoạn đã đi biến mất khỏi sơ đồ, đọc to từng bước.
/// Chạm vào khu bạn đang đứng để đặt lại vị trí. Có nút "Tôi đã đến" khi [coNutDaDen]
/// (màn hình trả về true nếu người dùng bấm nút đó).
class ManHinhSoDo extends StatefulWidget {
  final String maTu;
  final String maDen;
  final String? nhanDen; // VD "Phòng 215"
  final String? viec; // VD "Chụp X-quang ngực thẳng"
  final bool coNutDaDen;

  const ManHinhSoDo({
    super.key,
    required this.maTu,
    required this.maDen,
    this.nhanDen,
    this.viec,
    this.coNutDaDen = false,
  });

  @override
  State<ManHinhSoDo> createState() => _ManHinhSoDoState();
}

enum _CheDo { xem, dangDi, moPhong }

class _ManHinhSoDoState extends State<ManHinhSoDo> with SingleTickerProviderStateMixin {
  static const _metMoiBuoc = 0.6; // bước chân người đi khám, ngắn hơn đi bộ thường
  static const _tocDoMoPhong = 5.0; // mét / giây

  late Future<SoDoBenhVien> _soDo = DichVuCls.soDo();
  DanDuong? _dd;
  int? _tangXem; // người dùng tự chọn tầng để xem; null = theo vị trí hiện tại
  var _cheDo = _CheDo.xem;
  bool _docTo = true;
  String? _loiVuaDoc;
  int? _tangVuaQua;

  StreamSubscription<AccelerometerEvent>? _camBien;
  late final Ticker _dongHo = createTicker(_moPhongTiep);
  Duration _lucTruoc = Duration.zero;

  @override
  void dispose() {
    _camBien?.cancel();
    _dongHo.dispose();
    _dd?.dispose();
    if (_loiVuaDoc != null) GiongNoi.doc('');
    super.dispose();
  }

  DanDuong _layDanDuong(SoDoBenhVien soDo) =>
      _dd ??= DanDuong(soDo, widget.maTu, widget.maDen)..addListener(_doiViTri);

  /// Vị trí thay đổi: đọc bước mới, tự chuyển sang tầng đang đứng, tới nơi thì dừng.
  void _doiViTri() {
    if (!mounted) return;
    final dd = _dd!;
    if (dd.tang != _tangVuaQua) {
      _tangVuaQua = dd.tang;
      _tangXem = null;
    }
    if (_cheDo != _CheDo.xem) {
      if (dd.daDen) {
        _noi('Bạn đã đến ${_tenDen(dd.soDo)}.');
        _dung();
      } else {
        _noi(dd.buocHienTai!.loi);
      }
    }
    setState(() {});
  }

  void _noi(String cau) {
    if (cau == _loiVuaDoc) return;
    _loiVuaDoc = cau;
    if (_docTo) GiongNoi.doc(cau.replaceAll('·', ','));
  }

  String _tenDen(SoDoBenhVien soDo) => widget.nhanDen ?? soDo.khu[widget.maDen]?.ten ?? '';

  void _bao(String s) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(s), duration: const Duration(seconds: 3)));

  void _batDauDi() {
    setState(() {
      _cheDo = _CheDo.dangDi;
      _tangXem = null;
      _loiVuaDoc = null;
    });
    _camBien = DemBuoc.nghe(
      coBuoc: () => _dd!.tien(_metMoiBuoc),
      loi: () {
        if (mounted) _bao('Máy không đếm được bước chân. Bạn bấm "Xong bước này" khi tới mốc nhé.');
      },
    );
    _doiViTri();
  }

  void _batMoPhong() {
    setState(() {
      _cheDo = _CheDo.moPhong;
      _tangXem = null;
      _loiVuaDoc = null;
      _lucTruoc = Duration.zero;
    });
    _dongHo.start();
    _doiViTri();
  }

  void _moPhongTiep(Duration luc) {
    final giay = (luc - _lucTruoc).inMicroseconds / 1e6;
    _lucTruoc = luc;
    _dd!.tien(min(giay, 0.1) * _tocDoMoPhong, quaThangMay: true);
  }

  void _dung() {
    _camBien?.cancel();
    _camBien = null;
    _dongHo.stop();
    _cheDo = _CheDo.xem;
  }

  /// Kéo, phóng bản đồ dễ chạm nhầm nên hỏi lại trước khi đặt vị trí.
  Future<void> _hoiViTri(KhuVuc k) async {
    final dongY = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(k.ten),
        content: Text('${k.toa}, tầng ${k.tang}. Bạn đang đứng ở đây?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Không')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đúng, vẽ lại đường'),
          ),
        ],
      ),
    );
    if (dongY == true && mounted) _datViTri(k);
  }

  void _datViTri(KhuVuc k) {
    _dung();
    _tangXem = null;
    _dd!.datViTri(k.ma);
    _bao('Đã đặt vị trí của bạn: ${k.ten}. Đường đi được vẽ lại.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sơ đồ bệnh viện')),
      body: FutureBuilder<SoDoBenhVien>(
        future: _soDo,
        builder: (_, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${snap.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => setState(() => _soDo = DichVuCls.soDo()),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }
          final soDo = snap.data;
          if (soDo == null) return const Center(child: CircularProgressIndicator());
          return _noiDung(soDo);
        },
      ),
    );
  }

  Widget _noiDung(SoDoBenhVien soDo) {
    final chu = Theme.of(context).textTheme;
    final dd = _layDanDuong(soDo);
    final duong = dd.duong;
    final den = soDo.khu[widget.maDen];
    final tangCoDuong = {
      if (duong != null) for (final m in duong.nut) soDo.khu[m]!.tang,
    };
    final tang = _tangXem ?? dd.tang ?? soDo.khu[widget.maTu]?.tang ?? 1;
    final tenDen = _tenDen(soDo);
    final dangDi = _cheDo != _CheDo.xem;

    return Column(
      children: [
        // Chọn tầng
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            children: [
              for (final t in soDo.cacTang)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('Tầng $t'),
                    selected: t == tang,
                    avatar: tangCoDuong.contains(t) && t != tang
                        ? const Icon(Icons.route, size: 16, color: AppTheme.mauChinh)
                        : null,
                    onSelected: (_) => setState(() => _tangXem = t),
                  ),
                ),
            ],
          ),
        ),
        if (dangDi && dd.buocHienTai != null) _bangChiDan(dd),
        if (duong != null && !dd.daDen)
          Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: _haiTuyen(dd)),
        Expanded(
          child: ClipRect(
            child: BanDoTang(
              soDo: soDo,
              tang: tang,
              duong: duong,
              daDi: dd.daDi,
              khac: dd.khac,
              duongLaNhanh: dd.dangDiNhanhNhat,
              nhanDuong: _nhan(dd.dangDiNhanhNhat, dd),
              nhanKhac: _nhan(!dd.dangDiNhanhNhat, dd),
              maTu: duong?.nut.first ?? widget.maTu,
              maDen: widget.maDen,
              nhanDen: widget.nhanDen,
              bamTheo: dangDi,
              onChamKhu: _hoiViTri,
            ),
          ),
        ),
        // Thẻ điểm đến
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppTheme.mauNhanNhat,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.place_rounded, color: AppTheme.mauNhan),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.viec == null ? tenDen : '$tenDen · ${widget.viec}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: chu.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            duong == null
                                ? 'Không tìm được đường đi'
                                : dd.daDen
                                ? 'Bạn đang ở khu này'
                                : 'Tầng ${den?.tang} · còn ${dd.conLai.ceil()} m · khoảng ${thoiGianDi(dd.conLai)}',
                            style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                          ),
                        ],
                      ),
                    ),
                    if (duong != null)
                      IconButton(
                        tooltip: 'Các bước đi',
                        onPressed: () => _xemCacBuoc(dd),
                        icon: const Icon(Icons.format_list_numbered_rounded),
                      ),
                  ],
                ),
                if (duong != null && !dd.daDen) ...[
                  const SizedBox(height: 12),
                  _nutDieuKhien(dd),
                ],
                if (widget.coNutDaDen && !dangDi) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.mauNhan,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.where_to_vote_rounded),
                    label: const Text('Tôi đã đến nơi'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Danh sách đầy đủ các bước, mở từ thẻ điểm đến.
  void _xemCacBuoc(DanDuong dd) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final chu = Theme.of(ctx).textTheme;
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Text('Các bước đi', style: chu.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (final (i, b) in dd.cacBuoc.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: AppTheme.mauChinhNhat,
                      child: i < dd.chiSoBuoc || dd.daDen
                          ? const Icon(Icons.check_rounded, size: 15, color: AppTheme.mauChinh)
                          : Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.mauChinh,
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(b.loi, style: chu.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(
              'Vị trí được ước lượng theo bước chân. Nếu lệch, chạm vào khu bạn đang đứng trên '
              'sơ đồ để vẽ lại đường.',
              style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
            ),
          ],
        ),
      );
    },
  );

  String _nhan(bool nhanh, DanDuong dd) => nhanh
      ? 'Nhanh nhất'
      : soSanhTuyen(max(dd.metTuyenKhac, dd.conLai), min(dd.metTuyenKhac, dd.conLai));

  /// Hai thẻ tuyến đường: tuyến nhanh nhất đứng trước, tuyến đang chọn viền xanh.
  Widget _haiTuyen(DanDuong dd) {
    final duong = dd.duong!, khac = dd.khac;
    final canh = dd.soDo.viTri(duong, dd.daDi).canh;
    final chon = _TheTuyen(
      nhanhNhat: dd.dangDiNhanhNhat,
      dangChon: true,
      met: dd.conLai,
      metKia: khac == null ? null : dd.metTuyenKhac,
      dacDiem: dd.soDo.dacDiem(dd.soDo.conLai(duong, canh)),
    );
    if (khac == null) {
      return Row(children: [Expanded(child: chon)]);
    }
    final kia = _TheTuyen(
      nhanhNhat: !dd.dangDiNhanhNhat,
      dangChon: false,
      met: dd.metTuyenKhac,
      metKia: dd.conLai,
      dacDiem: dd.soDo.dacDiem(khac),
      onTap: () {
        dd.doiTuyen();
        if (_cheDo == _CheDo.xem) setState(() => _tangXem = null);
      },
    );
    final (truoc, sau) = dd.dangDiNhanhNhat ? (chon, kia) : (kia, chon);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Expanded(child: truoc), const SizedBox(width: 10), Expanded(child: sau)],
      ),
    );
  }

  /// Dải chỉ dẫn bước hiện tại, hiện trong lúc đang đi.
  Widget _bangChiDan(DanDuong dd) {
    final b = dd.buocHienTai!;
    final con = (b.den - max(b.tu, dd.daDi)).ceil();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppTheme.mauChinhDam,
        borderRadius: BorderRadius.circular(AppTheme.boGocThe),
      ),
      child: Row(
        children: [
          Icon(
            b.laThangMay
                ? Icons.elevator_rounded
                : b.laCauThang
                ? Icons.stairs_rounded
                : b.loi.contains(RegExp('[Rr]ẽ trái'))
                ? Icons.turn_left_rounded
                : b.loi.contains(RegExp('[Rr]ẽ phải'))
                ? Icons.turn_right_rounded
                : Icons.straight_rounded,
            color: Colors.white,
            size: 30,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.loi,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                Text(
                  b.laThangMay && _cheDo == _CheDo.dangDi
                      ? 'Ra khỏi thang máy thì bấm "Xong bước này"'
                      : 'Còn $con m của bước này',
                  style: const TextStyle(color: Color(0xFFD6ECF8), fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _docTo ? 'Tắt giọng đọc' : 'Bật giọng đọc',
            onPressed: () {
              setState(() => _docTo = !_docTo);
              GiongNoi.doc(_docTo ? b.loi : '');
            },
            icon: Icon(
              _docTo ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _nutDieuKhien(DanDuong dd) {
    final kieu = OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46));
    final kieuDam = FilledButton.styleFrom(minimumSize: const Size.fromHeight(46));
    final (trai, phai) = switch (_cheDo) {
      _CheDo.xem => (
        OutlinedButton.icon(
          style: kieu,
          onPressed: _batMoPhong,
          icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
          label: const Text('Mô phỏng'),
        ),
        FilledButton.icon(
          style: kieuDam,
          onPressed: _batDauDi,
          icon: const Icon(Icons.directions_walk_rounded, size: 20),
          label: const Text('Bắt đầu đi'),
        ),
      ),
      _CheDo.dangDi => (
        OutlinedButton(
          style: kieu,
          onPressed: () => setState(_dung),
          child: const Text('Dừng'),
        ),
        FilledButton(
          style: kieuDam,
          onPressed: dd.xongBuoc,
          child: const Text('Xong bước này'),
        ),
      ),
      _CheDo.moPhong => (
        OutlinedButton(
          style: kieu,
          onPressed: () => setState(_dung),
          child: const Text('Dừng mô phỏng'),
        ),
        null,
      ),
    };
    return Row(
      children: [
        Expanded(child: trai),
        if (phai != null) ...[const SizedBox(width: 10), Expanded(child: phai)],
      ],
    );
  }
}

/// Thẻ tóm tắt một tuyến đường: nhãn, quãng đường, thời gian, đặc điểm.
class _TheTuyen extends StatelessWidget {
  final bool nhanhNhat;
  final bool dangChon;
  final double met;
  final double? metKia; // quãng đường của tuyến còn lại, để so sánh
  final String dacDiem;
  final VoidCallback? onTap;

  const _TheTuyen({
    required this.nhanhNhat,
    required this.dangChon,
    required this.met,
    required this.dacDiem,
    this.metKia,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    final mau = nhanhNhat ? mauTuyenNhanh : mauTuyenCham;
    final kia = metKia;
    return Material(
      color: dangChon ? Color.lerp(Colors.white, mau, 0.09) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.boGoc),
        side: BorderSide(
          color: dangChon ? mau : AppTheme.mauVien,
          width: dangChon ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.boGoc),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nhanhNhat || kia == null
                    ? 'Nhanh nhất'
                    : soSanhTuyen(met, kia),
                style: chu.labelMedium?.copyWith(color: mau, fontWeight: FontWeight.w800),
              ),
              Text(
                thoiGianDi(met),
                style: chu.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (kia != null) ...[
                const SizedBox(height: 4),
                // Thanh dài ngắn theo quãng đường, để so hai tuyến bằng mắt
                FractionallySizedBox(
                  widthFactor: (met / max(met, kia)).clamp(0.05, 1),
                  child: Container(
                    height: 5,
                    decoration: ShapeDecoration(color: mau, shape: const StadiumBorder()),
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                '${met.ceil()} m · $dacDiem',
                style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
