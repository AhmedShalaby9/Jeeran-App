import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/services/ad_consent.dart';
import '../../core/services/jeeran_meta.dart';
import '../../core/widgets/jv2.dart';

/// Asks once, before anything else, whether Jeeran may measure its ads with Meta.
class AdConsentPage extends StatefulWidget {
  /// Where the person was heading.
  final WidgetBuilder next;
  const AdConsentPage({super.key, required this.next});

  @override
  State<AdConsentPage> createState() => _AdConsentPageState();
}

class _AdConsentPageState extends State<AdConsentPage> {
  bool _busy = false;

  Future<void> _answer(bool yes) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (yes) {
        final allowed = await AdConsent.accept();
        unawaited(JeeranMeta.instance.setAllowed(allowed));
      } else {
        await AdConsent.decline();
        unawaited(JeeranMeta.instance.setAllowed(false));
      }
    } catch (_) {
      // Never keep someone out of the app over this.
    }
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: widget.next));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Apple rejects a "no" button, or one worded like its own, on a screen shown before its prompt.
    final apple = AdConsent.usesApplePrompt;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: JV2.bgDeep,
        body: JV2Ambient(
          intensity: 0.7,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              media.padding.top + 12,
              24,
              media.padding.bottom + 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: JV2Mark(size: 30, opacity: 0.9),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'ad_consent.eyebrow'.tr().toUpperCase(),
                            style: JV2.eyebrow,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'ad_consent.title'.tr(),
                            style: JV2.display(context, 36),
                          ),
                          const SizedBox(height: 12),
                          Text('ad_consent.body'.tr(), style: JV2.sub),
                          const SizedBox(height: 12),
                          Text('ad_consent.change'.tr(), style: JV2.sub),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                JV2PrimaryButton(
                  onPressed: _busy ? null : () => _answer(true),
                  child: Text(
                    (apple ? 'ad_consent.continue' : 'ad_consent.allow').tr(),
                  ),
                ),
                if (!apple) ...[
                  const SizedBox(height: 10),
                  JV2GhostButton(
                    onPressed: _busy ? null : () => _answer(false),
                    child: Text('ad_consent.not_now'.tr()),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
