import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medibook_flutter/features/auth/dich_vu_tai_khoan.dart';
import 'package:medibook_flutter/features/auth/man_hinh_dang_nhap.dart';
import 'package:medibook_flutter/features/auth/man_hinh_xac_nhan_cccd.dart';
import 'package:medibook_flutter/features/giay_to/giay_to.dart';

/// Kiểm thử luồng quét CCCD → xác nhận → đăng ký / đăng nhập (dữ liệu giả).
void main() {
  final cccd = ThongTinCccd.doc(
    '079205099999||Nguyễn Văn Mẫu|01012005|Nam|1 Đường Mẫu, Q.1, TP.HCM|15082021',
  )!;

  Future<void> mo(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets('CCCD mới: thông tin chỉ đọc, đăng ký chỉ hỏi email + mật khẩu', (t) async {
    await mo(t, ManHinhXacNhanCccd(cccd: cccd, kiemTra: (_) async => false));
    expect(find.text('079205099999'), findsOneWidget);
    expect(find.text('Nguyễn Văn Mẫu'), findsOneWidget);
    expect(find.text('01/01/2005'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);

    await t.tap(find.text('Đăng ký tài khoản'));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Mật khẩu'), findsOneWidget);
  });

  testWidgets('CCCD đã có tài khoản: phải nhập mật khẩu', (t) async {
    await mo(t, ManHinhXacNhanCccd(cccd: cccd, kiemTra: (_) async => true));
    expect(find.text('Đăng ký tài khoản'), findsNothing);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Đăng nhập'), findsOneWidget);
  });

  testWidgets('Mất mạng: báo lỗi, có nút thử lại', (t) async {
    var lan = 0;
    await mo(
      t,
      ManHinhXacNhanCccd(
        cccd: cccd,
        kiemTra: (_) async => lan++ == 0 ? throw const LoiTaiKhoan('Mất mạng') : false,
      ),
    );
    expect(find.text('Mất mạng'), findsOneWidget);
    await t.tap(find.text('Thử lại'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Đăng ký tài khoản'), findsOneWidget);
  });

  testWidgets('Nút CCCD chỉ có ở màn đăng nhập bệnh nhân', (t) async {
    await mo(t, const ManHinhDangNhap(vaiTro: VaiTro.benhNhan));
    expect(find.text('Hoặc đăng nhập bằng CCCD'), findsOneWidget);
    await mo(t, const ManHinhDangNhap(key: ValueKey('bs'), vaiTro: VaiTro.bacSi));
    expect(find.text('Hoặc đăng nhập bằng CCCD'), findsNothing);
  });
}
