import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'payment_page.dart';

const String baseUrl = "http://10.0.2.2:3000/api";

class SnackPage extends StatefulWidget {
  static const routeName = '/snacks-select';

  final String movieTitle;
  final String showtimeId;
  final List<String> selectedSeatIds;
  final int seatTotal;

  const SnackPage({
    super.key,
    required this.movieTitle,
    required this.showtimeId,
    required this.selectedSeatIds,
    required this.seatTotal,
  });

  @override
  State<SnackPage> createState() => _SnackPageState();
}

class _SnackPageState extends State<SnackPage> {
  List<Map<String, dynamic>> snacks = [];
  final Map<String, int> quantities = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final res = await http.get(Uri.parse('$baseUrl/snacks'));
      if (res.statusCode == 200) {
        final data = (jsonDecode(res.body) as List).map((e)=>Map<String,dynamic>.from(e)).toList();
        setState(() { snacks = data; loading = false; });
      } else {
        setState(()=>loading=false);
      }
    } catch (_) {
      setState(()=>loading=false);
    }
  }

  int _snackTotal() {
    int sum = 0;
    for (final s in snacks) {
      final id = s['Snack_ID'].toString();
      final qty = quantities[id] ?? 0;
      final price = (s['Price'] ?? 0) as num;
      sum += price.toInt() * qty;
    }
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    final seatTotal = widget.seatTotal;
    final snackTotal = _snackTotal();
    final grandTotal = seatTotal + snackTotal;

    return Scaffold(
      appBar: AppBar(title: const Text('Chọn snack'), backgroundColor: Colors.purple),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: Colors.redAccent))
          : Column(
        children: [
          Expanded(
            child: ListView.builder(
              itemCount: snacks.length,
              itemBuilder: (_, i) {
                final s = snacks[i];
                final id = s['Snack_ID'].toString();
                final q = quantities[id] ?? 0;
                final img = (s['Image_URL'] ?? '').toString();
                return ListTile(
                  leading: img.isNotEmpty
                      ? Image.asset(img, width: 56, height: 56, fit: BoxFit.cover)
                      : const Icon(Icons.fastfood),
                  title: Text(s['Name'] ?? ''),
                  subtitle: Text('${s['Price']} ₫'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () { if (q > 0) setState(()=>quantities[id] = q-1); }),
                      Text('$q'),
                      IconButton(icon: const Icon(Icons.add_circle_outline),
                          onPressed: () { setState(()=>quantities[id] = q+1); }),
                    ],
                  ),
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12), color: Colors.white,
            child: Column(
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Tiền ghế:'), Text('$seatTotal ₫')
                ]),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Tiền snack:'), Text('$snackTotal ₫')
                ]),
                const Divider(),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Tổng thanh toán', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('$grandTotal ₫', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.purple),
                    onPressed: () {
                      final chosen = <Map<String,dynamic>>[];
                      quantities.forEach((id, q) {
                        if (q > 0) {
                          final sn = snacks.firstWhere((e)=>e['Snack_ID'].toString()==id);
                          chosen.add({'snackId': id, 'name': sn['Name'], 'qty': q, 'price': sn['Price']});
                        }
                      });

                      Navigator.pushNamed(
                        context,
                        PaymentPage.routeName,
                        arguments: {
                          'movieTitle'     : widget.movieTitle,
                          'showtimeId'     : widget.showtimeId,
                          'selectedSeatIds': widget.selectedSeatIds,
                          'snacks'         : chosen,
                          'grandTotal'     : grandTotal,
                        },
                      );
                    },
                    child: const Text(
                      'Thanh toán',
                      style: TextStyle(color: Colors.black), // Chỉnh màu chữ thành đen
                    ),
                  ),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}
