import 'package:flutter_test/flutter_test.dart';
import 'package:medibook_flutter/features/can_lam_sang/ai_doc_anh.dart';

void main() {
  test('JSON đúng khuôn, lẫn ký hiệu của model', () {
    final k = GoiYDocKetQua.doc(
      '{"mo_ta":"<start_of_image><end_of_image> **X-quang ngực thẳng.**",'
      '"diem_chu_y":["- Mờ nhẹ đáy phổi phải","  "],"goi_y":["So với phim cũ"]}',
    )!;
    expect(k.moTa, 'X-quang ngực thẳng.');
    expect(k.diemChuY, ['Mờ nhẹ đáy phổi phải']);
    expect(k.goiY, ['So với phim cũ']);
    expect(k.vanBan, isNot(contains('*')));
  });

  test('Chữ tự do hoặc JSON bị cắt: vẫn hiện phần chữ sạch', () {
    final a = GoiYDocKetQua.doc('<start_of_image>\n**Mô tả ảnh:**\n- Phổi sáng')!;
    expect(a.moTa, 'Mô tả ảnh:\nPhổi sáng');
    final b = GoiYDocKetQua.doc('{"mo_ta":"X-quang ngực","diem_chu_y":["Mờ đáy')!;
    expect(b.moTa, contains('X-quang ngực'));
    expect(b.moTa, isNot(contains('mo_ta')));
  });

  test('Không có nội dung', () {
    expect(GoiYDocKetQua.doc(''), isNull);
    expect(GoiYDocKetQua.doc('{"mo_ta":"","diem_chu_y":[],"goi_y":[]}'), isNull);
  });
}
