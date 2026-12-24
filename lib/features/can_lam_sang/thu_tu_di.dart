import 'mo_hinh_cls.dart';
import 'so_do.dart';

/// Thứ tự đi các phòng cận lâm sàng ngắn nhất: phòng khám → các phòng → quay lại phòng khám.
///
/// Đây là bài toán người du lịch (TSP) cỡ nhỏ. Các chỉ định cùng phòng được gộp thành một điểm,
/// khoảng cách giữa hai điểm lấy từ Dijkstra, rồi tìm thứ tự bằng quy hoạch động trên tập con
/// (Held – Karp): O(2ⁿ · n²), với tối đa 6 chỉ định là tức thời và luôn cho kết quả tối ưu.
/// Ràng buộc: phòng có dịch vụ cần nhịn ăn phải đi trước, để bệnh nhân sớm được ăn uống.
class ThuTuDi {
  /// Các chỉ định theo thứ tự nên đi.
  final List<ChiDinhCls> chiDinh;

  /// Tổng quãng đường theo thứ tự này và theo thứ tự ban đầu (đi lần lượt theo tầng).
  final double met;
  final double metBanDau;

  const ThuTuDi(this.chiDinh, this.met, this.metBanDau);

  double get tietKiem => metBanDau - met;

  /// Trả về null nếu sơ đồ thiếu đường tới một phòng nào đó.
  static ThuTuDi? tinh(SoDoBenhVien soDo, {
    required String tu,
    required String ve,
    required List<ChiDinhCls> chiDinh,
  }) {
    if (chiDinh.isEmpty) return const ThuTuDi([], 0, 0);

    // 1. Gộp theo phòng, giữ thứ tự xuất hiện ban đầu
    final theoPhong = <String, List<ChiDinhCls>>{};
    for (final c in chiDinh) {
      (theoPhong[c.dichVu.maKhu] ??= []).add(c);
    }
    final phong = theoPhong.keys.toList();
    final n = phong.length;
    final nhinAn = [
      for (final p in phong) theoPhong[p]!.any((c) => c.dichVu.canNhinAn),
    ];
    var tapNhinAn = 0;
    for (var i = 0; i < n; i++) {
      if (nhinAn[i]) tapNhinAn |= 1 << i;
    }

    // 2. Bảng khoảng cách
    double? kc(String a, String b) => soDo.timDuong(a, b)?.tongMet;
    final tuDen = [for (final p in phong) kc(tu, p)];
    final denVe = [for (final p in phong) kc(p, ve)];
    final giua = [
      for (final a in phong) [for (final b in phong) kc(a, b)],
    ];
    if ([...tuDen, ...denVe, for (final h in giua) ...h].contains(null)) return null;

    // 3. tot[tap][i]: quãng đường ngắn nhất đi hết các phòng trong tập và đang đứng ở phòng i
    final tatCa = (1 << n) - 1;
    final tot = [for (var t = 0; t <= tatCa; t++) List.filled(n, double.infinity)];
    final truoc = [for (var t = 0; t <= tatCa; t++) List.filled(n, -1)];
    // Phòng i được đi tiếp khi: i cần nhịn ăn, hoặc mọi phòng cần nhịn ăn đã đi xong
    bool duocDi(int daDi, int i) => nhinAn[i] || (daDi & tapNhinAn) == tapNhinAn;

    for (var i = 0; i < n; i++) {
      if (duocDi(0, i)) tot[1 << i][i] = tuDen[i]!;
    }
    for (var tap = 1; tap <= tatCa; tap++) {
      for (var i = 0; i < n; i++) {
        if (tot[tap][i] == double.infinity) continue;
        for (var j = 0; j < n; j++) {
          if (tap & (1 << j) != 0 || !duocDi(tap, j)) continue;
          final moi = tot[tap][i] + giua[i][j]!;
          final tapMoi = tap | (1 << j);
          if (moi < tot[tapMoi][j] - 1e-6) {
            tot[tapMoi][j] = moi;
            truoc[tapMoi][j] = i;
          }
        }
      }
    }

    // 4. Chọn phòng cuối cùng rồi lần ngược lại thứ tự
    double tong(int i) => tot[tatCa][i] + denVe[i]!;
    var cuoi = 0;
    for (var i = 1; i < n; i++) {
      if (tong(i) < tong(cuoi) - 1e-6) cuoi = i;
    }
    final met = tong(cuoi);
    final thuTu = <int>[];
    for (var tap = tatCa, i = cuoi; i >= 0;) {
      thuTu.add(i);
      final t = truoc[tap][i];
      tap &= ~(1 << i);
      i = t;
    }

    // 5. Quãng đường nếu đi theo thứ tự ban đầu
    var metBanDau = tuDen[0]! + denVe[n - 1]!;
    for (var i = 1; i < n; i++) {
      metBanDau += giua[i - 1][i]!;
    }
    return ThuTuDi(
      [for (final i in thuTu.reversed) ...theoPhong[phong[i]]!],
      met,
      metBanDau,
    );
  }
}
