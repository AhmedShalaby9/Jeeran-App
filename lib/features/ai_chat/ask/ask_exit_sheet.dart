import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../../core/di/injection_container.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/services/contact_call.dart';
import '../../../core/storage/app_storage.dart';
import '../../../core/utils/app_colors.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/jv2.dart';
import '../../units/presentation/phone_confirm_sheet.dart';

/// Offered when a signed-in person leaves the Ask tab after actually asking Jeeran AI
/// something — a human to talk to instead, in case the AI didn't find what they wanted.
/// A new kind of call request (source: "chat", no property/compound/developer) — it lands
/// in the Dashboard's Call Requests like any other, with what they asked as context.
Future<void> showAskExitSheet(BuildContext context, {String? lastQuestion}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: JV2.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _AskExitSheet(lastQuestion: lastQuestion),
  );
}

class _AskExitSheet extends StatefulWidget {
  final String? lastQuestion;
  const _AskExitSheet({this.lastQuestion});

  @override
  State<_AskExitSheet> createState() => _AskExitSheetState();
}

class _AskExitSheetState extends State<_AskExitSheet> {
  bool _busy = false;
  bool _sent = false;

  Future<CallerPhone> _loadPhone() async {
    final res = await sl<ApiClient>().get(ApiEndpoints.meProfile);
    final d = (res.data['data'] ?? const {}) as Map<String, dynamic>;
    final number = d['contact_phone'];
    return CallerPhone(
      number is String && number.trim().isNotEmpty ? number.trim() : null,
      d['phone_verified'] == true,
    );
  }

  Future<void> _savePhone(String number) async {
    await sl<ApiClient>().put(ApiEndpoints.meContactPhone, data: {'phone': number});
  }

  Future<void> _requestCall() async {
    if (_busy || _sent) return;
    if (!AppStorage.isLoggedIn) {
      AppSnackbar.show(
        context,
        message: 'unit.call_sign_in'.tr(),
        icon: Icons.info_outline_rounded,
        iconColor: JV2.gold,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      // the team calls this number: if it was never verified, the person confirms or changes it first
      final phone = await _loadPhone();
      if (!mounted) return;
      if (phone.needsConfirming) {
        final choice = await showPhoneConfirmSheet(context, phone: phone, onSave: _savePhone);
        if (!mounted) return;
        if (choice == null) {
          setState(() => _busy = false); // closed the sheet: nothing is sent
          return;
        }
      }
      await sl<ApiClient>().post(
        ApiEndpoints.callRequests,
        data: {
          'source': 'chat',
          if ((widget.lastQuestion ?? '').isNotEmpty) 'chat_context': widget.lastQuestion,
        },
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _sent = true;
      });
      AppSnackbar.show(
        context,
        message: 'unit.call_sent'.tr(),
        icon: Icons.check_circle_rounded,
        iconColor: JV2.success,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      AppSnackbar.show(
        context,
        message: 'unit.call_failed'.tr(),
        icon: Icons.error_outline_rounded,
        iconColor: JV2.danger,
      );
    }
  }

  Future<void> _whatsapp() async {
    final text = (widget.lastQuestion ?? '').isNotEmpty
        ? 'concierge.exit_wa_text'.tr(args: [widget.lastQuestion!])
        : 'concierge.exit_wa_text_generic'.tr();
    await ContactCall.whatsapp(text: text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: JV2.line, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: JV2.navy, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.support_agent_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text('concierge.exit_title'.tr(), style: JV2.display(context, 20))),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'concierge.exit_body'.tr(),
                style: const TextStyle(fontSize: 13.5, height: 1.5, color: JV2.inkSub),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      key: const Key('exit-whatsapp'),
                      onTap: _whatsapp,
                      child: Container(
                        height: 50,
                        decoration: BoxDecoration(color: AppColors.whatsapp, borderRadius: BorderRadius.circular(14)),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const FaIcon(FontAwesomeIcons.whatsapp, color: Colors.white, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'unit.whatsapp'.tr(),
                              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: JV2PrimaryButton(
                      key: const Key('exit-request-call'),
                      height: 50,
                      onPressed: _sent ? null : _requestCall,
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              _sent ? 'unit.call_sent_short'.tr() : 'unit.request_call'.tr(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Center(
                child: GestureDetector(
                  key: const Key('exit-dismiss'),
                  onTap: () => Navigator.pop(context),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'concierge.exit_dismiss'.tr(),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: JV2.navy,
                        decoration: TextDecoration.underline,
                        decorationColor: JV2.navy,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
