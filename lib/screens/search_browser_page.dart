import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/content_safety.dart';

const _googleWhite = Color(0xFFFFFFFF);
const _smartMindNavy = Color(0xFF071525);
const _smartMindTurquoise = Color(0xFF00D9D0);

class SearchBrowserPage extends StatefulWidget {
  const SearchBrowserPage({super.key, this.initialQuery = ''});
  final String initialQuery;

  @override
  State<SearchBrowserPage> createState() => _SearchBrowserPageState();
}

class _SearchBrowserPageState extends State<SearchBrowserPage> {
  late final WebViewController _web;
  String? _error;
  bool _blockedSearch = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          final query = uri?.queryParameters['q'] ?? '';
          if (SmartMindContentSafety.isBlockedSearch(query)) {
            if (mounted) setState(() => _error = SmartMindContentSafety.warning);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onPageFinished: (_) => _cleanGoogleResults(),
        onWebResourceError: (error) {
          if (error.isForMainFrame == true && mounted) {
            setState(() => _error =
                'تعذّر تحميل النتائج. تحقق من اتصال الإنترنت ثم أعد المحاولة.');
          }
        },
      ));

    final term = widget.initialQuery.trim();
    if (SmartMindContentSafety.isBlockedSearch(term)) {
      _blockedSearch = true;
      _error = SmartMindContentSafety.warning;
      return; // Do not issue a Google request for a prohibited phrase.
    }
    final uri = Uri.https(
      'www.google.com',
      '/search',
      {'q': term, 'hl': 'ar', 'tbm': 'vid', 'safe': 'active'},
    );
    _web.loadRequest(uri);
  }

  // Keep Google's brand mark and media previews; remove the surrounding
  // browser/search chrome, result descriptions, source details and actions.
  void _cleanGoogleResults() {
    _web.runJavaScript(r'''
      (() => {
        const styleId = 'smartmind-google-clean-media-view';
        if (document.getElementById(styleId)) return;

        const style = document.createElement('style');
        style.id = styleId;
        style.textContent = `
          html, body {
            margin: 0 !important;
            padding: 0 !important;
            background: #fff !important;
            color-scheme: light !important;
          }

          /* Keep the Google logo, remove its search/navigation chrome. */
          #searchform input[name="q"], #tsf input[name="q"],
          #searchform textarea[name="q"], #tsf textarea[name="q"],
          #searchform button, #tsf button,
          #top_nav, #hdtb, #hdtb-msb, #hdtb-tls,
          #appbar, #botstuff, footer, #foot,
          [role="toolbar"] {
            display: none !important;
          }

          /* Remove text and metadata around video/image previews. */
          #search h3,
          #search .VwiC3b, #search .TbwUpd,
          #search .dURPMd, #search .uo4vr,
          #search .s3v9rd, #search .YrbPuc,
          #search .dFd2Tb, #search .bRMDJf,
          #search .GZq3Ke, #search .eFM0qc,
          #search .P7xzyf, #search .qLRx3b,
          #search .B6fmyf, #search .Hdw6tb,
          #search .fG8Fp, #search .YyVfkd,
          #search .zReHs, #search .mR2gOd,
          #search [aria-label*="Visit"],
          #search [aria-label*="Save"],
          #search [aria-label*="Share"],
          #search [aria-label*="زيارة"],
          #search [aria-label*="حفظ"],
          #search [aria-label*="مشاركة"] {
            display: none !important;
          }

          /* Give media previews a clean, bright presentation. */
          #search img, #search video,
          #search [role="img"] {
            filter: brightness(1.08) saturate(1.04) contrast(1.02) !important;
            opacity: 1 !important;
            box-shadow: none !important;
          }
          #search a, #search [data-ved] {
            box-shadow: none !important;
            text-shadow: none !important;
          }
          #search [style*="gradient"],
          #search [class*="overlay"],
          #search [class*="Overlay"] {
            background-image: none !important;
            box-shadow: none !important;
          }

          /* Remove decorative card shading without hiding the thumbnails. */
          #search .MjjYud, #search .g,
          #search .d8lRkd, #search .SoaBEf {
            background: transparent !important;
            box-shadow: none !important;
            border-color: transparent !important;
          }
        `;
        (document.head || document.documentElement).appendChild(style);
      })();
    ''');
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: _googleWhite,
          statusBarIconBrightness: Brightness.dark,
          systemNavigationBarColor: _smartMindNavy,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarDividerColor: _smartMindNavy,
        ),
        child: Scaffold(
          backgroundColor: _googleWhite,
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!_blockedSearch) WebViewWidget(controller: _web),
                if (_error != null)
                  Center(
                    child: Container(
                      margin: const EdgeInsets.all(24),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: _googleWhite,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _smartMindTurquoise),
                      ),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _smartMindNavy),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}
