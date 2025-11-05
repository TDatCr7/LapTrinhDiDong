import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:carousel_slider/carousel_slider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'order_history_page.dart';


import '../services/auth_service.dart';
import 'store_page.dart';
import 'showtime_page.dart';

// =================== CONFIG ===================
const String apiBase = "http://10.0.2.2:3000";

// =================== MODEL ===================
// =================== MODEL ===================
// =================== MODEL ===================
class Movie {
  final String id;
  final String title;
  final String posterUrl;
  final String summary;
  final String trailerUrl;
  final int durationMin;
  final String releaseDate; // YYYY-MM-DD
  final bool isNow;         // Status = 1

  // >>> BỔ SUNG THÔNG TIN CHI TIẾT – RÕ KIỂU String <<<
  final String ageRating;
  final String genres;
  final String director;
  final String cast;
  final String languages;

  const Movie({
    required this.id,
    required this.title,
    required this.posterUrl,
    required this.summary,
    required this.trailerUrl,
    required this.durationMin,
    required this.releaseDate,
    required this.isNow,
    this.ageRating = '',
    this.genres = '',
    this.director = '',
    this.cast = '',
    this.languages = '',
  });

  // Helper ép mọi thứ về String an toàn
  static String _str(dynamic v) => (v ?? '').toString();

  factory Movie.fromApi(Map<String, dynamic> m) => Movie(
    id: _str(m['movieId'] ?? m['Movie_ID']),
    title: _str(m['title'] ?? m['Title'] ?? 'Không rõ tiêu đề'),
    posterUrl: _str(m['posterUrl'] ?? m['Poster_URL']),
    summary: _str(m['summary'] ?? m['Summary']),
    trailerUrl: _str(m['trailerUrl'] ?? m['Trailer_URL']),
    durationMin: int.tryParse(_str(m['durationMin'] ?? m['Duration_Min'])) ?? 0,
    releaseDate: _str(m['releaseDate'] ?? m['Release_Date']),
    isNow: (m['status'] ?? m['Status'] ?? 1) == true ||
        (m['status'] ?? m['Status'] ?? 1) == 1,

    // >>> các field bổ sung, ép String tuyệt đối
    ageRating: _str(m['ageRating'] ?? m['Age_Rating']),
    genres: _str(m['genres']),
    director: _str(m['director']),
    cast: _str(m['cast']),
    languages: _str(m['languages']),
  );

  String get timeLabel {
    try {
      if (releaseDate.isEmpty) return '${durationMin} phút';
      final d = DateTime.tryParse(releaseDate);
      if (d != null) {
        final formatted =
            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
        return '${durationMin} phút - $formatted';
      }
    } catch (_) {}
    // fallback nếu parse lỗi
    final p = releaseDate.split('-');
    if (p.length >= 3) {
      return '${durationMin} phút - ${p[2]}/${p[1]}/${p[0]}';
    }
    return '${durationMin} phút';
  }


  String get posterResolved {
    if (posterUrl.isEmpty) return '';
    if (posterUrl.startsWith('http')) return posterUrl;
    if (posterUrl.startsWith('assets/')) return posterUrl;
    return '$apiBase/$posterUrl';
  }
}



// =================== UI ===================
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _Tab { now, upcoming }

class _HomePageState extends State<HomePage> {
  String? _username;
  String? _userPhoto;
  bool _loading = true;

  _Tab _tab = _Tab.now;
  int _currentIndex = 0;

  List<Movie> _now = [];
  List<Movie> _upcoming = [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }
  Future<void> _openOrderHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getInt('user_id') ?? int.tryParse(prefs.getString('userId') ?? '');
    if (uid == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bạn cần đăng nhập để xem lịch sử đặt vé')),
      );
      return;
    }
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OrderHistoryPage(userId: uid)),
    );
  }


  Future<void> _bootstrap() async {
    await _loadUserProfile();
    await Future.wait([_fetchMoviesNow(), _fetchMoviesUpcoming()]);
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _loadUserProfile() async {
    final loggedIn = await AuthService.isLoggedIn();
    if (!loggedIn) return;
    final profile = await AuthService.getProfile();
    if (!mounted) return;
    setState(() {
      _username = profile?['name'] ?? profile?['email'] ?? 'Người dùng';
      _userPhoto = profile?['picture'] ?? profile?['avatar'];
    });
  }

  Future<void> _fetchMoviesNow() async {
    try {
      final r = await http.get(Uri.parse('$apiBase/api/movies?status=now'));
      if (r.statusCode == 200) {
        final List list = jsonDecode(r.body);
        _now = list.map((e) => Movie.fromApi(e)).toList();
      }
    } catch (e) {
      debugPrint('❌ load now error: $e');
    }
  }

  Future<void> _fetchMoviesUpcoming() async {
    try {
      final r = await http.get(Uri.parse('$apiBase/api/movies?status=upcoming'));
      if (r.statusCode == 200) {
        final List list = jsonDecode(r.body);
        _upcoming = list.map((e) => Movie.fromApi(e)).toList();
      }
    } catch (e) {
      debugPrint('❌ load upcoming error: $e');
    }
  }

  void _signOut() async {
    await AuthService.logout();
    if (!mounted) return;
    setState(() {
      _username = null;
      _userPhoto = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã đăng xuất thành công')),
    );
    Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.redAccent)),
      );
    }

    final list = _tab == _Tab.now ? _now : _upcoming;

    return Scaffold(
      backgroundColor: Colors.black,
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(color: Colors.redAccent),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 35,
                      backgroundImage: _userPhoto != null
                          ? NetworkImage(_userPhoto!)
                          : const AssetImage("assets/img_4.png") as ImageProvider,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _username ?? 'Khách vãng lai',
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
            if (_username == null)
              ListTile(
                leading: const Icon(Icons.login, color: Colors.black87),
                title: const Text('Đăng nhập'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.pushNamed(context, '/login');
                },
              )
            else ...[
              ListTile(
                leading: const Icon(Icons.account_circle, color: Colors.black87),
                title: const Text('Thông tin tài khoản'),
                onTap: () {
                  Navigator.pop(context);
                  _showUserInfo(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.black87),
                title: const Text('Đăng xuất'),
                onTap: () {
                  Navigator.pop(context);
                  _signOut();
                },
              ),
            ],
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ===== App bar =====
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Builder(
                    builder: (context) => GestureDetector(
                      onTap: () => Scaffold.of(context).openDrawer(),
                      child: const Icon(Icons.person, color: Colors.white),
                    ),
                  ),
                  Image.asset('assets/img.png', height: 120),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.menu, color: Colors.white),
                    color: const Color(0xFF1E1E1E),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    onSelected: (value) {
                      if (value == 'Cửa hàng') {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const StorePage()));
                      } else if (value == 'Lịch sử đặt vé') {
                        _openOrderHistory();
                      }
                    },
                    itemBuilder: (BuildContext context) => const [

                      PopupMenuItem(
                        value: 'Lịch sử đặt vé',
                        child: Row(
                          children: [
                            Icon(Icons.receipt_long, color: Colors.purple),
                            SizedBox(width: 8),
                            Text('Lịch sử đặt vé', style: TextStyle(color: Colors.white)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ===== Tabs =====
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _tabButton("Đang chiếu", _tab == _Tab.now, () {
                    setState(() => _tab = _Tab.now);
                  }),
                  const SizedBox(width: 20),
                  _tabButton("Sắp chiếu", _tab == _Tab.upcoming, () {
                    setState(() => _tab = _Tab.upcoming);
                  }),
                ],
              ),
            ),

            // ===== Carousel =====
            Expanded(
              child: list.isEmpty
                  ? const Center(
                child: Text(
                  "Không có phim",
                  style: TextStyle(color: Colors.white70),
                ),
              )
                  : CarouselSlider.builder(
                itemCount: list.length,
                itemBuilder: (context, index, realIndex) {
                  final movie = list[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      children: [
                        // Ảnh poster (tap vào => đi trang chi tiết)
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                '/movie-detail',
                                arguments: {
                                  'movieId'    : movie.id,
                                  'title'      : movie.title,
                                  'posterAsset': movie.posterUrl,     // asset hoặc url
                                     // dùng cùng 1 key với trang chi tiết và đưa URL tuyệt đối:
                                  'posterUrl'  : movie.posterResolved,
                                  'trailerUrl' : movie.trailerUrl,
                                  'overview'   : movie.summary,

                                  'releaseDate': movie.releaseDate,
                                  'durationMin': movie.durationMin,
                                  'ageRating'  : movie.ageRating,
                                  'genres'     : movie.genres,
                                  'director'   : movie.director,
                                  'cast'       : movie.cast,
                                  'languages'  : movie.languages,
                                },
                              );


                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: _buildPoster(movie.posterResolved),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          movie.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        Text(
                          movie.timeLabel,
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        // Nút Đặt vé (chỉ hiện khi đang chiếu)
                        if (movie.isNow)
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ShowtimePage(
                                    movieId: movie.id,
                                    movieTitle: movie.title,
                                  ),
                                ),
                              );
                            },
                            child: const Text("Đặt vé"),
                          ),
                      ],
                    ),
                  );
                },
                options: CarouselOptions(
                  height: 500,
                  enlargeCenterPage: true,
                  autoPlay: true,
                  autoPlayInterval: const Duration(seconds: 4),
                  onPageChanged: (index, reason) {
                    setState(() => _currentIndex = index);
                  },
                ),
              ),
            ),

            // ===== Dots =====
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: (list.isEmpty ? [0] : List.generate(list.length, (i) => i))
                  .map((i) => Container(
                width: 8,
                height: 8,
                margin:
                const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color:
                  _currentIndex == i ? Colors.redAccent : Colors.grey,
                ),
              ))
                  .toList(),
            ),

            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                "Rạp Chiếu Phim CINEMA HCM",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(String text, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        text,
        style: TextStyle(
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
          color: active ? Colors.white : Colors.grey,
        ),
      ),
    );
  }

  Widget _buildPoster(String url) {
    if (url.isEmpty) {
      return const Icon(Icons.image_not_supported, size: 80, color: Colors.grey);
    }
    if (url.startsWith('assets/')) {
      return Image.asset(
        url,
        fit: BoxFit.cover,
        width: double.infinity,
        errorBuilder: (_, __, ___) =>
        const Icon(Icons.broken_image, size: 80, color: Colors.grey),
      );
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      errorBuilder: (_, __, ___) =>
      const Icon(Icons.broken_image, size: 80, color: Colors.grey),
    );
  }

  void _showUserInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thông tin tài khoản'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 30,
              backgroundImage: _userPhoto != null
                  ? NetworkImage(_userPhoto!)
                  : const AssetImage("assets/img_4.png") as ImageProvider,
            ),
            const SizedBox(height: 10),
            Text(_username ?? 'Không rõ tên'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }
}
