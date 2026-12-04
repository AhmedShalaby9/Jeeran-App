import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';

import '../../../../core/widgets/jv2.dart';

/// Shows the admin's Home-popup announcement (`settings.home_popup_html`) once per app
/// session, the first time the Home tab is seen. A dumb HTML renderer with a close button
/// on top — the content and when it's on both come from the dashboard, not this widget.
class HomePopup {
  HomePopup._();
  static bool _shown = false;

  static void maybeShow(BuildContext context, String html) {
    if (_shown) return;
    _shown = true;
    showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => _HomePopupDialog(html: html),
    );
  }
}

class _HomePopupDialog extends StatelessWidget {
  final String html;
  const _HomePopupDialog({required this.html});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 40),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            height: size.height * 0.82,
            decoration: BoxDecoration(
              color: JV2.surface,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10))],
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              // no padding here: the HTML owns its own layout edge-to-edge (full-bleed
              // header bands, etc.) — content authors add their own inner padding
              child: Html(
                data: html,
                style: {
                  'body': Style(
                    fontSize: FontSize(14),
                    color: JV2.inkSub,
                    lineHeight: LineHeight(1.65),
                    margin: Margins.zero,
                    padding: HtmlPaddings.zero,
                  ),
                  'h1, h2, h3': Style(color: JV2.ink, fontWeight: FontWeight.w700),
                  'a': Style(color: JV2.goldHi),
                },
              ),
            ),
          ),
          Positioned(
            top: -14,
            right: -14,
            child: GestureDetector(
              key: const Key('home-popup-close'),
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: JV2.navy,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 10)],
                ),
                child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
