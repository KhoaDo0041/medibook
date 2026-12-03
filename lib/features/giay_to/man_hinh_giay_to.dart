import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/dinh_dang.dart';
import '../../core/widgets/the_trang.dart';
import 'giay_to.dart';
import 'man_hinh_quet_cccd.dart';

/// CCCD và thẻ BHYT của bệnh nhân. Quét QR trên CCCD để tự điền họ tên, ngày sinh, giới tính, địa chỉ.
/// Mức hưởng BHYT tự suy ra từ mã thẻ 15 ký tự; dùng để trừ viện phí.
class ManHinhGiayTo extends StatefulWidget {
  const ManHinhGiayTo({super.key});

  @override
  State<ManHinhGiayTo> createState() => _ManHinhGiayToState();
}

class _ManHinhGiayToState extends State<ManHinhGiayTo> {
  final _form = GlobalKey<FormState>();
  final _cccd = TextEditingController();
  final _hoTen = TextEditingController();
  final _diaChi = TextEditingController();
  final _maBhyt = TextEditingController();
  final _noiDk = TextEditingController();
  DateTime? _ngaySinh;
  String? _gioiTinh;
  DateTime? _hanBhyt;
  int? _mucHuong;

  bool _dangTai = true;
  bool _dangLuu = false;
  String? _loi;

  @override
  void initState() {
    super.initState();
    _tai();
  }

  @override
  void dispose() {
    for (final c in [_cccd, _hoTen, _diaChi, _maBhyt, _noiDk]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _tai() async {
    try {
      final g = await DichVuGiayTo.lay();
      if (!mounted) return;
      setState(() {
        _cccd.text = g.soCccd ?? '';
        _hoTen.text = g.hoTen;
        _diaChi.text = g.diaChi ?? '';
        _maBhyt.text = g.maBhyt ?? '';
        _noiDk.text = g.noiDkKcb ?? '';
        _ngaySinh = g.ngaySinh;
        _gioiTinh = g.gioiTinh;
        _hanBhyt = g.hanBhyt;
        _mucHuong = g.mucHuong;
        _dangTai = false;
      });
    } on LoiGiayTo catch (e) {
      if (mounted) {
        setState(() {
          _loi = e.thongBao;
          _dangTai = false;
        });
      }
    }
  }

  Future<void> _quet() async {
    final tt = await Navigator.push<ThongTinCccd>(
      context,
      MaterialPageRoute(builder: (_) => const ManHinhQuetCccd()),
    );
    if (tt == null || !mounted) return;
    setState(() {
      _cccd.text = tt.soCccd;
      if (tt.hoTen.isNotEmpty) _hoTen.text = tt.hoTen;
      if (tt.diaChi.isNotEmpty) _diaChi.text = tt.diaChi;
      _ngaySinh = tt.ngaySinh ?? _ngaySinh;
      if (tt.gioiTinh.isNotEmpty) _gioiTinh = tt.gioiTinh;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã đọc thông tin từ CCCD. Kiểm tra lại rồi bấm Lưu.')),
    );
  }

  void _doiMaThe(String s) {
    final mh = mucHuongTuMaThe(s);
    if (mh != null && mh != _mucHuong) setState(() => _mucHuong = mh);
  }

  Future<void> _luu() async {
    if (!_form.currentState!.validate()) return;
    final coThe = _maBhyt.text.trim().isNotEmpty;
    if (coThe && _mucHuong == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn mức hưởng BHYT')),
      );
      return;
    }
    setState(() => _dangLuu = true);
    final tb = ScaffoldMessenger.of(context);
    try {
      await DichVuGiayTo.luu(
        soCccd: _cccd.text.trim().isEmpty ? null : _cccd.text.trim(),
        hoTen: _hoTen.text.trim(),
        ngaySinh: _ngaySinh,
        gioiTinh: _gioiTinh,
        diaChi: _diaChi.text.trim(),
        maBhyt: coThe ? _maBhyt.text.trim().toUpperCase() : null,
        hanBhyt: coThe ? _hanBhyt : null,
        mucHuong: coThe ? _mucHuong : null,
        noiDkKcb: coThe ? _noiDk.text.trim() : null,
      );
      tb.showSnackBar(const SnackBar(content: Text('Đã lưu CCCD và thẻ BHYT')));
      if (mounted) Navigator.pop(context, true);
    } on LoiGiayTo catch (e) {
      tb.showSnackBar(SnackBar(content: Text(e.thongBao)));
      if (mounted) setState(() => _dangLuu = false);
    }
  }

  Future<DateTime?> _chonNgay(DateTime? dau, DateTime tu, DateTime den) => showDatePicker(
    context: context,
    initialDate: dau ?? (den.isBefore(DateTime.now()) ? den : DateTime.now()),
    firstDate: tu,
    lastDate: den,
  );

  @override
  Widget build(BuildContext context) {
    final chu = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('CCCD và thẻ BHYT')),
      body: _dangTai
          ? const Center(child: CircularProgressIndicator())
          : _loi != null
          ? Center(child: Text(_loi!))
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  // ---------- CCCD ----------
                  Row(
                    children: [
                      const Icon(Icons.badge_outlined, color: AppTheme.mauChinh),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Căn cước công dân',
                          style: chu.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.mauNhan),
                    onPressed: _quet,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: const Text('Quét mã QR trên CCCD để tự điền'),
                  ),
                  const SizedBox(height: 14),
                  TheTrang(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _cccd,
                          keyboardType: TextInputType.number,
                          maxLength: 12,
                          decoration: const InputDecoration(
                            labelText: 'Số CCCD (12 số)',
                            counterText: '',
                          ),
                          validator: (v) {
                            final s = (v ?? '').trim();
                            if (s.isEmpty) return null;
                            return RegExp(r'^[0-9]{12}$').hasMatch(s) ? null : 'Số CCCD gồm đúng 12 chữ số';
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _hoTen,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Họ và tên'),
                          validator: (v) => (v ?? '').trim().isEmpty ? 'Vui lòng nhập họ tên' : null,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(AppTheme.boGoc),
                                onTap: () async {
                                  final n = await _chonNgay(_ngaySinh, DateTime(1900), DateTime.now());
                                  if (n != null) setState(() => _ngaySinh = n);
                                },
                                child: InputDecorator(
                                  decoration: const InputDecoration(labelText: 'Ngày sinh'),
                                  child: Text(
                                    _ngaySinh == null
                                        ? 'Chọn ngày'
                                        : '${haiSo(_ngaySinh!.day)}/${haiSo(_ngaySinh!.month)}/${_ngaySinh!.year}',
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey(_gioiTinh),
                                initialValue: const ['Nam', 'Nữ'].contains(_gioiTinh) ? _gioiTinh : null,
                                decoration: const InputDecoration(labelText: 'Giới tính'),
                                items: const [
                                  DropdownMenuItem(value: 'Nam', child: Text('Nam')),
                                  DropdownMenuItem(value: 'Nữ', child: Text('Nữ')),
                                ],
                                onChanged: (v) => setState(() => _gioiTinh = v),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _diaChi,
                          maxLines: 2,
                          decoration: const InputDecoration(labelText: 'Nơi thường trú'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ---------- BHYT ----------
                  Row(
                    children: [
                      const Icon(Icons.health_and_safety_outlined, color: AppTheme.mauChinh),
                      const SizedBox(width: 8),
                      Text(
                        'Thẻ bảo hiểm y tế',
                        style: chu.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bỏ trống nếu không có thẻ. Khi có thẻ còn hạn, viện phí được trừ theo mức hưởng.',
                    style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                  ),
                  const SizedBox(height: 10),
                  TheTrang(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: _maBhyt,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 15,
                          onChanged: _doiMaThe,
                          decoration: const InputDecoration(
                            labelText: 'Mã thẻ BHYT',
                            hintText: 'VD: DN4797915123456',
                            counterText: '',
                          ),
                          validator: (v) {
                            final s = (v ?? '').trim().toUpperCase();
                            if (s.isEmpty) return null;
                            final hop = RegExp(r'^[A-Z]{2}[1-5][0-9]{12}$').hasMatch(s) ||
                                RegExp(r'^[0-9]{10}$').hasMatch(s);
                            return hop ? null : 'Mã thẻ 15 ký tự (2 chữ + 13 số) hoặc mã BHXH 10 số';
                          },
                        ),
                        const SizedBox(height: 12),
                        const Text('Mức hưởng', style: TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final m in const [80, 95, 100])
                              ChoiceChip(
                                label: Text('$m%'),
                                selected: _mucHuong == m,
                                onSelected: (_) => setState(() => _mucHuong = m),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        InkWell(
                          borderRadius: BorderRadius.circular(AppTheme.boGoc),
                          onTap: () async {
                            final n = await _chonNgay(
                              _hanBhyt,
                              DateTime(2020),
                              DateTime(DateTime.now().year + 10),
                            );
                            if (n != null) setState(() => _hanBhyt = n);
                          },
                          child: InputDecorator(
                            decoration: const InputDecoration(labelText: 'Giá trị sử dụng đến'),
                            child: Text(
                              _hanBhyt == null
                                  ? 'Chọn ngày hết hạn'
                                  : '${haiSo(_hanBhyt!.day)}/${haiSo(_hanBhyt!.month)}/${_hanBhyt!.year}',
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _noiDk,
                          decoration: const InputDecoration(labelText: 'Nơi đăng ký khám ban đầu'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Thông tin dùng để mô phỏng tính viện phí trong đồ án, chưa kết nối cổng giám định BHYT.',
                    style: chu.bodySmall?.copyWith(color: AppTheme.mauChuNhat),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: _dangTai || _loi != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton.icon(
                  onPressed: _dangLuu ? null : _luu,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Lưu'),
                ),
              ),
            ),
    );
  }
}
