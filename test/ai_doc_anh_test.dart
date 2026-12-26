import 'package:flutter_test/flutter_test.dart';
import 'package:medibook_flutter/features/can_lam_sang/ai_doc_anh.dart';

void main() {
  test('JSON đúng khuôn, lẫn ký hiệu của model', () {
    final k = GoiYDocKetQua.tuChu(
      '{"mo_ta":"<start_of_image><end_of_image> **X-quang ngực thẳng.**",'
      '"diem_chu_y":["- Mờ nhẹ đáy phổi phải","  "],"goi_y":["So với phim cũ"]}',
    )!;
    expect(k.moTa, 'X-quang ngực thẳng.');
    expect(k.diemChuY, ['Mờ nhẹ đáy phổi phải']);
    expect(k.goiY, ['So với phim cũ']);
    expect(k.vanBan, isNot(contains('*')));
  });

  test('Chữ tự do hoặc JSON bị cắt: vẫn hiện phần chữ sạch', () {
    final a = GoiYDocKetQua.tuChu('<start_of_image>\n**Mô tả ảnh:**\n- Phổi sáng')!;
    expect(a.moTa, 'Mô tả ảnh:\nPhổi sáng');
    final b = GoiYDocKetQua.tuChu('{"mo_ta":"X-quang ngực","diem_chu_y":["Mờ đáy')!;
    expect(b.moTa, contains('X-quang ngực'));
    expect(b.moTa, isNot(contains('mo_ta')));
  });

  test('Không có nội dung', () {
    expect(GoiYDocKetQua.tuChu(''), isNull);
    expect(GoiYDocKetQua.tuChu('{"mo_ta":"","diem_chu_y":[],"goi_y":[]}'), isNull);
  });

  test('X-quang: đổi mã sang tiếng Việt, bỏ trùng', () {
    final k = GoiYDocKetQua.tuXQuang(
      '{"report":"x","findings":['
      '{"finding":"opacity","side":"left","zone":"upper"},'
      '{"finding":"cardiomegaly","side":"left","zone":"middle"},'
      '{"finding":"cardiomegaly","side":"right","zone":"upper"}]}',
    )!;
    expect(k.diemChuY, ['Đám mờ, vùng trên phổi trái', 'Bóng tim to']);
    expect(k.goiY.length, 2);
  });

  test('X-quang bình thường và ảnh không phải phim', () {
    final bt = GoiYDocKetQua.tuXQuang('{"report":"","findings":[]}')!;
    expect(bt.diemChuY, isEmpty);
    expect(GoiYDocKetQua.laPhimNguc('{"image_type":"chest_xray"}'), isTrue);
    expect(GoiYDocKetQua.laPhimNguc('{"image_type":"document_or_table"}'), isFalse);
    expect(GoiYDocKetQua.laPhimNguc(''), isFalse);
  });

  test('Mô tả có bất thường mà quên điền danh sách thì không báo bình thường', () {
    GoiYDocKetQua doc(String r) =>
        GoiYDocKetQua.tuXQuang('{"report":"$r","findings":[]}')!;
    expect(doc('Large opacity in the left lung.').diemChuY, isNotEmpty);
    expect(doc('Lungs are clear with no consolidation or pleural effusion.').diemChuY, isEmpty);
    expect(doc('Normal heart size. There is no obvious pneumothorax.').diemChuY, isEmpty);
  });

  test('So khoảng tham chiếu', () {
    int? so(String v, String r) => ChiSoXetNghiem.soThamChieu(v, r);
    expect(so('15.8', '4.0 - 10.0'), 1);
    expect(so('98', '130–170'), -1);
    expect(so('265', '150 - 400'), 0);
    expect(so('6,1', '< 5,2'), 1);
    expect(so('35', '≥ 40'), -1);
    expect(so('Âm tính', 'Âm tính'), isNull);
    expect(so('5', ''), isNull);
  });

  test('Phiếu xét nghiệm: đủ dòng và cả khi JSON bị cắt', () {
    const dong = '{"n":"WBC","v":"15.8","u":"G/L","r":"4.0 - 10.0"},'
        '{"n":"PLT","v":"265","u":"G/L","r":"150 - 400"}';
    final k = GoiYDocKetQua.tuPhieu('{"rows":[$dong]}')!;
    expect(k.chiSo.length, 2);
    expect(k.diemChuY, ['WBC: 15.8 G/L ↑ cao (4.0 - 10.0)']);
    expect(GoiYDocKetQua.tuPhieu('{"rows":[$dong,{"n":"HGB","v":"9')!.chiSo.length, 2);
    expect(GoiYDocKetQua.tuPhieu('{"rows":[]}'), isNull);
  });

  test('Chọn cách đọc theo dịch vụ', () {
    expect(LoaiAnhKetQua.cua('Chụp X-quang ngực thẳng'), LoaiAnhKetQua.xQuangNguc);
    expect(LoaiAnhKetQua.cua('Xét nghiệm công thức máu'), LoaiAnhKetQua.phieuXetNghiem);
    expect(LoaiAnhKetQua.cua('Tổng phân tích nước tiểu'), LoaiAnhKetQua.phieuXetNghiem);
    expect(LoaiAnhKetQua.cua('Đo điện tim (ECG)'), LoaiAnhKetQua.khongHoTro);
  });

  test('Kết quả chữ: bỏ mục bình thường khỏi điểm đáng chú ý', () {
    final k = GoiYDocKetQua.tuChu(
      '{"mo_ta":"x","diem_chu_y":["Bạch cầu tăng nhẹ.","Hồng cầu và tiểu cầu trong giới hạn.",'
      '"Glucose cao hơn bình thường"],"goi_y":[]}',
    )!;
    expect(k.diemChuY, ['Bạch cầu tăng nhẹ', 'Glucose cao hơn bình thường']);
  });

  test('Nhận phim ngực cả khi model chọn nhầm loại ảnh', () {
    bool la(String moTa, String loai) =>
        GoiYDocKetQua.laPhimNguc('{"image_description": "$moTa", "image_type": "$loai"}');
    // Hai câu trả lời thật của MedGemma
    expect(la('A chest X-ray showing the lungs and heart.', 'xray_of_other_body_part'), isTrue);
    expect(la('Chest X-ray showing a lung abnormality.', 'xray_of_other_body_part'), isTrue);
    expect(la('Frontal view', 'chest_xray'), isTrue);
    expect(la('An X-ray of a hand.', 'xray_of_other_body_part'), isFalse);
    expect(la('CT scan of the chest.', 'other'), isFalse);
    expect(la('Report of a chest X-ray', 'document_or_table'), isFalse);
    expect(la('Biohazard waste containers and a box.', 'photo'), isFalse);
    expect(GoiYDocKetQua.laPhimNguc('hỏng'), isFalse);
  });

  group('X-quang theo từng vùng', () {
    String kq(String baoCao, {String phoiTrai = 'normal', String ds = ''}) =>
        '{"report":"$baoCao","regions":{"right_lung":"normal","left_lung":"$phoiTrai",'
        '"pleura":"normal","heart":"normal","mediastinum":"cannot_assess","bones":"normal"},'
        '"findings":[$ds]}';
    const other = '{"finding":"other","side":"left","zone":"upper"}';

    test('Câu trả lời thật của MedGemma', () {
      final k = GoiYDocKetQua.tuXQuang(kq(
        'The right lung is clear. The left lung shows a large opacity in the upper zone. '
        'There is no pleural effusion or pneumothorax.',
        phoiTrai: 'abnormal',
        ds: '{"finding":"opacity","side":"left","zone":"upper"}',
      ))!;
      expect(k.diemChuY, ['Đám mờ, vùng trên phổi trái']);
      expect(k.vung.first, ('Phổi phải', false));
      expect(k.vung[1], ('Phổi trái', true));
      expect(k.vung[4], ('Trung thất', null));
      expect(k.vanBan, contains('Phổi trái: có bất thường'));
    });

    test('Chỉ ghi "other" hoặc bỏ trống: lấy tên dấu hiệu từ mô tả', () {
      for (final ds in [other, '']) {
        final k = GoiYDocKetQua.tuXQuang(
          kq('There is a large opacity in the left upper lobe. No effusion.', ds: ds),
        )!;
        expect(k.diemChuY, ['Đám mờ, vùng trên phổi trái']);
        expect(k.vung[1], ('Phổi trái', true));
      }
    });

    test('Không gọi được tên thì ít nhất nói rõ vùng', () {
      final k = GoiYDocKetQua.tuXQuang(kq('Abnormal.', phoiTrai: 'abnormal', ds: other))!;
      expect(k.diemChuY, ['Phổi trái: có hình ảnh bất thường, AI chưa xác định được loại']);
    });

    test('Bình thường', () {
      final k = GoiYDocKetQua.tuXQuang(kq('Both lungs are clear. No fracture.'))!;
      expect(k.diemChuY, isEmpty);
    });
  });

  test('Phiếu sinh hoá: câu trả lời thật của Qwen', () {
    final k = GoiYDocKetQua.tuPhieu(
      '{"rows":[{"n":"1. Định lượng Urê máu [Máu]","v":"5.01","u":"mmol/L","r":"1.7 - 8.3"},'
      '{"n":"2. Định lượng Creatinin (máu)","v":"86.34","u":"μmol/L","r":"44 - 88"},'
      '{"n":"3. Đo hoạt độ AST (GOT) [Máu]","v":"35.73","u":"IU/L","r":"<= 35"},'
      '{"n":"4. Đo hoạt độ ALT (GPT) [Máu]","v":"30.09","u":"IU/L","r":"≤ 35"},'
      '{"n":"5. Đo hoạt độ GGT (Gama Glutamyl Transferase) [Máu]","v":"68.92","u":"IU/L","r":"<= 38"}]}',
    )!;
    expect(k.chiSo.length, 5);
    expect(k.diemChuY, [
      'Đo hoạt độ AST: 35.73 IU/L ↑ cao (<= 35)',
      'Đo hoạt độ GGT: 68.92 IU/L ↑ cao (<= 38)',
    ]);
  });
}
