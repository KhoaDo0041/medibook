import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'cau_hinh_ai.dart';

/// Nạp model trên máy chủ Ollama TRƯỚC khi hỏi.
///
/// Model đã nằm trong bộ nhớ thì trả lời trong vài chục giây, nhưng lần nạp đầu phải đọc hơn 3 GB
/// từ ổ đĩa, ổ cứng HDD có thể mất vài phút. Tách riêng bước này để thời gian chờ của câu hỏi
/// không bị tính lẫn thời gian đọc đĩa, và để giao diện nói đúng là đang chờ gì.
class MayChuAi {
  MayChuAi._();

  /// Cố định một cỡ ngữ cảnh cho mọi lần gọi Qwen: đổi num_ctx là Ollama phải nạp lại model.
  /// 4096 đủ cho lời dặn (~1.100 token) + ảnh 1024px (~1.000 token) + câu trả lời.
  static const numCtx = 4096;

  /// Giữ model trong bộ nhớ bao lâu sau câu hỏi cuối.
  static const giuModel = '4h';

  static const _choNap = Duration(minutes: 6);

  /// true khi đang phải chờ đọc model từ đĩa (quá 2 giây).
  static final dangNap = ValueNotifier<bool>(false);

  static final _dangCho = <String, Future<void>>{};

  /// Chờ tới khi [model] sẵn sàng. Đã nạp rồi thì gần như tức thì. Nhiều nơi gọi cùng lúc thì
  /// dùng chung một lần nạp. Ném lỗi của http nếu không kết nối được hoặc quá thời gian.
  static Future<void> nap(String model, {int numCtx = numCtx}) {
    final khoa = '${CauHinhAi.mayChu}|$model|$numCtx';
    return _dangCho[khoa] ??= _nap(model, numCtx).whenComplete(() {
      // Không trả về giá trị của remove(): đó chính là Future này, sẽ tự chờ mình mãi
      _dangCho.remove(khoa);
    });
  }

  static Future<void> _nap(String model, int numCtx) async {
    // Máy chủ tắt hoặc sai IP thì báo ngay, không bắt người dùng đợi hết 6 phút
    try {
      await http
          .get(Uri.parse('${CauHinhAi.mayChu}/api/version'))
          .timeout(const Duration(seconds: 6));
    } on TimeoutException {
      throw http.ClientException('Không thấy máy chủ ${CauHinhAi.mayChu}');
    }

    final hen = Timer(const Duration(seconds: 2), () => dangNap.value = true);
    try {
      var res = await _goiNap(model, numCtx);
      // Ollama tự bỏ cuộc nếu nạp quá 5 phút; lần hai nhanh hơn vì tệp đã đọc dở vào RAM
      if (res.statusCode >= 500) res = await _goiNap(model, numCtx);
      if (res.statusCode == 404) throw const ThieuModelAi();
      if (res.statusCode != 200) throw Exception('Nạp model lỗi ${res.statusCode}: ${res.body}');
    } finally {
      hen.cancel();
      dangNap.value = false;
    }
  }

  static Future<http.Response> _goiNap(String model, int numCtx) => http
      .post(
        Uri.parse('${CauHinhAi.mayChu}/api/generate'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': model,
          'keep_alive': giuModel,
          'options': {'num_ctx': numCtx},
        }),
      )
      .timeout(_choNap);
}

/// Máy chủ chưa tải model này (cần `ollama pull`).
class ThieuModelAi implements Exception {
  const ThieuModelAi();
}
