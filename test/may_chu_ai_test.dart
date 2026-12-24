import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medibook_flutter/features/tro_ly_ai/may_chu_ai.dart';

void main() {
  test('Nhiều nơi gọi cùng lúc chỉ nạp một lần', () async {
    var lan = 0;
    await http.runWithClient(() async {
      await Future.wait([MayChuAi.nap('m'), MayChuAi.nap('m')]);
      expect(lan, 1);
    }, () => MockClient((q) async {
      if (q.url.path.endsWith('generate')) {
        lan++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      return http.Response('{}', 200);
    }));
  });

  test('Ollama bỏ cuộc vì nạp quá 5 phút (500) thì thử lại một lần', () async {
    var lan = 0;
    await http.runWithClient(() => MayChuAi.nap('m'), () => MockClient((q) async {
      if (!q.url.path.endsWith('generate')) return http.Response('{}', 200);
      return http.Response('{}', ++lan == 1 ? 500 : 200);
    }));
    expect(lan, 2);
    expect(MayChuAi.dangNap.value, isFalse);
  });

  test('Chưa tải model', () async {
    await http.runWithClient(
      () => expectLater(MayChuAi.nap('m'), throwsA(isA<ThieuModelAi>())),
      () => MockClient((q) async => http.Response('{}', q.url.path.endsWith('generate') ? 404 : 200)),
    );
  });
}
