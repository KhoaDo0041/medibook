import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/dinh_dang.dart';
import '../../core/widgets/the_trang.dart';
import 'dich_vu_cls.dart';
import 'mo_hinh_cls.dart';

/// Một kết quả cận lâm sàng trong lịch sử.
class KetQuaClsCu {
  final int luotKhamId;
  final String ten;
  final String tenKhu;
  final String ketQua;
  final DateTime ngayKham;
  final DateTime? thoiDiemXong;
  final String tenBacSi;
  final String tenBenhVien;
  final String tenKhoa;
  final String? chanDoan;

  const KetQuaClsCu({
    required this.luotKhamId,
    required this.ten,
    required this.tenKhu,
    required this.ketQua,
    required this.ngayKham,
    required this.tenBacSi,
    required this.tenBenhVien,
    required this.tenKhoa,
    this.thoiDiemXong,
    this.chanDoan,
  });

  factory KetQuaClsCu.tuJson(Map<String, dynamic> j) => KetQuaClsCu(
    luotKhamId: (j['luot_kham_id'] as num).toInt(),
    ten: (j['ten'] as String?) ?? '',
    tenKhu: (j['ten_khu'] as String?) ?? '',
    ketQua: (j['ket_qua'] as String?) ?? '',
    ngayKham: DateTime.parse(j['ngay_kham'] as String),
    thoiDiemXong: j['thoi_diem_xong'] == null
        ? null
        : DateTime.tryParse(j['thoi_diem_xong'] as String)?.toLocal(),
    tenBacSi: (j['ten_bac_si'] as String?) ?? 'Bác sĩ',
    tenBenhVien: (j['ten_benh_vien'] as String?) ?? '',
    tenKhoa: (j['ten_khoa'] as String?) ?? '',
    chanDoan: j['chan_doan'] as String?,
  );

  /// Nhóm để lọc: hình ảnh (khu A), xét nghiệm (khu B), thăm dò chức năng (khu C)
  String get nhom => tenKhu.startsWith('Khu A')
      ? 'Hình ảnh'
      : tenKhu.startsWith('Khu B')
      ? 'Xét nghiệm'
      : 'Thăm dò';
}

/// Lịch sử xét nghiệm / chụp chiếu. Dùng chung:
/// - bệnh nhân xem của mình ([benhNhanId] = null);
/// - bác sĩ xem của bệnh nhân từng khám với mình (kể cả do bác sĩ khác chỉ định).
class ManHinhLichSuXetNghiem extends StatefulWidget {
  final String? benhNhanId;
  final String? tenBenhNhan;

  const ManHinhLichSuXetNghiem({super.key, this.benhNhanId, this.tenBenhNhan});

  @override
  State<ManHinhLichSuXetNghiem> createState() => _ManHinhLichSuXetNghiemState();
}

class _ManHinhLichSuXetNghiemState extends State<ManHinhLichSuXetNghiem> {
  late Future<List<KetQuaClsCu>> _ds = _tai();
  String _loc = 'Tất cả';

  Future<List<KetQuaClsCu>> _tai() async {
    try {
      final rows = await Api.get(
        '/api/lich-su-cls',
        thamSo: widget.benhNhanId == null ? null : {'benhNhanId': widget.benhNhanId!},
      ) as List;
      return [for (final r in rows) KetQuaClsCu.tuJson(Map<String, dynamic>.from(r as Map))];
    } on LoiApi catch (e) {
      throw LoiCls(e.thongBao);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.tenBenhNhan == null ? 'Kết quả xét nghiệm' : 'Xét nghiệm · ${widget.tenBenhNhan}',
        ),
      ),
      body: FutureBuilder<List<KetQuaClsCu>>(
        future: _ds,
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
                      onPressed: () => setState(() => _ds = _tai()),
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }
          final tatCa = snap.data;
          if (tatCa == null) return const Center(child: CircularProgressIndicator());
          final ds = _loc == 'Tất cả' ? tatCa : tatCa.where((k) => k.nhom == _loc).toList();

          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _ds = _tai());
              await _ds;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final l in const ['Tất cả', 'Xét nghiệm', 'Hình ảnh', 'Thăm dò'])
                      ChoiceChip(
                        label: Text(l),
                        selected: _loc == l,
                        onSelected: (_) => setState(() => _loc = l),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (ds.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Column(
                      children: [
                        const Icon(Icons.biotech_outlined, size: 48, color: AppTheme.mauChuNhat),
                        const SizedBox(height: 8),
                        Text(
                          'Chưa có kết quả xét nghiệm nào.',
                          style: chu.bodyMedium?.copyWith(color: AppTheme.mauChuNhat),
                        ),
                      ],
                    ),
                  )
                else
                  for (var i = 0; i < ds.length; i++) ...[
                    if (i == 0 || !cungNgay(ds[i].ngayKham, ds[i - 1].ngayKham))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                        child: Text(
                          ngayDayDu(ds[i].ngayKham),
                          style: chu.labelLarge?.copyWith(
                            color: AppTheme.mauChinh,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    _TheKetQua(k: ds[i]),
                    const SizedBox(height: 10),
                  ],
                if (tatCa.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Kết quả trong đồ án là kết quả mẫu dùng cho demo. Ý nghĩa kết quả do bác sĩ giải thích.',
                      style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TheKetQua extends StatelessWidget {
  final KetQuaClsCu k;

  const _TheKetQua({required this.k});

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    final (icon, mau) = switch (k.nhom) {
      'Hình ảnh' => (Icons.monitor_heart_outlined, AppTheme.mauChinh),
      'Xét nghiệm' => (Icons.bloodtype_outlined, AppTheme.mauNhan),
      _ => (Icons.favorite_border_rounded, const Color(0xFF15803D)),
    };
    return TheTrang(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: mau.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: mau, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(k.ten, style: chu.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                    Text(
                      '${k.tenKhu}${k.thoiDiemXong == null ? '' : ' · ${gioPhut(k.thoiDiemXong!)}'}',
                      style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.mauNen,
              borderRadius: BorderRadius.circular(AppTheme.boGoc),
            ),
            child: Text(k.ketQua, style: chu.bodyMedium?.copyWith(height: 1.45)),
          ),
          const SizedBox(height: 8),
          Text(
            'Chỉ định: ${k.tenBacSi}${k.tenKhoa.isEmpty ? '' : ' · Khoa ${k.tenKhoa}'}'
            '${k.tenBenhVien.isEmpty ? '' : '\n${k.tenBenhVien}'}',
            style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
          ),
          if ((k.chanDoan ?? '').trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Chẩn đoán lần khám: ${k.chanDoan!.trim()}',
                style: chu.bodySmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kết quả cận lâm sàng của một lượt khám (màn Kết quả khám của bệnh nhân). Ẩn nếu không có chỉ định.
class TheKetQuaClsCuaLuot extends StatelessWidget {
  final int luotKhamId;

  const TheKetQuaClsCuaLuot({super.key, required this.luotKhamId});

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    return FutureBuilder<LoTrinhCls>(
      future: DichVuCls.loTrinh(luotKhamId),
      builder: (_, snap) {
        final lt = snap.data;
        if (lt == null || !lt.coChiDinh) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.biotech_outlined, size: 20, color: AppTheme.mauChinh),
                  const SizedBox(width: 8),
                  Text(
                    'Kết quả cận lâm sàng',
                    style: chu.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TheTrang(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final c in lt.chiDinh)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.dichVu.ten, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              c.xong ? (c.ketQua ?? '') : 'Chưa có kết quả',
                              style: chu.bodySmall?.copyWith(
                                color: c.xong ? AppTheme.mauChuDam : AppTheme.mauChuNhat,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Text(
                      'Ý nghĩa kết quả đã được bác sĩ dùng để chẩn đoán ở trên.',
                      style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
