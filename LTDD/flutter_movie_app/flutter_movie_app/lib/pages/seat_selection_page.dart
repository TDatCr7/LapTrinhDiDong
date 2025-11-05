// lib/pages/seat_selection_page.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// API gốc (khớp server.js)
const String baseApi = "http://10.0.2.2:3000/api";

class SeatSelectionPage extends StatefulWidget {
  final String movieTitle;
  final String showtimeId;

  const SeatSelectionPage({
    Key? key,
    required this.movieTitle,
    required this.showtimeId,
  }) : super(key: key);

  @override
  State<SeatSelectionPage> createState() => _SeatSelectionPageState();
}

class _SeatSelectionPageState extends State<SeatSelectionPage> {
  bool isLoading = true;

  /// Danh sách ghế như server trả (đã ép về Map<String,dynamic>)
  List<Map<String, dynamic>> seats = [];

  /// id những ghế đã chọn
  final List<String> selectedSeatIds = [];

  /// group theo hàng để vẽ
  final Map<String, List<Map<String, dynamic>>> seatsByRow = {};

  /// map nhanh id -> seat
  final Map<String, Map<String, dynamic>> seatById = {};

  /// hàng cuối cùng (để xác định “ghế đôi”)
  String? lastRowLabel;

  @override
  void initState() {
    super.initState();
    _fetchSeats();
  }

  Future<void> _fetchSeats() async {
    final url = Uri.parse('$baseApi/showtimes/${widget.showtimeId}/seats');
    try {
      setState(() => isLoading = true);
      final res = await http.get(url);
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');

      final data = jsonDecode(res.body);
      final list = (data is Map && data['seats'] is List)
          ? (data['seats'] as List)
          : (data as List);

      final parsed = list
          .map<Map<String, dynamic>>(
              (e) => Map<String, dynamic>.from(e as Map))
          .toList();

      // sort theo hàng + cột
      parsed.sort((a, b) {
        final ra = (a['rowLabel'] ?? a['Row_Label'] ?? '').toString();
        final rb = (b['rowLabel'] ?? b['Row_Label'] ?? '').toString();
        final ca =
            int.tryParse('${a['colIndex'] ?? a['Col_Index'] ?? 0}') ?? 0;
        final cb =
            int.tryParse('${b['colIndex'] ?? b['Col_Index'] ?? 0}') ?? 0;
        final r = ra.compareTo(rb);
        return (r != 0) ? r : ca.compareTo(cb);
      });

      // group theo hàng + build map id -> seat
      seatsByRow.clear();
      seatById.clear();
      for (final s in parsed) {
        final row = (s['rowLabel'] ?? s['Row_Label'] ?? '').toString();
        final id = (s['seatId'] ?? s['Seat_ID']).toString();
        if (row.isEmpty || id.isEmpty) continue;
        seatsByRow.putIfAbsent(row, () => []).add(s);
        seatById[id] = s;
      }

      // xác định hàng cuối cùng (theo thứ tự chữ cái)
      if (seatsByRow.isNotEmpty) {
        final rows = seatsByRow.keys.toList()..sort();
        lastRowLabel = rows.last;
      } else {
        lastRowLabel = null;
      }

      setState(() {
        seats = parsed;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tải ghế: $e')),
      );
    }
  }

  // ---------- PHÂN HÀNG ----------
  bool _isCoupleRow(String row) => lastRowLabel != null && row == lastRowLabel;

  bool _isVipRow(String row) {
    // VIP từ hàng D trở lên (D, E, F, ...)
    final r = row.toUpperCase();
    if (_isCoupleRow(row)) return false; // hàng cuối là ghế đôi riêng
    if (r.isEmpty) return false;
    return r.codeUnitAt(0) >= 'D'.codeUnitAt(0);
  }

  // ---------- GIÁ từ DATABASE ----------
  int _seatDbPrice(Map<String, dynamic> s) {
    final num? p = (s['basePrice'] ?? s['Base_Price']) as num?;
    return p?.toInt() ??
        int.tryParse('${s['basePrice'] ?? s['Base_Price'] ?? 0}') ??
        0;
  }

  // ---------- TÍNH TỔNG theo DB ----------
  String _formatTotal() {
    int total = 0;
    for (final id in selectedSeatIds) {
      final s = seatById[id];
      if (s == null) continue;
      total += _seatDbPrice(s);
    }
    final f = NumberFormat('#,##0', 'vi_VN');
    return f.format(total);
  }

  void _goToSnacks() {
    if (selectedSeatIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn ít nhất một ghế')),
      );
      return;
    }

    // tổng ghế = SUM Base_Price từ DB
    int seatTotal = 0;
    for (final id in selectedSeatIds) {
      final s = seatById[id];
      if (s == null) continue;
      seatTotal += _seatDbPrice(s);
    }

    Navigator.pushNamed(
      context,
      '/snacks',
      arguments: {
        'movieTitle': widget.movieTitle,
        'showtimeId': widget.showtimeId,
        'selectedSeatIds': selectedSeatIds,
        'seatTotal': seatTotal,
      },
    );
  }

  // ---------- UI MÀU GHẾ ----------
  Color _seatColor(Map<String, dynamic> seat, bool selected) {
    final row = (seat['rowLabel'] ?? seat['Row_Label'] ?? '').toString();
    final booked = (seat['isBooked'] ?? seat['Is_Booked'] ?? 0);
    final bool isBooked = booked == 1 || booked == true;

    if (isBooked) return Colors.grey[800]!;
    if (selected) return const Color(0xFFE41E26);

    if (_isCoupleRow(row)) return Colors.purple[300]!;
    if (_isVipRow(row)) return Colors.amber[600]!;
    return Colors.grey[700]!; // thường
  }

  // ---------- CHỌN GHẾ / GHẾ ĐÔI ----------
  void _toggleSeat(Map<String, dynamic> seat, List<Map<String, dynamic>> rowSeats) {
    final row = (seat['rowLabel'] ?? seat['Row_Label'] ?? '').toString();
    final col = int.tryParse('${seat['colIndex'] ?? seat['Col_Index'] ?? 0}') ?? 0;

    // GHẾ ĐÔI (chọn theo cặp 1-2, 3-4, ...)
    if (_isCoupleRow(row)) {
      final pairStart = (col % 2 == 0) ? col - 1 : col; // 1-2, 3-4, ...
      final pairCols = [pairStart, pairStart + 1];

      // tìm 2 ghế trong cặp
      Map<String, dynamic>? a;
      Map<String, dynamic>? b;
      for (final s in rowSeats) {
        final c = int.tryParse('${s['colIndex'] ?? s['Col_Index'] ?? 0}') ?? 0;
        if (c == pairCols[0]) a = s;
        if (c == pairCols[1]) b = s;
      }
      if (a == null || b == null) return;

      final aId = (a['seatId'] ?? a['Seat_ID']).toString();
      final bId = (b['seatId'] ?? b['Seat_ID']).toString();
      final aBooked = (a['isBooked'] ?? a['Is_Booked'] ?? 0);
      final bBooked = (b['isBooked'] ?? b['Is_Booked'] ?? 0);
      final isABooked = aBooked == 1 || aBooked == true;
      final isBBooked = bBooked == 1 || bBooked == true;

      if (isABooked || isBBooked) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cặp ghế đôi này đã có người chọn.')),
        );
        return;
      }

      final bothSelected =
          selectedSeatIds.contains(aId) && selectedSeatIds.contains(bId);

      setState(() {
        if (bothSelected) {
          selectedSeatIds.remove(aId);
          selectedSeatIds.remove(bId);
        } else {
          if (!selectedSeatIds.contains(aId)) selectedSeatIds.add(aId);
          if (!selectedSeatIds.contains(bId)) selectedSeatIds.add(bId);
        }
      });
      return;
    }

    // GHẾ THƯỜNG / VIP: chọn đơn
    final id = (seat['seatId'] ?? seat['Seat_ID']).toString();
    final booked = (seat['isBooked'] ?? seat['Is_Booked'] ?? 0);
    final isBooked = booked == 1 || booked == true;
    if (isBooked) return;

    setState(() {
      if (selectedSeatIds.contains(id)) {
        selectedSeatIds.remove(id);
      } else {
        selectedSeatIds.add(id);
      }
    });
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    // đảm bảo hàng ghế đôi (lastRowLabel) luôn nằm cuối UI
    final rows = seatsByRow.keys.toList()..sort();
    if (rows.isNotEmpty && lastRowLabel != null) {
      rows.remove(lastRowLabel);
      rows.add(lastRowLabel!);
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF8A2BE2),
        title: Text('Chọn ghế - ${widget.movieTitle}'),
        centerTitle: true,
      ),
      body: isLoading
          ? const Center(
          child: CircularProgressIndicator(color: Color(0xFFE41E26)))
          : Column(
        children: [
          _screenIndicator(),
          Expanded(child: _seatLayout(rows)),
          _legend(),
          _bottomBar(),
        ],
      ),
    );
  }

  Widget _screenIndicator() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 20),
          child: Container(
            height: 20,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.grey.withOpacity(0.2),
                  Colors.grey.withOpacity(0.05)
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(50), bottom: Radius.circular(50)),
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(height: 10, color: Colors.white),
            ),
          ),
        ),
        const Text('MÀN HÌNH',
            style: TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 30),
      ],
    );
  }

  Widget _seatLayout(List<String> rows) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: rows.map((row) {
            final rowSeats = seatsByRow[row]!;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: _rowWidgets(row, rowSeats)),
            );
          }).toList(),
        ),
      ),
    );
  }

  List<Widget> _rowWidgets(String row, List<Map<String, dynamic>> rowSeats) {
    final List<Widget> ws = [];
    int curCol = 0;
    const gapWidthPerCol = 44.0;

    ws.add(SizedBox(
      width: 30,
      child: Text(row,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
          textAlign: TextAlign.center),
    ));
    ws.add(const SizedBox(width: 10));

    for (final s in rowSeats) {
      final col = int.tryParse('${s['colIndex'] ?? s['Col_Index'] ?? 0}') ?? 0;
      if (col <= 0) continue;

      if (col > curCol + 1) {
        final miss = col - curCol - 1;
        ws.add(SizedBox(width: miss * gapWidthPerCol));
      }
      curCol = col;

      final id = (s['seatId'] ?? s['Seat_ID']).toString();
      final selected = selectedSeatIds.contains(id);
      final booked = (s['isBooked'] ?? s['Is_Booked'] ?? 0);
      final isBooked = booked == 1 || booked == true;

      // label chỉ hiện số cột
      final label = col.toString();

      ws.add(GestureDetector(
        onTap: () => _toggleSeat(s, rowSeats),
        child: Container(
          width: 40,
          height: 40,
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(
            color: _seatColor(s, selected),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isBooked ? Colors.transparent : Colors.white12,
              width: 0.5,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ));
    }

    return ws;
  }

  Widget _legend() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          _legendItem(Colors.grey[800]!, 'Đã đặt'),
          _legendItem(const Color(0xFFE41E26), 'Đang chọn'),
          _legendItem(Colors.grey[700]!, 'Thường'),
          _legendItem(Colors.amber[600]!, 'VIP'),
          _legendItem(Colors.purple[300]!, 'Ghế đôi'),
        ],
      ),
    );
  }

  Widget _legendItem(Color c, String t) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
          width: 16,
          height: 16,
          decoration:
          BoxDecoration(color: c, borderRadius: BorderRadius.circular(4))),
      const SizedBox(width: 6),
      Text(t, style: const TextStyle(color: Colors.white, fontSize: 12)),
    ],
  );

  Widget _bottomBar() {
    final totalText = _formatTotal();
    final count = selectedSeatIds.length;
    final enabled = count > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Color(0xFF1C1C1C),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.movieTitle,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('$count ghế | Tổng tiền: $totalText đ',
                    style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 150,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                enabled ? const Color(0xFF8A2BE2) : const Color(0xFF8B2B33),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              onPressed: enabled ? _goToSnacks : null,
              child: Text('Chọn snack',
                  style: TextStyle(
                      color: enabled ? Colors.white : Colors.white70,
                      fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }
}
