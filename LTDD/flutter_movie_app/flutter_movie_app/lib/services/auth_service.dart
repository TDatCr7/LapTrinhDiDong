// lib/services/auth_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const String baseUrl = 'http://10.0.2.2:3000/api';

  // ---------------- OTP ----------------
  static Future<String> sendOtp(String email) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/send-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email}),
      );
      final data = jsonDecode(r.body);
      return r.statusCode == 200
          ? (data['message'] ?? 'Đã gửi OTP thành công!')
          : (data['message'] ?? 'Gửi OTP thất bại!');
    } catch (e) {
      print('❌ Lỗi khi gửi OTP: $e');
      return 'Không thể kết nối đến máy chủ.';
    }
  }

  static Future<String> verifyOtp(String email, String otp) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'otp': otp}),
      );
      final data = jsonDecode(r.body);
      return r.statusCode == 200
          ? (data['message'] ?? 'OTP chính xác!')
          : (data['message'] ?? 'Mã OTP không đúng hoặc đã hết hạn.');
    } catch (e) {
      print('❌ Lỗi khi xác minh OTP: $e');
      return 'Không thể kết nối đến máy chủ.';
    }
  }

  // ---------------- Register ----------------
  static Future<String> register(String email, String password) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );
      final data = jsonDecode(r.body);
      return r.statusCode == 200
          ? (data['message'] ?? 'Đăng ký thành công!')
          : (data['message'] ?? 'Đăng ký thất bại!');
    } catch (e) {
      print('❌ Lỗi khi đăng ký: $e');
      return 'Không thể kết nối đến máy chủ.';
    }
  }

  // ---------------- Login ----------------
  // Lưu token (string) + userId (string). Trả true/false.
  static Future<bool> login(String email, String password) async {
    try {
      final r = await http.post(
        Uri.parse('$baseUrl/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );

      print('🔐 [login] Status: ${r.statusCode}');
      print('🔐 [login] Body: ${r.body}');

      if (r.statusCode != 200) {
        // log lỗi nếu có
        try {
          final data = jsonDecode(r.body);
          print('⚠️ Lỗi đăng nhập: ${data['message']}');
        } catch (_) {}
        return false;
      }

      final data = jsonDecode(r.body) as Map<String, dynamic>;
      final prefs = await SharedPreferences.getInstance();

      // token
      final token = data['token']?.toString();
      if (token == null || token.isEmpty) return false;
      await prefs.setString('token', token);

      // ---- chuẩn hoá userId -> String ----
      String? userIdStr;
      if (data['user'] is Map) {
        final u = data['user'] as Map;
        final raw = u['_id'] ?? u['id'];
        userIdStr = raw?.toString();
      } else if (data['userId'] != null) {
        userIdStr = data['userId'].toString();
      }

      // fallback an toàn
      userIdStr ??= email.hashCode.toString();

      await prefs.setString('userId', userIdStr); // ✅ lưu dạng String
      await prefs.setString('email', email);
      print('✅ Đã lưu userId (String): $userIdStr');

      // nếu trước đây đã từng lưu kiểu int -> xoá để tránh lẫn
      await prefs.remove('user_id');
      return true;
    } catch (e) {
      print('❌ Lỗi khi đăng nhập: $e');
      return false;
    }
  }

  // ---------------- Profile ----------------
  static Future<Map<String, dynamic>?> getProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    if (token == null) return null;

    try {
      final r = await http.get(
        Uri.parse('$baseUrl/profile'),
        headers: {'Authorization': 'Bearer $token'},
      );
      return r.statusCode == 200
          ? jsonDecode(r.body) as Map<String, dynamic>
          : null;
    } catch (e) {
      print('❌ Lỗi khi lấy profile: $e');
      return null;
    }
  }

  // ---------------- userId getter (String) ----------------
  static Future<String?> getUserId() async {
    final prefs = await SharedPreferences.getInstance();

    // migrate: nếu trước đây lưu int thì chuyển sang string một lần
    final oldInt = prefs.getInt('userId');
    if (oldInt != null) {
      final s = oldInt.toString();
      await prefs.setString('userId', s);
      await prefs.remove('userId'); // không cần giữ bản int
      return s;
    }

    return prefs.getString('userId'); // ✅ luôn trả String?
  }

  // ---------------- Logout / isLoggedIn ----------------
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('userId');
    await prefs.remove('email');
  }

  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    final tokenOk = (prefs.getString('token') ?? '').isNotEmpty;
    final userOk = (prefs.getString('userId') ?? '').isNotEmpty;
    return tokenOk && userOk;
  }
}
