import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(const MRShopWorldApp());
}

class MRShopWorldApp extends StatelessWidget {
  const MRShopWorldApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MR Shop World',
      restorationScopeId: 'mr-shop-world',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D47A1)),
        useMaterial3: true,
      ),
      home: const WebViewScreen(),
    );
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen>
    with RestorationMixin, WidgetsBindingObserver {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _isOffline = false;
  double _loadingProgress = 0.0;

  final String _initialUrl = 'https://mrshopworld.com';

  // Last visited page and scroll position, restored after the process is
  // killed in the background so returning does not restart from the top.
  final RestorableString _lastUrl = RestorableString('');
  final RestorableDouble _scrollY = RestorableDouble(0.0);
  bool _scrollRestorePending = false;

  @override
  String? get restorationId => 'webview-screen';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_lastUrl, 'last-url');
    registerForRestoration(_scrollY, 'scroll-y');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (int progress) {
            setState(() {
              _loadingProgress = progress / 100.0;
            });
          },
          onPageStarted: (String url) {
            setState(() {
              _isLoading = true;
              _isOffline = false;
            });
          },
          onPageFinished: (String url) {
            if (url.contains('mrshopworld.com')) {
              _lastUrl.value = url;
            }
            if (mounted) {
              setState(() {
                _isLoading = false;
              });
            }
            if (_scrollRestorePending) {
              _scrollRestorePending = false;
              final y = _scrollY.value;
              if (y > 0) {
                _controller
                    .runJavaScript('window.scrollTo(0, ${y.toInt()});')
                    .catchError((_) {});
              }
            }
          },
          onUrlChange: (UrlChange change) {
            final url = change.url;
            if (url != null && url.contains('mrshopworld.com')) {
              _lastUrl.value = url;
            }
          },
          onWebResourceError: (WebResourceError error) {
            if (error.isForMainFrame == true) {
              setState(() {
                _isOffline = true;
                _isLoading = false;
              });
            }
          },
          onNavigationRequest: (NavigationRequest request) async {
            final uri = Uri.parse(request.url);
            if (!request.url.contains('mrshopworld.com')) {
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
                return NavigationDecision.prevent;
              }
            }
            return NavigationDecision.navigate;
          },
        ),
      );
    // Load after the first frame so restored values are available.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final restored = _lastUrl.value;
      final startUrl = restored.contains('mrshopworld.com')
          ? restored
          : _initialUrl;
      _scrollRestorePending = startUrl == restored && _scrollY.value > 0;
      _controller.loadRequest(Uri.parse(startUrl));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _saveScrollPosition();
    }
  }

  Future<void> _saveScrollPosition() async {
    try {
      final result = await _controller.runJavaScriptReturningResult(
        'window.scrollY',
      );
      final y = result is num
          ? result.toDouble()
          : double.tryParse(result.toString());
      if (y != null && y >= 0) {
        _scrollY.value = y;
      }
      final url = await _controller.currentUrl();
      if (url != null && url.contains('mrshopworld.com')) {
        _lastUrl.value = url;
      }
    } catch (_) {
      // Page may not be ready; keep the previously saved values.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lastUrl.dispose();
    _scrollY.dispose();
    super.dispose();
  }

  Future<bool> _handleBackButton() async {
    if (await _controller.canGoBack()) {
      _controller.goBack();
      return false;
    }
    return true;
  }

  void _reloadPage() {
    setState(() {
      _isOffline = false;
      _isLoading = true;
    });
    _controller.reload();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _handleBackButton();
        if (shouldPop) {
          // Root route: exit the app cleanly instead of popping to a
          // blank/black screen.
          await SystemNavigator.pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              if (!_isOffline) WebViewWidget(controller: _controller),
              if (_isOffline) _buildOfflineScreen(),
              if (_isLoading && !_isOffline)
                LinearProgressIndicator(
                  value: _loadingProgress,
                  minHeight: 3,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.blue),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOfflineScreen() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24.0),
      color: Colors.white,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.asset(
              'logo.jpg',
              width: 110,
              height: 110,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.wifi_off_rounded,
                size: 80,
                color: Colors.grey,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'ইন্টারনেট সংযোগ নেই!',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'MR Shop World ব্রাউজ করতে আপনার মোবাইলের ডাটা বা ওয়াই-ফাই সংযোগ চালু করুন।',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Colors.black54, height: 1.5),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: _reloadPage,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text(
              'পুনরায় চেষ্টা করুন',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
