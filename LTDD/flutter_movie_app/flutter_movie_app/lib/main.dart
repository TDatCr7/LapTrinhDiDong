import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/home_page.dart';
import 'pages/login_page.dart';
import 'pages/register_page.dart';
import 'pages/cart_page.dart';

import 'pages/movie_detail_page.dart';
import 'pages/showtime_page.dart';
import 'pages/seat_selection_page.dart';
import 'pages/snack_page.dart';
import 'pages/payment_page.dart';
import 'pages/ticket_success_page.dart';

class AppRoutes {
  static const home = '/home';
  static const login = '/login';
  static const register = '/register';
  static const cart = '/cart';

  static const movieDetail = '/movie-detail';
  static const showtimes = '/showtimes';
  static const seats = '/seats';
  static const snacks = '/snacks';
  static const payment = '/payment';
  static const ticketSuccess = '/ticket-success';
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final token = prefs.getString('jwt_token') ?? prefs.getString('token');
  final userId = prefs.getInt('user_id') ?? int.tryParse(prefs.getString('userId') ?? '');
  runApp(MyApp(isLoggedIn: token != null, userId: userId));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  final int? userId;
  const MyApp({super.key, required this.isLoggedIn, required this.userId});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cinema App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.deepPurple),
      initialRoute: isLoggedIn ? AppRoutes.home : AppRoutes.login,
      routes: {
        AppRoutes.home: (_) => const HomePage(),
        AppRoutes.login: (_) => const LoginPage(),
        AppRoutes.register: (_) => const RegisterPage(),
        AppRoutes.cart: (_) => (userId != null) ? CartPage(userId: userId!) : const LoginPage(),
      },
      onGenerateRoute: (settings) {
        // ✅ ép kiểu an toàn, không gây _TypeError
        final Map<String, dynamic> m = (settings.arguments is Map)
            ? Map<String, dynamic>.from(settings.arguments as Map)
            : <String, dynamic>{};

        switch (settings.name) {
          case AppRoutes.movieDetail:
            return MaterialPageRoute(
              builder: (_) => MovieDetailPage(
                movieId: m['movieId']?.toString() ?? '',
                title: m['title']?.toString() ?? '',
                posterUrl: m['posterUrl']?.toString()       // nếu bạn dùng key này
                    ?? m['posterAsset']?.toString()         // hoặc key cũ
                    ?? '',
                overview: m['overview']?.toString() ?? '',
                trailerUrl: m['trailerUrl']?.toString() ?? '',
                // các field phụ nếu có:
                releaseDate: '${m['releaseDate'] ?? ''}',
                durationMin: int.tryParse('${m['durationMin'] ?? 0}') ?? 0,
                ageRating  : '${m['ageRating'] ?? ''}',
                genres     : '${m['genres'] ?? ''}',
                director   : '${m['director'] ?? ''}',
                cast       : '${m['cast'] ?? ''}',
                languages  : '${m['languages'] ?? ''}',
              ),
            );

          case AppRoutes.showtimes:
            return MaterialPageRoute(
              builder: (_) => ShowtimePage(
                movieId: m['movieId']?.toString() ?? '',
                movieTitle: m['movieTitle']?.toString() ?? '',
              ),
            );

          case AppRoutes.seats:
            return MaterialPageRoute(
              builder: (_) => SeatSelectionPage(
                movieTitle: m['movieTitle']?.toString() ?? '',
                showtimeId: m['showtimeId']?.toString() ?? '',
              ),
            );

          case AppRoutes.snacks:
          case '/snacks-select':
            return MaterialPageRoute(
              builder: (_) => SnackPage(
                movieTitle: m['movieTitle']?.toString() ?? '',
                showtimeId: m['showtimeId']?.toString() ?? '',
                selectedSeatIds:
                List<String>.from(m['selectedSeatIds'] as List? ?? const []),
                seatTotal: (m['seatTotal'] is int)
                    ? m['seatTotal'] as int
                    : int.tryParse('${m['seatTotal'] ?? 0}') ?? 0,
              ),
            );

          case AppRoutes.payment:
            return MaterialPageRoute(
              builder: (_) => PaymentPage(
                movieTitle: m['movieTitle']?.toString() ?? '',
                showtimeId: m['showtimeId']?.toString() ?? '',
                selectedSeatIds:
                List<String>.from(m['selectedSeatIds'] as List? ?? const []),
                snacks: List<Map<String, dynamic>>.from(
                    m['snacks'] as List? ?? const []),
                grandTotal: (m['grandTotal'] is int)
                    ? m['grandTotal'] as int
                    : int.tryParse('${m['grandTotal'] ?? 0}') ?? 0,
              ),
            );

          case AppRoutes.ticketSuccess:
            return MaterialPageRoute(
              builder: (_) => TicketSuccessPage(
                qrData: m['qrData']?.toString() ?? '',
                orderId: m['orderId']?.toString() ?? '',
                movieTitle: m['movieTitle']?.toString() ?? '',
              ),
            );
        }
        return null;
      },

    );
  }
}
