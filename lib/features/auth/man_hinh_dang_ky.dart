import 'package:flutter/material.dart';

import '../../core/kiem_tra_nhap.dart';
import '../../core/widgets/khung_xac_thuc.dart';
import '../../core/widgets/hieu_ung.dart';
import '../giay_to/giay_to.dart';
import 'dich_vu_tai_khoan.dart';
import 'man_hinh_nhap_ma.dart';

/// Màn hình đăng ký tài khoản bệnh nhân.
/// (Tài khoản bác sĩ do bệnh viện cấp, không đăng ký trong app.)
///
/// Có [cccd] (đã quét và xác nhận) thì chỉ hỏi email và mật khẩu; họ tên, ngày
/// sinh, giới tính, địa chỉ lấy từ CCCD.
class ManHinhDangKy extends StatefulWidget {
  final ThongTinCccd? cccd;

  const ManHinhDangKy({super.key, this.cccd});

  @override
  State<ManHinhDangKy> createState() => _ManHinhDangKyState();
}

class _ManHinhDangKyState extends State<ManHinhDangKy> {
  final _khoaForm = GlobalKey<FormState>();
  late final _oHoTen = TextEditingController(text: widget.cccd?.hoTen);
  final _oEmail = TextEditingController();
  final _oMatKhau = TextEditingController();
  final _oNhapLai = TextEditingController();

  /// QR hầu như luôn có họ tên; thiếu thì vẫn phải hỏi.
  bool get _hoiHoTen => (widget.cccd?.hoTen ?? '').isEmpty;

  bool _dangXuLy = false;
  String? _loi;

  @override
  void dispose() {
    _oHoTen.dispose();
    _oEmail.dispose();
    _oMatKhau.dispose();
    _oNhapLai.dispose();
    super.dispose();
  }

  Future<void> _dangKy() async {
    if (!_khoaForm.currentState!.validate()) return;

    setState(() {
      _dangXuLy = true;
      _loi = null;
    });

    final email = _oEmail.text.trim();
    try {
      await DichVuTaiKhoan.dangKy(
        hoTen: _oHoTen.text.trim(),
        email: email,
        matKhau: _oMatKhau.text,
      );
      if (!mounted) return;
      Navigator.of(context).push(
        trangMem(ManHinhNhapMa(email: email, cccd: widget.cccd)),
      );
    } on LoiTaiKhoan catch (e) {
      if (!mounted) return;
      setState(
        () => _loi = widget.cccd != null && e.thongBao.contains('đã được đăng ký')
            ? '${e.thongBao}. Hãy đăng nhập bằng email này rồi thêm CCCD ở tab Hồ sơ.'
            : e.thongBao,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _loi = 'Có lỗi xảy ra. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _dangXuLy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return KhungXacThuc(
      tieuDe: 'Tạo tài khoản',
      moTa: widget.cccd == null
          ? 'Đăng ký để đặt lịch khám và nhận tư vấn từ AI'
          : 'Thông tin cá nhân đã lấy từ CCCD.\nBạn chỉ cần nhập email và mật khẩu.',
      lanLac: _loi?.hashCode ?? 0,
      child: Form(
        key: _khoaForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hoiHoTen) ...[
              TextFormField(
                controller: _oHoTen,
                keyboardType: TextInputType.name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Họ và tên',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: KiemTraNhap.hoTen,
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _oEmail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: KiemTraNhap.email,
            ),
            const SizedBox(height: 16),
            OMatKhau(
              controller: _oMatKhau,
              nhan: 'Mật khẩu',
              goiY: 'Ít nhất 8 ký tự, có chữ hoa, chữ thường và số',
              textInputAction: widget.cccd == null
                  ? TextInputAction.next
                  : TextInputAction.done,
              onFieldSubmitted: widget.cccd == null ? null : (_) => _dangKy(),
              validator: KiemTraNhap.matKhauMoi,
            ),
            if (widget.cccd == null) ...[
              const SizedBox(height: 16),
              OMatKhau(
                controller: _oNhapLai,
                nhan: 'Nhập lại mật khẩu',
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _dangKy(),
                validator: (giaTri) {
                  if (giaTri == null || giaTri.isEmpty) {
                    return 'Vui lòng nhập lại mật khẩu';
                  }
                  if (giaTri != _oMatKhau.text)
                    return 'Mật khẩu nhập lại không khớp';
                  return null;
                },
              ),
            ],
            HopThongBao(noiDung: _loi),
            const SizedBox(height: 24),
            NutGradient(
              nhan: 'Đăng ký',
              dangXuLy: _dangXuLy,
              onPressed: _dangKy,
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                widget.cccd == null
                    ? 'Đã có tài khoản? Đăng nhập'
                    : 'Xem lại thông tin CCCD',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
