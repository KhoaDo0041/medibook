import 'package:flutter_test/flutter_test.dart';
import 'package:medibook_flutter/features/giay_to/giay_to.dart';

/// Kiểm thử đọc mã QR căn cước và suy mức hưởng từ mã thẻ BHYT (dữ liệu giả lập).
void main() {
  test('Đọc chuỗi QR CCCD', () {
    final tt = ThongTinCccd.doc('079205012345|025123456|Nguyễn Văn A|01012005|Nam|12 Lê Lợi, Quận 1, TP.HCM|15082021')!;
    expect(tt.soCccd, '079205012345');
    expect(tt.hoTen, 'Nguyễn Văn A');
    expect(tt.ngaySinh, DateTime(2005, 1, 1));
    expect(tt.gioiTinh, 'Nam');
    expect(tt.diaChi, '12 Lê Lợi, Quận 1, TP.HCM');
    expect(tt.ngayCap, DateTime(2021, 8, 15));
  });

  test('CCCD không có số CMND cũ vẫn đọc được', () {
    final tt = ThongTinCccd.doc('079205012345||Trần Thị B|29022004|Nữ|Hà Nội|01012022')!;
    expect(tt.ngaySinh, DateTime(2004, 2, 29));
    expect(tt.gioiTinh, 'Nữ');
  });

  test('Chuỗi không phải QR CCCD', () {
    expect(ThongTinCccd.doc('https://medibook.vn'), isNull);
    expect(ThongTinCccd.doc('123|a|b|c|d|e'), isNull);
  });

  test('Mức hưởng BHYT từ ký tự thứ 3 của mã thẻ', () {
    expect(mucHuongTuMaThe('DN1797915123456'), 100);
    expect(mucHuongTuMaThe('HT3797915123456'), 95);
    expect(mucHuongTuMaThe('sv4797915123456'), 80);
    expect(mucHuongTuMaThe('0123456789'), isNull);
  });
}
