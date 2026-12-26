import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'supabase_client.dart';

/// Lỗi khi gọi Web API, đã có thông báo tiếng Việt để hiện cho người dùng.
class LoiApi implements Exception {
  final String thongBao;
  final int? maHttp;
  const LoiApi(this.thongBao, {this.maHttp});
  @override
  String toString() => thongBao;
}

/// Gọi MediBook Web API (ASP.NET Core, deploy trên Render).
///
/// Mỗi yêu cầu gửi kèm access token của Supabase Auth trong header
/// `Authorization: Bearer ...`; API kiểm tra token rồi mới truy vấn database.
class Api {
  Api._();

  /// Render bản miễn phí "ngủ" sau 15 phút không dùng, lần gọi đầu có thể mất ~50 giây.
  static const _thoiGianCho = Duration(seconds: 60);

  /// Các lần chờ trước khi gửi lại khi gặp 429 (kiểm thử đặt lại cho nhanh).
  static List<Duration> choKhi429 = const [
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
  ];

  static Map<String, String> _header() {
    final token = supabase.auth.currentSession?.accessToken;
    return {
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  static Uri _uri(String duong, [Map<String, String>? thamSo]) =>
      Uri.parse('${ApiConfig.baseUrl}$duong').replace(queryParameters: thamSo);

  static Future<dynamic> get(String duong, {Map<String, String>? thamSo}) =>
      _gui(() => http.get(_uri(duong, thamSo), headers: _header()));

  static Future<dynamic> post(String duong, [Object? body]) => _gui(
    () => http.post(
      _uri(duong),
      headers: _header(),
      body: body == null ? null : jsonEncode(body),
    ),
  );

  static Future<dynamic> _gui(Future<http.Response> Function() yeuCau) async {
    http.Response res;
    try {
      res = await yeuCau().timeout(_thoiGianCho);
      // 429 không kèm câu báo của API là do cổng Render chặn trước khi tới API (máy chủ đang ngủ
      // hoặc khởi động). Yêu cầu chưa được xử lý nên gửi lại an toàn, kể cả POST.
      for (final cho in choKhi429) {
        if (res.statusCode != 429 || _cauBao(res) != null) break;
        await Future.delayed(cho);
        res = await yeuCau().timeout(_thoiGianCho);
      }
    } on TimeoutException {
      throw const LoiApi('Máy chủ phản hồi quá lâu. Vui lòng thử lại.');
    } catch (_) {
      throw const LoiApi('Không kết nối được máy chủ. Kiểm tra kết nối mạng.');
    }

    final noiDung = utf8.decode(res.bodyBytes);
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (noiDung.isEmpty) return null;
      return jsonDecode(noiDung);
    }
    if (res.statusCode == 401) {
      throw const LoiApi(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        maHttp: 401,
      );
    }
    throw LoiApi(
      _cauBao(res) ??
          (res.statusCode == 429
              ? 'Máy chủ đang khởi động hoặc quá tải. Vui lòng đợi 1 phút rồi thử lại.'
              : 'Có lỗi xảy ra (mã ${res.statusCode}), vui lòng thử lại'),
      maHttp: res.statusCode,
    );
  }

  /// Câu báo lỗi do API trả về, null nếu không có.
  static String? _cauBao(http.Response res) {
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      return j is Map && j['message'] is String ? j['message'] as String : null;
    } catch (_) {
      return null;
    }
  }
}
