import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _searchNavy = Color(0xFF0B1426);
const _searchPage = Color(0xFFF5F7FB);

class SearchBrowserPage extends StatefulWidget {
  const SearchBrowserPage({super.key, this.initialQuery = ''});
  final String initialQuery;

  @override
  State<SearchBrowserPage> createState() => _SearchBrowserPageState();
}

class _SearchBrowserPageState extends State<SearchBrowserPage> {
  late final WebViewController _web;
  late final TextEditingController _query;
  int _mode = 2;
  bool _facebookSource = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery);
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) { if (mounted) setState(() { _loading = true; _error = null; }); },
        onPageFinished: (_) {
          if (!_facebookSource) _compactGoogleHeader();
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true && mounted) {
            setState(() { _loading = false; _error = 'تعذّر تحميل الصفحة. تحقق من اتصال الإنترنت ثم أعد المحاولة.'; });
          }
        },
      ));
    if (_query.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    } else {
      _web.loadRequest(Uri.https('www.google.com', '/'));
    }
  }

  // Keep Google's logo, while hiding its duplicate search controls and top tabs.
  // The app already provides its own search field and result-type tabs.
  void _compactGoogleHeader() {
    _web.runJavaScript(r'''
      (() => {
        const styleId = 'smartmind-google-compact-header';
        if (document.getElementById(styleId)) return;
        const style = document.createElement('style');
        style.id = styleId;
        style.textContent = `
          html, body { background-color: #F5F7FB !important; }
          input[name="q"], textarea[name="q"],
          #searchform button, #tsf button,
          #top_nav, #hdtb, #hdtb-msb, #hdtb-tls {
            display: none !important;
          }
        `;
        (document.head || document.documentElement).appendChild(style);
      })();
    ''');
  }

  Uri _searchUri(String term) {
    if (_facebookSource) {
      final path = _mode == 1 ? '/search/photos/' : (_mode == 2 ? '/search/videos/' : '/search/top/');
      return Uri.https('www.facebook.com', path, {'q': term});
    }
    final params = <String, String>{'q': term, 'hl': 'ar'};
    if (_mode == 1) params['tbm'] = 'isch';
    if (_mode == 2) params['tbm'] = 'vid';
    return Uri.https('www.google.com', '/search', params);
  }

  void _search() {
    final term = _query.text.trim();
    if (term.isEmpty) return;
    FocusScope.of(context).unfocus();
    _web.loadRequest(_searchUri(term));
  }

  void _setMode(int mode) {
    setState(() => _mode = mode);
    if (_query.text.trim().isNotEmpty) _search();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: const SystemUiOverlayStyle(
      statusBarColor: _searchNavy,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: _searchPage,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarDividerColor: _searchPage,
    ),
    child: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: _searchPage,
      appBar: AppBar(
        title: const Text('بحث Google والمتصفح'),
        actions: [
          IconButton(
            tooltip: 'رجوع',
            onPressed: () async { if (await _web.canGoBack()) _web.goBack(); },
            icon: const Icon(Icons.arrow_back),
          ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: () => _web.reload(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'ابحث عن أي موضوع عام ومسموح...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(onPressed: _search, icon: const Icon(Icons.arrow_forward)),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () { setState(() => _facebookSource = false); if (_query.text.trim().isNotEmpty) _search(); },
              icon: const Icon(Icons.travel_explore, size: 18), label: const Text('Google'),
              style: OutlinedButton.styleFrom(backgroundColor: !_facebookSource ? const Color(0xFFE0F7F6) : null),
            )),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(
              onPressed: () { setState(() => _facebookSource = true); if (_query.text.trim().isNotEmpty) _search(); },
              icon: const Icon(Icons.facebook, size: 18), label: const Text('Facebook'),
              style: OutlinedButton.styleFrom(backgroundColor: _facebookSource ? const Color(0xFFE0F7F6) : null),
            )),
          ]),
        ),
        if (_facebookSource)
          const Padding(padding: EdgeInsets.symmetric(horizontal: 14, vertical: 2), child: Text('قد يتطلب عرض نتائج Facebook تسجيل الدخول، وتخضع النتائج لصلاحيات المنصة.', style: TextStyle(fontSize: 11, color: Colors.black54))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(children: [
            _modeButton('الكل', 0, Icons.public),
            const SizedBox(width: 8),
            _modeButton('صور', 1, Icons.image_outlined),
            const SizedBox(width: 8),
            _modeButton('فيديو', 2, Icons.play_circle_outline),
          ]),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(10), child: Text(_error!, textAlign: TextAlign.center)),
        Expanded(child: WebViewWidget(controller: _web)),
      ]),
    ),
  ));

  Widget _modeButton(String label, int mode, IconData icon) => Expanded(
    child: OutlinedButton.icon(
      onPressed: () => _setMode(mode),
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        backgroundColor: _mode == mode ? const Color(0xFFE0F7F6) : null,
        foregroundColor: _mode == mode ? const Color(0xFF087F80) : null,
        padding: const EdgeInsets.symmetric(vertical: 9),
      ),
    ),
  );
}
