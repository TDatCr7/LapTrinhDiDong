
// lib/pages/movie_detail_page.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'showtime_page.dart';

class MovieDetailPage extends StatelessWidget {
  final String movieId;

  final String title;
  final String overview;

  /// Hình đại diện: có thể là URL tuyệt đối (http...) hoặc asset nội bộ (assets/…)
  final String posterUrl;

  /// Link trailer YouTube (lưu trong DB)
  final String trailerUrl;

  /// Dữ liệu hiển thị bổ sung (nếu thiếu thì để chuỗi rỗng)
  final String releaseDate; // "YYYY-MM-DD"
  final int durationMin;    // ví dụ: 110
  final String ageRating;   // ví dụ: "T13"
  final String genres;      // ví dụ: "Hoạt Hình"
  final String director;    // ví dụ: "Shouta Goshozono"
  final String cast;        // ví dụ: "Diễn viên A, B, C"
  final String languages;   // ví dụ: "Tiếng Nhật – Phụ đề Tiếng Việt, Tiếng Anh"

  const MovieDetailPage({
    super.key,
    required this.movieId,
    required this.title,
    required this.posterUrl,
    required this.overview,
    required this.trailerUrl,
    this.releaseDate = "",
    this.durationMin = 0,
    this.ageRating = "",
    this.genres = "",
    this.director = "",
    this.cast = "",
    this.languages = "",
  });

  // ---------- Helpers ----------
// ...

  Future<void> _openTrailer(BuildContext context) async {
    if (trailerUrl.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phim chưa có link trailer')),
      );
      return;
    }

    // Rút VIDEO_ID từ các dạng URL phổ biến
    String? _youTubeIdFromUrl(String url) {
      final u = Uri.tryParse(url);
      if (u == null) return null;

      // https://www.youtube.com/watch?v=VIDEO_ID
      if (u.host.contains('youtube.com') && u.path == '/watch') {
        return u.queryParameters['v'];
      }
      // https://youtu.be/VIDEO_ID
      if (u.host.contains('youtu.be') && u.pathSegments.isNotEmpty) {
        return u.pathSegments.first;
      }
      // youtube.com/shorts/VIDEO_ID
      if (u.host.contains('youtube.com') &&
          u.pathSegments.isNotEmpty &&
          (u.pathSegments.first == 'shorts')) {
        return u.pathSegments.elementAt(1);
      }
      return null;
    }

    final id = _youTubeIdFromUrl(trailerUrl);

    // 1) Thử mở app YouTube (nếu cài)
    if (id != null) {
      final uriApp = Uri.parse('vnd.youtube:$id'); // scheme của YouTube app
      if (await canLaunchUrl(uriApp)) {
        final ok = await launchUrl(
          uriApp,
          mode: LaunchMode.externalNonBrowserApplication, // ✅ mở app, không phải browser
        );
        if (ok) return;
      }
    }

    // 2) Fallback: mở link https ở **ngoài** app (Chrome)
    final uriWeb = Uri.parse(trailerUrl);
    if (await canLaunchUrl(uriWeb)) {
      await launchUrl(uriWeb, mode: LaunchMode.externalApplication);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Không mở được trailer')),
    );
  }



  void _openShowtimes(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ShowtimePage(movieId: movieId, movieTitle: title),
      ),
    );
  }

  Widget _heroImage() {
    final img = posterUrl;
    if (img.isEmpty) {
      return Container(color: Colors.black12);
    }
    if (img.startsWith('assets/')) {
      return Image.asset(img, fit: BoxFit.cover);
    }
    return Image.network(img, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(color: Colors.black12));
  }

  String get _durationText =>
      durationMin > 0 ? '${durationMin} phút' : '—';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white, // theo ảnh
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // ======= HERO / BANNER =======
              SliverAppBar(
                pinned: true,
                floating: false,
                expandedHeight: 270,
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                elevation: 0,
                iconTheme: const IconThemeData(color: Colors.black87),
                titleTextStyle:
                const TextStyle(color: Colors.black87, fontSize: 18, fontWeight: FontWeight.w600),
                title: const Text('Phim'),
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      _heroImage(),
                      // overlay gradient dưới
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: 110,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black54],
                            ),
                          ),
                        ),
                      ),
                      // nút Play ở giữa
                      Center(
                        child: InkWell(
                          onTap: () => _openTrailer(context),
                          borderRadius: BorderRadius.circular(50),
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.85),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.play_arrow_rounded,
                                size: 38, color: Colors.redAccent),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ======= NỘI DUNG =======
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tiêu đề
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Chips: ngày – thời lượng – độ tuổi
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _chip(
                            icon: Icons.event,
                            text: _formatDate(releaseDate),
                          ),
                          _chip(
                            icon: Icons.access_time,
                            text: _durationText,
                          ),
                          if (ageRating.isNotEmpty)
                            _chip(
                              icon: Icons.shield_outlined,
                              text: ageRating,
                            ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Hàng icon yêu thích/chia sẻ (giống ảnh, chỉ là placeholder)
                      Row(
                        children: [
                          _iconText(Icons.favorite_border, '833'),
                          const SizedBox(width: 16),
                          _iconText(Icons.share_outlined, ''),
                        ],
                      ),

                      const SizedBox(height: 16),
                      // Mô tả
                      const Text(
                        'NỘI DUNG',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        overview.isNotEmpty ? overview : 'Đang cập nhật…',
                        style: const TextStyle(
                          height: 1.5,
                          color: Color(0xFF444444),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Bảng thông tin
                      _infoRow('Kiểm duyệt', ageRating.isNotEmpty ? ageRating : '—'),
                      _infoRow('Thể loại', genres.isNotEmpty ? genres : '—'),
                      _infoRow('Đạo diễn', director.isNotEmpty ? director : '—'),
                      _infoRow('Diễn viên', cast.isNotEmpty ? cast : '—'),
                      _infoRow('Ngôn ngữ', languages.isNotEmpty ? languages : '—'),

                      const SizedBox(height: 100), // chừa chỗ cho nút dưới
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ======= NÚT ĐẶT VÉ CỐ ĐỊNH DƯỚI =======
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    onPressed: () => _openShowtimes(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF8A2BE2), // đỏ đậm
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      elevation: 0,
                    ),
                    child: const Text(
                      'ĐẶT VÉ',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 1,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- small UI helpers ----------
  static String _formatDate(String ymd) {
    try {
      if (ymd.isEmpty) return '—';
      final date = DateTime.parse(ymd);
      return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
    } catch (_) {
      // nếu parse lỗi (ví dụ đã là yyyy-MM-dd)
      final p = ymd.split('-');
      if (p.length >= 3) return '${p[2]}/${p[1]}/${p[0]}';
      return ymd;
    }
  }


  Widget _chip({required IconData icon, required String text}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.black54),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _iconText(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, color: Colors.black54),
        if (text.isNotEmpty) ...[
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Colors.black87)),
        ]
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.black54,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.black87, fontSize: 14, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
