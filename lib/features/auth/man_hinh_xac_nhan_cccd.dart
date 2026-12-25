import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_theme.dart';
import '../../core/dinh_dang.dart';
import '../../core/kiem_tra_nhap.dart';
import '../../core/widgets/hieu_ung.dart';
import '../../core/widgets/khung_xac_thuc.dart';
import '../giay_to/giay_to.dart';
import '../giay_to/man_hinh_quet_cccd.dart';
import 'dich_vu_tai_khoan.dart';
import 'dieu_huong.dart';
import 'man_hinh_dang_ky.dart';
import 'man_hinh_quen_mat_khau.dart';

/// Màn hình sau khi quét CCCD: hiện thông tin CHỈ ĐỌC để người dùng xác nhận.
/// - CCCD chưa có tài khoản: nút "Đăng ký tài khoản" → nhập email, mật khẩu.
/// - CCCD đã có tài khoản: nhập mật khẩu để đăng nhập (mã QR là mã tĩnh, ai có
///   ảnh cũng quét được nên không cho vào thẳng).
class ManHinhXacNhanCccd extends StatefulWidget {
  final ThongTinCccd cccd;

  /// Hỏi máy chủ xem CCCD đã có tài khoản chưa (thay được khi kiểm thử).
  final Future<bool> Function(String soCccd) kiemTra;

  const ManHinhXacNhanCccd({
    super.key,
    required this.cccd,
    this.kiemTra = DichVuTaiKhoan.cccdDaCoTaiKhoan,
  });

  @override
  State<ManHinhXacNhanCccd> createState() => _ManHinhXacNhanCccdState();
}

class _ManHinhXacNhanCccdState extends State<ManHinhXacNhanCccd> {
  final _khoaForm = GlobalKey<FormState>();
  final _oMatKhau = TextEditingController();

  late ThongTinCccd _cccd = widget.cccd;
  bool? _daCoTaiKhoan; // null = đang kiểm tra hoặc kiểm tra lỗi
  String? _loiKiemTra;

  bool _dangXuLy = false;
  bool _thanhCong = false;
  String? _loi;
  int _lanLoi = 0;

  @override
  void initState() {
    super.initState();
    _kiemTra();
  }

  @override
  void dispose() {
    _oMatKhau.dispose();
    super.dispose();
  }

  Future<void> _kiemTra() async {
    final so = _cccd.soCccd;
    bool? kq;
    String? loi;
    try {
      kq = await widget.kiemTra(so);
    } on LoiTaiKhoan catch (e) {
      loi = e.thongBao;
    } catch (_) {
      loi = 'Có lỗi xảy ra. Vui lòng thử lại.';
    }
    // Trong lúc chờ người dùng có thể đã quét CCCD khác
    if (!mounted || so != _cccd.soCccd) return;
    setState(() {
      _daCoTaiKhoan = kq;
      _loiKiemTra = loi;
    });
  }

  void _kiemTraLai() {
    setState(() {
      _daCoTaiKhoan = null;
      _loiKiemTra = null;
    });
    _kiemTra();
  }

  Future<void> _quetLai() async {
    final tt = await Navigator.of(context).push<ThongTinCccd>(
      MaterialPageRoute(builder: (_) => const ManHinhQuetCccd()),
    );
    if (tt == null || !mounted) return;
    _cccd = tt;
    _oMatKhau.clear();
    _loi = null;
    _kiemTraLai();
  }

  void _baoLoi(String? loi) {
    HapticFeedback.mediumImpact();
    setState(() {
      _loi = loi;
      _lanLoi++;
    });
  }

  Future<void> _dangNhap() async {
    if (_dangXuLy) return;
    FocusScope.of(context).unfocus();
    if (!_khoaForm.currentState!.validate()) {
      _baoLoi(null);
      return;
    }
    setState(() {
      _dangXuLy = true;
      _loi = null;
    });
    try {
      final hoSo = await DichVuTaiKhoan.dangNhapCccd(
        soCccd: _cccd.soCccd,
        matKhau: _oMatKhau.text,
      );
      if (!mounted) return;
      setState(() => _thanhCong = true);
      await Future.delayed(const Duration(milliseconds: 650));
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        trangMem(trangChuTheoVaiTro(hoSo)),
        (route) => false,
      );
    } on LoiTaiKhoan catch (e) {
      if (mounted) _baoLoi(e.thongBao);
    } catch (_) {
      if (mounted) _baoLoi('Có lỗi xảy ra. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _dangXuLy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final daCo = _daCoTaiKhoan;
    return KhungXacThuc(
      tieuDe: daCo == true ? 'Đăng nhập bằng CCCD' : 'Xác nhận thông tin',
      moTa: daCo == true
          ? 'CCCD này đã có tài khoản. Nhập mật khẩu để vào app.'
          : 'Kiểm tra thông tin đọc từ CCCD của bạn',
      icon: Icons.badge_outlined,
      lanLac: _lanLoi,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TheThongTin(cccd: _cccd),
          const SizedBox(height: 16),
          if (_loiKiemTra != null) ...[
            HopThongBao(noiDung: _loiKiemTra),
            const SizedBox(height: 16),
            NutGradient(
              nhan: 'Thử lại',
              dangXuLy: false,
              onPressed: _kiemTraLai,
            ),
          ] else if (daCo == null)
            const _DangKiemTra()
          else if (daCo)
            ..._phanDangNhap()
          else
            NutGradient(
              nhan: 'Đăng ký tài khoản',
              dangXuLy: false,
              onPressed: () => Navigator.of(
                context,
              ).push(trangMem(ManHinhDangKy(cccd: _cccd))),
            ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _dangXuLy ? null : _quetLai,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Thông tin sai? Quét lại'),
          ),
        ],
      ),
    );
  }

  List<Widget> _phanDangNhap() => [
    Form(
      key: _khoaForm,
      child: OMatKhau(
        controller: _oMatKhau,
        nhan: 'Mật khẩu',
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => _dangNhap(),
        validator: KiemTraNhap.matKhauDangNhap,
      ),
    ),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: () => Navigator.of(
          context,
        ).push(trangMem(const ManHinhQuenMatKhau(emailBanDau: ''))),
        child: const Text('Quên mật khẩu?'),
      ),
    ),
    HopThongBao(noiDung: _loi),
    const SizedBox(height: 12),
    NutGradient(
      nhan: 'Đăng nhập',
      dangXuLy: _dangXuLy,
      thanhCong: _thanhCong,
      onPressed: _dangNhap,
    ),
  ];
}

class _DangKiemTra extends StatelessWidget {
  const _DangKiemTra();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          SizedBox(height: 10),
          Text(
            'Đang kiểm tra CCCD… Lần đầu có thể mất gần 1 phút.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.mauChuNhat),
          ),
        ],
      ),
    );
  }
}

/// Thông tin đọc từ QR, chỉ xem, không sửa được.
class _TheThongTin extends StatelessWidget {
  final ThongTinCccd cccd;

  const _TheThongTin({required this.cccd});

  @override
  Widget build(BuildContext context) {
    final ns = cccd.ngaySinh;
    final dong = [
      ('Số CCCD', cccd.soCccd),
      ('Họ và tên', cccd.hoTen),
      (
        'Ngày sinh',
        ns == null ? '' : '${haiSo(ns.day)}/${haiSo(ns.month)}/${ns.year}',
      ),
      ('Giới tính', cccd.gioiTinh),
      ('Địa chỉ', cccd.diaChi),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.mauNen,
        borderRadius: BorderRadius.circular(AppTheme.boGoc),
        border: Border.all(color: AppTheme.mauVien),
      ),
      child: Column(
        children: [
          for (final (nhan, giaTri) in dong)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 84,
                    child: Text(
                      nhan,
                      style: const TextStyle(color: AppTheme.mauChuNhat),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      giaTri.isEmpty ? 'Không có trong mã QR' : giaTri,
                      style: const TextStyle(
                        color: AppTheme.mauChuDam,
                        fontWeight: FontWeight.w600,
                      ),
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
