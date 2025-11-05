import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher_string.dart';

class VNPayWebViewPage extends StatefulWidget {
  final int userId;
  final String orderId;
  final String paymentUrl;

  const VNPayWebViewPage({
    super.key,
    required this.userId,
    required this.orderId,
    required this.paymentUrl,
  });

  @override
  State<VNPayWebViewPage> createState() => _VNPayWebViewPageState();
}

class _VNPayWebViewPageState extends State<VNPayWebViewPage> {
  late final WebViewController _controller;
  bool _loading = true;
  bool _completed = false;            // đã kết thúc flow trong trang này
  bool _launchedExternal = false;     // tránh mở trình duyệt nhiều lần

  static const String _returnPath = '/api/vnpay/return';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => _setLoading(true),
          onPageFinished: (url) {
            _setLoading(false);
            _maybeHandleReturn(url);
          },
          onWebResourceError: (err) async {
            // Fallback DNS/host lookup → mở trình duyệt ngoài (chỉ 1 lần)
            final msg = (err.description ?? '').toUpperCase();
            final isDns =
                err.errorType == WebResourceErrorType.hostLookup ||
                    msg.contains('ERR_NAME_NOT_RESOLVED') ||
                    msg.contains('NAME NOT RESOLVED') ||
                    msg.contains('HOST LOOKUP');

            if (isDns && !_launchedExternal) {
              _launchedExternal = true;
              await _openExternal();
              return;
            }

            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Không tải được VNPay: ${err.description}')),
            );
          },
          onNavigationRequest: (req) {
            _maybeHandleReturn(req.url);
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.paymentUrl));
  }

  void _setLoading(bool v) {
    if (!mounted) return;
    setState(() => _loading = v);
  }

  void _maybeHandleReturn(String url) {
    if (_completed) return;
    Uri? u;
    try {
      u = Uri.parse(url);
    } catch (_) {
      return;
    }
    // match path của return (có thể kèm query)
    if (u.path.contains(_returnPath)) {
      _completed = true;
      if (!mounted) return;
      Navigator.of(context).pop({'success': true});
    }
  }

  Future<void> _openExternal() async {
    if (_completed) return;
    final ok = await launchUrlString(
      widget.paymentUrl,
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được trình duyệt.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final loadingBar = Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: _loading
          ? const LinearProgressIndicator(minHeight: 3)
          : const SizedBox.shrink(),
    );

    return WillPopScope(
      onWillPop: () async {
        if (_completed) return true;
        // trả về kết quả hủy khi back
        Navigator.of(context).pop({'success': false, 'error': 'Hủy thanh toán'});
        return false;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Thanh toán VNPay'),
          backgroundColor: Colors.purple,
          actions: [
            IconButton(
              tooltip: 'Mở bằng trình duyệt',
              icon: const Icon(Icons.open_in_browser),
              onPressed: _openExternal,
            ),
            IconButton(
              tooltip: 'Tải lại',
              icon: const Icon(Icons.refresh),
              onPressed: _completed ? null : () => _controller.reload(),
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            loadingBar,
          ],
        ),
      ),
    );
  }
}
