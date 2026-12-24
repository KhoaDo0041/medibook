import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:medibook_flutter/features/can_lam_sang/dan_duong.dart';
import 'package:medibook_flutter/features/can_lam_sang/mo_hinh_cls.dart';
import 'package:medibook_flutter/features/can_lam_sang/so_do.dart';
import 'package:medibook_flutter/features/can_lam_sang/thu_tu_di.dart';

/// Kiểm thử thuật toán Dijkstra trên sơ đồ mẫu (test/so_do.json lấy từ API /api/so-do).
void main() {
  final soDo = SoDoBenhVien.tuJson(
    jsonDecode(File('test/so_do.json').readAsStringSync()) as Map<String, dynamic>,
  );

  test('Cùng tầng: đi thẳng theo hành lang', () {
    final d = soDo.timDuong('THU_NGAN', 'NHA_THUOC')!;
    expect(d.nut.first, 'THU_NGAN');
    expect(d.nut.last, 'NHA_THUOC');
    expect(d.nut.any((m) => m.startsWith('TM_')), isFalse);
    expect(d.tongMet, closeTo(49.5, 0.01));
  });

  test('Khác tầng: phải đi qua thang máy', () {
    final d = soDo.timDuong('KHU_A', 'KHU_B')!;
    expect(d.nut, containsAllInOrder(['KHU_A', 'TM_1', 'TM_3', 'KHU_B']));
    expect(soDo.huongDan(d), contains('Đi thang máy A lên tầng 3.'));
  });

  test('Đường ngắn nhất không dài hơn đi vòng qua khu khác', () {
    final thang = soDo.timDuong('CONG', 'KHU_A')!.tongMet;
    final vong = soDo.timDuong('CONG', 'NHA_THUOC')!.tongMet +
        soDo.timDuong('NHA_THUOC', 'KHU_A')!.tongMet;
    expect(thang, lessThanOrEqualTo(vong));
  });

  test('Đang ở ngay khu đích', () {
    final d = soDo.timDuong('PK_2', 'PK_2')!;
    expect(d.tongMet, 0);
    expect(d.nut, ['PK_2']);
  });

  test('Mã khu không tồn tại', () {
    expect(soDo.timDuong('KHONG_CO', 'KHU_A'), isNull);
  });

  // Mọi cặp khu bệnh nhân có thể đi giữa chúng
  final khu = [for (final k in soDo.khu.values) if (!k.laHanhLang && !k.laThangMay && !k.laCauThang) k.ma];

  test('Tuyến khác: đi được, không ngắn hơn, khác hẳn tuyến nhanh nhất', () {
    for (final a in khu) {
      for (final b in khu) {
        if (a == b) continue;
        final nhanh = soDo.timDuong(a, b)!;
        final khac = soDo.duongKhac(nhanh);
        if (khac == null) continue;
        expect(khac.nut.first, a);
        expect(khac.nut.last, b);
        expect(khac.nut.toSet().length, khac.nut.length, reason: 'không đi vòng lại');
        expect(khac.tongMet, greaterThanOrEqualTo(nhanh.tongMet));
        expect(khac.tongMet, lessThanOrEqualTo(max(nhanh.tongMet * 3, nhanh.tongMet + 60)));
        expect(khac.nut, isNot(nhanh.nut));
      }
    }
  });

  test('Thời gian đi và câu so sánh hai tuyến', () {
    expect(thoiGianDi(88), '2 phút 10 giây');
    expect(thoiGianDi(30), '45 giây');
    expect(thoiGianDi(80), '2 phút');
    expect(soSanhTuyen(97, 88), 'Chậm hơn 15 giây');
    expect(soSanhTuyen(88, 88), 'Tương đương');
  });

  test('Khác tầng luôn có 2 tuyến', () {
    for (final a in khu) {
      for (final b in khu) {
        if (soDo.khu[a]!.tang == soDo.khu[b]!.tang) continue;
        expect(soDo.duongKhac(soDo.timDuong(a, b)!), isNotNull, reason: '$a → $b');
      }
    }
  });

  test('Các bước chỉ dẫn nối liền nhau và phủ hết tuyến', () {
    for (final a in khu) {
      for (final b in khu) {
        if (a == b) continue;
        final d = soDo.timDuong(a, b)!;
        for (final t in [d, ?soDo.duongKhac(d)]) {
          final buoc = soDo.cacBuoc(t);
          expect(buoc.first.tu, 0);
          expect(buoc.last.den, closeTo(t.tongMet, 0.01));
          for (var i = 1; i < buoc.length; i++) {
            expect(buoc[i].tu, closeTo(buoc[i - 1].den, 0.01));
          }
        }
      }
    }
  });

  test('Rẽ trái / phải đúng chiều', () {
    // Phòng khám tầng 1 ở bên trái hành lang, khu A ở phía trên: ra cửa rẽ trái, rồi lại rẽ trái
    expect(soDo.huongDan(soDo.timDuong('PK_1', 'KHU_A')!), [
      'Ra hành lang, rẽ trái, đi thẳng 23 m.',
      'Rẽ trái là tới Khu A · X-quang.',
    ]);
  });

  test('Dẫn đường: đi tới đâu quãng đường giảm tới đó, đếm bước dừng ở thang máy', () {
    final dd = DanDuong(soDo, 'PK_2', 'KHU_A');
    final tong = dd.conLai;
    dd.tien(2);
    expect(dd.conLai, closeTo(tong - 2, 0.01));
    dd.tien(1000);
    expect(dd.buocHienTai!.laThangMay, isTrue);
    expect(dd.tang, 2);
    dd.xongBuoc();
    expect(dd.tang, 1);
    dd.tien(1000);
    expect(dd.daDen, isTrue);
    expect(dd.conLai, 0);
  });

  test('Đổi tuyến: hai tuyến hoán đổi, quãng đường khớp với số đã báo', () {
    final dd = DanDuong(soDo, 'PK_2', 'KHU_A')..tien(1);
    final baoTruoc = dd.metTuyenKhac;
    expect(dd.dangDiNhanhNhat, isTrue);
    dd.doiTuyen();
    expect(dd.conLai, closeTo(baoTruoc, 0.01));
    expect(dd.dangDiNhanhNhat, isFalse);
    expect(dd.soDo.dacDiem(dd.duong!), 'Cầu thang bộ A');
  });

  test('Đếm bước chân: 20 bước đi đều, đứng yên thì không đếm', () {
    final dem = DemBuoc();
    final goc = DateTime(2026);
    var so = 0;
    for (var i = 0; i < 600; i++) {
      final t = i / 50; // 50 mẫu mỗi giây: 2 s đứng yên rồi 10 s đi 2 bước / giây
      final a = 9.8 + (t < 2 ? 0.05 * sin(i.toDouble()) : 2.5 * sin(2 * pi * 2 * (t - 2)));
      if (dem.mau(0, 0, a, goc.add(Duration(milliseconds: i * 20)))) so++;
      if (t < 2) expect(so, 0);
    }
    expect(so, inInclusiveRange(18, 21));
  });

  test('Mỗi dịch vụ và mỗi phòng khám đều đi tới được', () {
    for (final a in khu) {
      expect(soDo.timDuong('CONG', a), isNotNull, reason: a);
    }
  });

  test('Sang toà B phải qua cầu nối; tầng 4 không có cầu nối', () {
    expect(
      soDo.huongDan(soDo.timDuong('PK_2', 'SA_TIM')!).join(' '),
      contains('qua cầu nối sang Toà B'),
    );
    final d = soDo.timDuong('PK_4', 'NOI_TRU_1')!;
    expect({for (final m in d.nut) soDo.khu[m]!.tang}, contains(3));
  });

  group('Thứ tự đi tối ưu', () {
    // (phòng, cần nhịn ăn)
    ChiDinhCls cd(int i, (String, bool) p) => ChiDinhCls(
      id: i,
      thuTu: i,
      xong: false,
      dichVu: DichVuClsMuc(
        id: i, ten: 'DV$i', gia: 0, thoiGianPhut: 10, canNhinAn: p.$2, mucDich: '', chuanBi: '',
        maKhu: p.$1, tenKhu: p.$1, tang: soDo.khu[p.$1]!.tang,
      ),
    );
    const dv = [
      ('KHU_A', false), ('SIEU_AM', true), ('CT_SCAN', false), ('NUOC_TIEU', false),
      ('KHU_B', true), ('KHU_B', false), ('KHU_C', false), ('SA_TIM', false),
      ('HO_HAP', false), ('NOI_SOI', true),
    ];

    double tong(String pk, List<ChiDinhCls> ds) {
      final diem = [pk, for (final c in ds) c.dichVu.maKhu, pk];
      var m = 0.0;
      for (var i = 1; i < diem.length; i++) {
        m += soDo.timDuong(diem[i - 1], diem[i])!.tongMet;
      }
      return m;
    }

    Iterable<List<T>> hoanVi<T>(List<T> ds) sync* {
      if (ds.isEmpty) yield [];
      for (var i = 0; i < ds.length; i++) {
        for (final sau in hoanVi([...ds.sublist(0, i), ...ds.sublist(i + 1)])) {
          yield [ds[i], ...sau];
        }
      }
    }

    test('Khớp với cách thử hết mọi thứ tự', () {
      final ngau = Random(7);
      for (var lan = 0; lan < 25; lan++) {
        final ds = [for (final (i, p) in ([...dv]..shuffle(ngau)).take(2 + lan % 4).indexed) cd(i, p)];
        final pk = 'PK_${1 + lan % 4}';
        final kq = ThuTuDi.tinh(soDo, tu: pk, ve: pk, chiDinh: ds)!;
        final phongNhinAn = {for (final c in ds) if (c.dichVu.canNhinAn) c.dichVu.maKhu};
        bool hopLe(List<ChiDinhCls> t) {
          var gapPhongThuong = false;
          for (final c in t) {
            if (!phongNhinAn.contains(c.dichVu.maKhu)) gapPhongThuong = true;
            if (gapPhongThuong && phongNhinAn.contains(c.dichVu.maKhu)) return false;
          }
          return true;
        }

        final nganNhat = hoanVi(ds).where(hopLe).map((t) => tong(pk, t)).reduce(min);
        expect(kq.met, closeTo(nganNhat, 0.01));
        expect(kq.met, closeTo(tong(pk, kq.chiDinh), 0.01));
        expect(hopLe(kq.chiDinh), isTrue);
        expect(kq.chiDinh.map((c) => c.id).toSet(), ds.map((c) => c.id).toSet());
      }
    });

    test('Làm xong một phòng thì các phòng còn lại vẫn giữ thứ tự', () {
      final ds = [for (final (i, p) in [dv[0], dv[2], dv[6], dv[8], dv[9]].indexed) cd(i, p)];
      final dau = ThuTuDi.tinh(soDo, tu: 'PK_3', ve: 'PK_3', chiDinh: ds)!.chiDinh;
      final sau = ThuTuDi.tinh(
        soDo, tu: dau.first.dichVu.maKhu, ve: 'PK_3', chiDinh: dau.sublist(1),
      )!;
      expect(sau.chiDinh.map((c) => c.id), dau.sublist(1).map((c) => c.id));
    });
  });
}
