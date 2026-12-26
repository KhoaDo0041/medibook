import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medibook_flutter/core/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Máy chủ Render đang ngủ trả 429: app phải tự chờ rồi gửi lại.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    // Supabase nghe đường dẫn mở app qua plugin, không có khi kiểm thử
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/messages'),
      (_) async => null,
    );
    await Supabase.initialize(url: 'http://localhost', publishableKey: 'x');
    Api.choKhi429 = const [Duration.zero, Duration.zero, Duration.zero];
  });

  Future<(Object?, int)> goi(List<http.Response> tl) async {
    var n = 0;
    Object? kq;
    await http.runWithClient(() async {
      try {
        kq = await Api.get('/x');
      } on LoiApi catch (e) {
        kq = e.thongBao;
      }
    }, () => MockClient((_) async => tl[n++ < tl.length ? n - 1 : tl.length - 1]));
    return (kq, n);
  }

  test('429 rồi thức dậy: thành công', () async {
    final (kq, n) = await goi([http.Response('', 429), http.Response('', 429), http.Response('{"a":1}', 200)]);
    expect(kq, {'a': 1});
    expect(n, 3);
  });

  test('429 mãi: báo rõ lý do sau 4 lần gọi', () async {
    final (kq, n) = await goi([http.Response('', 429)]);
    expect(kq, contains('đang khởi động'));
    expect(n, 4);
  });

  test('429 do API giới hạn: không gửi lại, hiện câu của API', () async {
    final (kq, n) = await goi([
      http.Response('{"message":"Qua nhanh"}', 429),
    ]);
    expect(kq, 'Qua nhanh');
    expect(n, 1);
  });
}
