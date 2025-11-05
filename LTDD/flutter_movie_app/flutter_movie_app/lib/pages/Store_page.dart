import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'product_detail_page.dart';
import 'cart_page.dart';

// ⚙️ URL API (chỉ dùng để lấy danh sách sản phẩm, không lấy ảnh từ mạng)
const String baseUrl = "http://10.0.2.2:3000/api";

class StorePage extends StatefulWidget {
  const StorePage({super.key});

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  List snacks = [];
  bool isLoading = true;
  String selectedCategory = "Tất cả";

  @override
  void initState() {
    super.initState();
    fetchSnacks();
  }

  Future<void> fetchSnacks() async {
    try {
      final response = await http.get(Uri.parse("$baseUrl/snacks"));
      if (response.statusCode == 200) {
        setState(() {
          snacks = json.decode(response.body);
          isLoading = false;
        });
      } else {
        throw Exception("Không tải được dữ liệu snack");
      }
    } catch (e) {
      debugPrint("❌ Lỗi tải snack: $e");
      setState(() => isLoading = false);
    }
  }

  List get filteredSnacks {
    if (selectedCategory == "Tất cả") return snacks;
    if (selectedCategory == "Bắp") {
      return snacks
          .where((s) =>
      (s["Name"]?.toString().toLowerCase().contains("bắp") ?? false))
          .toList();
    }
    if (selectedCategory == "Nước") {
      return snacks
          .where((s) =>
      (s["Name"]?.toString().toLowerCase().contains("fanta") ?? false) ||
          (s["Name"]?.toString().toLowerCase().contains("pepsi") ?? false) ||
          (s["Name"]?.toString().toLowerCase().contains("7up") ?? false) ||
          (s["Name"]?.toString().toLowerCase().contains("nước") ?? false))
          .toList();
    }
    return snacks;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Cửa hàng"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.shopping_cart_outlined, color: Colors.white),
            tooltip: "Giỏ hàng",
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CartPage(userId: 1)),
              );
            },
          ),
        ],
      ),
      backgroundColor: Colors.white,
      body: isLoading
          ? const Center(
        child: CircularProgressIndicator(color: Colors.redAccent),
      )
          : Column(
        children: [
          // 🟢 Thanh chọn danh mục
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildCategoryButton("Tất cả"),
                _buildCategoryButton("Bắp"),
                _buildCategoryButton("Nước"),
              ],
            ),
          ),
          const Divider(height: 1),
          // 🟢 Lưới sản phẩm
          Expanded(
            child: filteredSnacks.isEmpty
                ? const Center(child: Text("Không có sản phẩm nào."))
                : Padding(
              padding: const EdgeInsets.all(12.0),
              child: GridView.builder(
                itemCount: filteredSnacks.length,
                gridDelegate:
                const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.75,
                ),
                itemBuilder: (context, index) {
                  final snack = filteredSnacks[index];
                  final price = snack["Price"] ?? 0;
                  final formattedPrice = price
                      .toString()
                      .replaceAllMapped(
                      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                          (m) => "${m[1]}.");

                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProductDetailPage(
                              snackId: snack["Snack_ID"]),
                        ),
                      );
                    },
                    child: Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 4,
                      child: Column(
                        crossAxisAlignment:
                        CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius:
                              const BorderRadius.vertical(
                                  top: Radius.circular(12)),
                              child: _buildSnackImage(
                                  snack["Image_URL"]),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Column(
                              children: [
                                Text(
                                  snack["Name"] ?? "",
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "$formattedPrice ₫",
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 🟢 Hàm tạo nút danh mục
  Widget _buildCategoryButton(String label) {
    final bool isActive = selectedCategory == label;
    return GestureDetector(
      onTap: () => setState(() => selectedCategory = label),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        decoration: BoxDecoration(
          color: isActive ? Colors.redAccent : Colors.grey[200],
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // 🧩 Chỉ nhận ảnh từ assets
  Widget _buildSnackImage(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return const Icon(Icons.image_not_supported,
          size: 80, color: Colors.grey);
    }

    // ✅ Chỉ hiển thị ảnh trong thư mục assets
    return Image.asset(
      imageUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (context, error, stackTrace) => const Icon(
        Icons.broken_image,
        size: 80,
        color: Colors.grey,
      ),
    );
  }
}
