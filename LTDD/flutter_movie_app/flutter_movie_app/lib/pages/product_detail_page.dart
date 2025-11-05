import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

// ⚙️ URL API
const String baseUrl = "http://10.0.2.2:3000/api";

class ProductDetailPage extends StatefulWidget {
  final dynamic snackId;

  const ProductDetailPage({super.key, required this.snackId});

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  Map<String, dynamic>? snack;
  String selectedSize = "S";
  bool isLoading = true;
  int quantity = 1;

  @override
  void initState() {
    super.initState();
    fetchSnackDetail();
  }

  /// 🧩 Lấy chi tiết sản phẩm
  Future<void> fetchSnackDetail() async {
    try {
      final response = await http.get(Uri.parse("$baseUrl/snacks/${widget.snackId}"));
      if (response.statusCode == 200) {
        setState(() {
          snack = json.decode(response.body);
          isLoading = false;
        });
      } else {
        throw Exception("Không tìm thấy sản phẩm (status ${response.statusCode})");
      }
    } catch (e) {
      debugPrint("❌ Lỗi tải chi tiết snack: $e");
      setState(() => isLoading = false);
    }
  }

  /// 🧮 Tính tổng tiền
  int get totalPrice {
    if (snack == null) return 0;
    int basePrice = snack!["Price"] ?? 0;
    if (selectedSize == "M") basePrice += 10000;
    if (selectedSize == "L") basePrice += 20000;
    return basePrice * quantity;
  }

  /// 💰 Format tiền
  String get formattedTotalPrice {
    return totalPrice
        .toString()
        .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => "${m[1]}.");
  }

  /// 🛒 Gọi API thêm vào giỏ hàng
  Future<void> addToCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // ✅ Đọc userId an toàn
      final dynamic rawUserId = prefs.get('userId');
      final int? userId = rawUserId is int
          ? rawUserId
          : int.tryParse(rawUserId?.toString() ?? '');

      final token = prefs.getString('token');

      if (userId == null || token == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("❌ Bạn cần đăng nhập để thêm vào giỏ hàng."),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      final response = await http.post(
        Uri.parse("$baseUrl/cart/add"),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: json.encode({
          'userId': userId, // ✅ giờ chắc chắn là int
          'snackId': widget.snackId,
          'quantity': quantity,
          'size': selectedSize,
        }),
      );

      final data = json.decode(response.body);
      debugPrint("🛒 [addToCart] status ${response.statusCode} body: $data");

      if (response.statusCode == 200 && data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "✅ ${snack!["Name"]} (${selectedSize}) x$quantity đã thêm vào giỏ hàng!",
            ),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("❌ Lỗi thêm giỏ hàng: ${data['message'] ?? 'Không rõ nguyên nhân'}"),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      debugPrint("❌ Lỗi thêm giỏ hàng: $e");
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("❌ Không thể thêm giỏ hàng: $e"),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }


  /// 🖼 Ảnh sản phẩm
  Widget _buildSnackImage(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return const Icon(Icons.image_not_supported, size: 120, color: Colors.grey);
    }

    if (imageUrl.startsWith('assets/')) {
      return Image.asset(imageUrl, height: 250, fit: BoxFit.contain);
    }

    return Image.network(
      imageUrl.startsWith("http") ? imageUrl : "$baseUrl/$imageUrl",
      height: 250,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, size: 120, color: Colors.grey),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.redAccent),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          snack?["Name"] ?? "Chi tiết sản phẩm",
          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.redAccent))
          : snack == null
          ? const Center(child: Text("Không tìm thấy sản phẩm"))
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _buildSnackImage(snack!["Image_URL"]),
            ),
            const SizedBox(height: 20),
            Text(
              snack!["Name"] ?? "",
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            if (snack!["Description"] != null &&
                snack!["Description"].toString().isNotEmpty)
              Text(
                snack!["Description"],
                style: const TextStyle(fontSize: 15, color: Colors.black54),
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 20),

            // 🧃 Size
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: ["S", "M", "L"].map((size) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: ChoiceChip(
                    label: Text(size),
                    selected: selectedSize == size,
                    selectedColor: Colors.redAccent,
                    labelStyle: TextStyle(
                      color: selectedSize == size ? Colors.white : Colors.black,
                    ),
                    onSelected: (_) => setState(() => selectedSize = size),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // 🔢 Số lượng
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  color: Colors.redAccent,
                  onPressed: () {
                    if (quantity > 1) setState(() => quantity--);
                  },
                ),
                Text(
                  "$quantity",
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  color: Colors.redAccent,
                  onPressed: () => setState(() => quantity++),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 💰 Tổng giá
            Text(
              "Tổng: $formattedTotalPrice ₫",
              style: const TextStyle(
                fontSize: 18,
                color: Colors.redAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),

            // 🛒 Nút thêm vào giỏ
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.shopping_cart_outlined, color: Colors.white),
                label: const Text(
                  "Thêm vào giỏ hàng",
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                onPressed: addToCart,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
