import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/dinh_dang.dart';
import '../../core/widgets/the_trang.dart';
import '../can_lam_sang/man_hinh_so_do.dart';
import '../can_lam_sang/mo_hinh_cls.dart' show tienVnd;

/// Một dòng trên hoá đơn: tiền khám, một dịch vụ cận lâm sàng hoặc một loại thuốc.
class DongHoaDon {
  final String ten;
  final int soLuong;
  final String donVi;
  final int donGia;
  final int thanhTien;

  const DongHoaDon({
    required this.ten,
    required this.soLuong,
    required this.donVi,
    required this.donGia,
    required this.thanhTien,
  });

  factory DongHoaDon.tuJson(Map<String, dynamic> j) => DongHoaDon(
    ten: (j['ten'] as String?) ?? '',
    soLuong: (j['so_luong'] as num?)?.toInt() ?? 1,
    donVi: (j['don_vi'] as String?) ?? '',
    donGia: (j['don_gia'] as num?)?.toInt() ?? 0,
    thanhTien: (j['thanh_tien'] as num?)?.toInt() ?? 0,
  );
}

/// Hoá đơn của lượt khám (bảng hoa_don, hoặc bản tạm tính nếu chưa thanh toán). Đã trừ BHYT.
class HoaDon {
  final String loai; // cls | vien_phi
  final List<DongHoaDon> chiTiet;
  final int tongTien;
  final int mucHuong; // % BHYT chi trả (0 nếu không có thẻ / thẻ hết hạn)
  final int bhytChiTra;
  final int benhNhanTra;
  final bool daThanhToan;
  final DateTime? thoiDiem;

  const HoaDon({
    required this.loai,
    required this.chiTiet,
    required this.tongTien,
    required this.mucHuong,
    required this.bhytChiTra,
    required this.benhNhanTra,
    required this.daThanhToan,
    this.thoiDiem,
  });

  factory HoaDon.tuJson(Map<String, dynamic> j) => HoaDon(
    loai: (j['loai'] as String?) ?? '',
    chiTiet: [
      for (final d in (j['chi_tiet'] as List? ?? const []))
        DongHoaDon.tuJson(Map<String, dynamic>.from(d as Map)),
    ],
    tongTien: (j['tong_tien'] as num?)?.toInt() ?? 0,
    mucHuong: (j['muc_huong'] as num?)?.toInt() ?? 0,
    bhytChiTra: (j['bhyt_chi_tra'] as num?)?.toInt() ?? 0,
    benhNhanTra: (j['benh_nhan_tra'] as num?)?.toInt() ?? 0,
    daThanhToan: (j['da_thanh_toan'] as bool?) ?? false,
    thoiDiem: j['thoi_diem'] == null ? null : DateTime.tryParse(j['thoi_diem'] as String)?.toLocal(),
  );

  bool get rong => chiTiet.isEmpty || tongTien == 0;
}

class LoiHoaDon implements Exception {
  final String thongBao;
  const LoiHoaDon(this.thongBao);
  @override
  String toString() => thongBao;
}

class DichVuHoaDon {
  DichVuHoaDon._();

  static Future<HoaDon> xem(int luotKhamId, String loai) async {
    try {
      final j = await Api.get('/api/luot-kham/$luotKhamId/hoa-don', thamSo: {'loai': loai});
      return HoaDon.tuJson(Map<String, dynamic>.from(j as Map));
    } on LoiApi catch (e) {
      throw LoiHoaDon(e.thongBao);
    }
  }

  /// Thanh toán viện phí sau khám (mô phỏng). Trả về số tiền bệnh nhân trả.
  static Future<int> thanhToanVienPhi(int luotKhamId) async {
    try {
      final j = await Api.post('/api/luot-kham/$luotKhamId/thanh-toan-vien-phi');
      return ((j as Map?)?['so_tien'] as num?)?.toInt() ?? 0;
    } on LoiApi catch (e) {
      throw LoiHoaDon(e.thongBao);
    }
  }
}

/// Bảng chi tiết hoá đơn: từng khoản, tổng, BHYT chi trả, bệnh nhân trả.
class BangHoaDon extends StatelessWidget {
  final HoaDon hd;

  const BangHoaDon({super.key, required this.hd});

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    Widget dong(String trai, String phai, {TextStyle? kieu, String? phu}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trai, style: kieu),
                if (phu != null)
                  Text(phu, style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(phai, style: kieu ?? const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );

    return Column(
      children: [
        for (final d in hd.chiTiet)
          dong(
            d.ten,
            tienVnd(d.thanhTien),
            phu: d.soLuong > 1 ? '${d.soLuong} ${d.donVi} × ${tienVnd(d.donGia)}' : null,
          ),
        const Divider(height: 18),
        dong('Tổng chi phí', tienVnd(hd.tongTien)),
        dong(
          hd.mucHuong > 0 ? 'BHYT chi trả (${hd.mucHuong}%)' : 'BHYT chi trả',
          hd.mucHuong > 0 ? '− ${tienVnd(hd.bhytChiTra)}' : 'Không áp dụng',
          kieu: const TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        dong(
          'Bạn cần trả',
          tienVnd(hd.benhNhanTra),
          kieu: chu.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: AppTheme.mauNhan),
        ),
      ],
    );
  }
}

/// Bảng xác nhận thanh toán (mô phỏng). Trả về true khi người dùng xác nhận.
Future<bool> xacNhanThanhToan(BuildContext context, HoaDon hd, {required String tieuDe}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final chu = Theme.of(ctx).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tieuDe, style: chu.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TheTrang(padding: const EdgeInsets.all(14), child: BangHoaDon(hd: hd)),
              if (hd.mucHuong == 0) ...[
                const SizedBox(height: 8),
                Text(
                  'Chưa có thẻ BHYT còn hạn. Thêm thẻ ở Hồ sơ → CCCD và thẻ BHYT để được trừ.',
                  style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Thanh toán mô phỏng cho đồ án, chưa kết nối cổng thanh toán thật.',
                style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.mauNhan),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.lock_outline_rounded),
                label: Text('Xác nhận thanh toán ${tienVnd(hd.benhNhanTra)}'),
              ),
            ],
          ),
        ),
      );
    },
  );
  return ok == true;
}

/// Thẻ viện phí ở màn Kết quả khám: hoá đơn tiền khám + thuốc (trừ BHYT), nút thanh toán,
/// rồi chỉ đường tới Nhà thuốc trên sơ đồ bệnh viện. Kèm dòng hoá đơn cận lâm sàng nếu có.
class TheVienPhi extends StatefulWidget {
  final int luotKhamId;
  final int? tang; // tầng phòng khám, để chỉ đường từ phòng khám tới nhà thuốc

  const TheVienPhi({super.key, required this.luotKhamId, this.tang});

  @override
  State<TheVienPhi> createState() => _TheVienPhiState();
}

class _TheVienPhiState extends State<TheVienPhi> {
  HoaDon? _vp;
  HoaDon? _cls;
  String? _loi;
  bool _dangGui = false;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  Future<void> _tai() async {
    try {
      final kq = await Future.wait([
        DichVuHoaDon.xem(widget.luotKhamId, 'vien_phi'),
        DichVuHoaDon.xem(widget.luotKhamId, 'cls'),
      ]);
      if (!mounted) return;
      setState(() {
        _vp = kq[0];
        _cls = kq[1];
        _loi = null;
      });
    } on LoiHoaDon catch (e) {
      if (mounted) setState(() => _loi = e.thongBao);
    }
  }

  Future<void> _thanhToan(HoaDon hd) async {
    final ok = await xacNhanThanhToan(context, hd, tieuDe: 'Thanh toán viện phí');
    if (!ok || !mounted) return;
    setState(() => _dangGui = true);
    final tb = ScaffoldMessenger.of(context);
    try {
      final tien = await DichVuHoaDon.thanhToanVienPhi(widget.luotKhamId);
      tb.showSnackBar(SnackBar(content: Text('Đã thanh toán ${tienVnd(tien)}. Mời bạn qua Nhà thuốc nhận thuốc.')));
    } on LoiHoaDon catch (e) {
      tb.showSnackBar(SnackBar(content: Text(e.thongBao)));
    }
    await _tai();
    if (mounted) setState(() => _dangGui = false);
  }

  void _chiDuongNhaThuoc() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ManHinhSoDo(
        maTu: 'PK_${(widget.tang ?? 1).clamp(1, 4)}',
        maDen: 'NHA_THUOC',
        viec: 'Nhận thuốc theo đơn',
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    final vp = _vp;
    if (_loi != null) {
      return TheTrang(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(child: Text('Không tải được viện phí: $_loi')),
            TextButton(onPressed: _tai, child: const Text('Thử lại')),
          ],
        ),
      );
    }
    if (vp == null) return const LinearProgressIndicator();

    final cls = _cls;
    return TheTrang(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (cls != null && !cls.rong) ...[
            Row(
              children: [
                const Icon(Icons.biotech_outlined, size: 18, color: AppTheme.mauChuNhat),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cận lâm sàng: ${cls.daThanhToan ? 'đã thanh toán' : 'chưa thanh toán'} '
                    '${tienVnd(cls.benhNhanTra)}',
                    style: chu.bodyMedium?.copyWith(color: AppTheme.mauChuNhat),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
          ],
          BangHoaDon(hd: vp),
          const SizedBox(height: 14),
          if (!vp.daThanhToan)
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.mauNhan),
              onPressed: _dangGui ? null : () => _thanhToan(vp),
              icon: const Icon(Icons.payments_outlined),
              label: Text('Thanh toán ${tienVnd(vp.benhNhanTra)}'),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(AppTheme.boGoc),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Color(0xFF15803D)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Đã thanh toán'
                      '${vp.thoiDiem == null ? '' : ' lúc ${gioPhut(vp.thoiDiem!)} ${haiSo(vp.thoiDiem!.day)}/${haiSo(vp.thoiDiem!.month)}'}',
                      style: const TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _chiDuongNhaThuoc,
              icon: const Icon(Icons.local_pharmacy_outlined),
              label: const Text('Chỉ đường tới Nhà thuốc'),
            ),
          ],
        ],
      ),
    );
  }
}
