import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/error/exceptions.dart';
import '../../core/storage/app_storage.dart';
import '../../core/widgets/jv2.dart';
import '../auth/presentation/pages/login_page.dart';
import '../main/presentation/pages/main_page.dart';
import 'profile_api.dart';
import 'profile_page.dart';

/// The fields behind the profile. Phone is how you sign in, so it is shown but not changed here. Email can
/// be changed unless the account signed in with Google/Apple, which owns it. Pops with the saved [ProfileData].
class EditProfilePage extends StatefulWidget {
  final ProfileData profile;
  final ProfileApi api;
  const EditProfilePage({super.key, required this.profile, required this.api});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final _name = TextEditingController(text: widget.profile.name);
  late final _email = TextEditingController(text: widget.profile.email ?? '');
  late final _phone = TextEditingController(text: widget.profile.phone ?? '');
  late final _city = TextEditingController(text: widget.profile.city ?? '');
  late final _company = TextEditingController(
    text: widget.profile.company ?? '',
  );
  late final _bio = TextEditingController(text: widget.profile.bio ?? '');
  late String _lang;
  bool _langReady = false;
  String? _picture;
  bool _busy = false, _dirty = false, _uploading = false;
  String? _errorMessage;

  static final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  ProfileData get _p => widget.profile;

  @override
  void initState() {
    super.initState();
    _picture = _p.picture;
    for (final c in [_name, _email, _phone, _city, _company, _bio]) {
      c.addListener(() => setState(() => _dirty = true));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // context.locale depends on an InheritedWidget, which can't be read until the
    // element is in the tree — initState is too early and throws. didChangeDependencies
    // always runs before the first build, so _lang is still set before anything reads it.
    if (!_langReady) {
      _langReady = true;
      // The app's currently active language, not the account's stored preference —
      // those can disagree (e.g. switched devices, or it was never set), and _save()
      // only needs the full app-rebuild flow when the user actually flips the chip
      // away from what's showing right now. Comparing against the stored value
      // instead made it misfire on every save and dump the user back to Home.
      _lang = context.locale.languageCode;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _city, _company, _bio]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _emailOk =>
      _email.text.trim().isEmpty ||
      _emailRe.hasMatch(_email.text.trim());

  bool get _canSave =>
      _dirty && !_busy && _name.text.trim().length >= 2 && _emailOk;

  void _toast(String key) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(key.tr())));

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 85,
    );
    if (x == null) return;
    setState(() => _uploading = true);
    try {
      final url = await widget.api.upload(x.path);
      if (mounted) {
        setState(() {
          _picture = url;
          _dirty = true;
        });
      }
    } catch (_) {
      if (mounted) _toast('profile.photo_failed');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _errorMessage = null;
    });
    try {
      final phone = _phone.text.trim();
      // /me/profile never touches phone; a social-login account's own number goes
      // through its dedicated endpoint so the backend can validate and normalize it.
      if (_p.isSocialLogin && phone.isNotEmpty && phone != (_p.phone ?? '')) {
        await widget.api.setContactPhone(phone);
      }
      final saved = await widget.api.save({
        'name': _name.text.trim(),
        'city': _city.text.trim(),
        'profile_picture': _picture ?? '',
        'preferred_language': _lang,
        // Google/Apple owns a social-login account's email — the backend rejects the
        // request outright if this key is present at all, even unchanged, which was
        // blocking every save (phone included) for every current account.
        if (!_p.isSocialLogin) 'email': _email.text.trim(),
        if (_p.isCustomer) ...{
          'company_name': _company.text.trim(),
          'bio': _bio.text.trim(),
        },
      });
      unawaited(AppStorage.saveUserName(saved.name));
      if (!mounted) return;
      if (_lang != context.locale.languageCode) {
        // a language change rebuilds the whole app so every screen picks it up
        await context.setLocale(Locale(_lang));
        await AppStorage.setLanguage(_lang);
        if (!mounted) return;
        Navigator.pushAndRemoveUntil(
          context,
          PageRouteBuilder(
            pageBuilder: (_, _, _) =>
                AppStorage.isLoggedIn ? const MainPage() : const LoginPage(),
            transitionDuration: Duration.zero,
          ),
          (_) => false,
        );
        return;
      }
      Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        final msg = e is ServerException ? e.message : null;
        setState(() {
          _busy = false;
          _errorMessage = msg;
        });
        if (msg == null) _toast('profile.save_failed');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final seller = _p.isCustomer;
    return Scaffold(
      backgroundColor: JV2.bgDeep,
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(
              kProfilePad,
              MediaQuery.of(context).padding.top + 10,
              kProfilePad,
              12,
            ),
            decoration: const BoxDecoration(
              color: Color(0xF0FAFBFD),
              border: Border(bottom: BorderSide(color: JV2.line)),
            ),
            child: Row(
              children: [
                GestureDetector(
                  key: const Key('edit-close'),
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: JV2.surface,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: JV2.line),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 17,
                      color: JV2.ink,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'profile.edit_title'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: JV2.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 38),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                kProfilePad,
                22,
                kProfilePad,
                28,
              ),
              children: [
                _photoRow(seller),
                const SizedBox(height: 26),
                _section('profile.personal'.tr()),
                _field('profile.full_name'.tr(), _name, key: 'f-name'),
                const SizedBox(height: 16),
                _field('profile.city'.tr(), _city, key: 'f-city'),
                const SizedBox(height: 16),
                Text('profile.app_language'.tr(), style: _label),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final code in const ['en', 'ar']) ...[
                      if (code == 'ar') const SizedBox(width: 8),
                      Expanded(child: _langChip(code)),
                    ],
                  ],
                ),
                const SizedBox(height: 26),
                _section('profile.contact'.tr()),
                _field(
                  'profile.mobile'.tr(),
                  _phone,
                  key: 'f-phone',
                  readOnly: !_p.isSocialLogin,
                  ltr: true,
                  trailing: !_p.isSocialLogin && _p.phone != null ? const VerifiedTick() : null,
                  hint: _p.isSocialLogin
                      ? 'profile.mobile_hint_social'.tr()
                      : 'profile.mobile_hint'.tr(),
                ),
                const SizedBox(height: 16),
                _field(
                  'profile.email'.tr(),
                  _email,
                  key: 'f-email',
                  ltr: true,
                  readOnly: _p.isSocialLogin,
                  hint: _p.isSocialLogin
                      ? 'profile.email_hint_social'.tr()
                      : 'profile.email_hint'.tr(),
                ),
                if (!_emailOk) ...[
                  const SizedBox(height: 7),
                  Text(
                    'profile.email_invalid'.tr(),
                    key: const Key('email-invalid'),
                    style: const TextStyle(fontSize: 11.5, color: JV2.danger),
                  ),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: 7),
                  Text(
                    _errorMessage!,
                    key: const Key('profile-error'),
                    style: const TextStyle(fontSize: 11.5, color: JV2.danger),
                  ),
                ],
                if (seller) ...[
                  const SizedBox(height: 26),
                  _section('profile.seller_profile'.tr()),
                  _field('profile.company'.tr(), _company, key: 'f-company'),
                  const SizedBox(height: 16),
                  _field(
                    'profile.about_you'.tr(),
                    _bio,
                    key: 'f-bio',
                    lines: 4,
                    maxLength: 300,
                    hint: 'profile.about_hint'.tr(
                      args: ['${_bio.text.length}'],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              kProfilePad,
              12,
              kProfilePad,
              MediaQuery.of(context).padding.bottom + 12,
            ),
            decoration: const BoxDecoration(
              color: Color(0xF5FAFBFD),
              border: Border(top: BorderSide(color: JV2.line)),
            ),
            child: JV2PrimaryButton(
              key: const Key('save-profile'),
              onPressed: _canSave ? _save : null,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text('profile.save'.tr()),
            ),
          ),
        ],
      ),
    );
  }

  static const _label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: JV2.ink,
  );

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(t.toUpperCase(), style: JV2.eyebrow),
  );

  Widget _photoRow(bool seller) {
    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            ProfileAvatar(url: _picture, name: _name.text, size: 76),
            PositionedDirectional(
              end: -2,
              bottom: -2,
              child: GestureDetector(
                key: const Key('change-photo'),
                onTap: _uploading ? null : _pickPhoto,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: JV2.navy,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: _uploading
                      ? const Padding(
                          padding: EdgeInsets.all(8),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.photo_camera_outlined,
                          size: 14,
                          color: Colors.white,
                        ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('profile.photo'.tr(), style: _label.copyWith(fontSize: 14)),
              const SizedBox(height: 3),
              Text(
                (seller ? 'profile.photo_hint_seller' : 'profile.photo_hint')
                    .tr(),
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: JV2.inkSub,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  GestureDetector(
                    onTap: _uploading ? null : _pickPhoto,
                    child: Text(
                      'profile.change'.tr(),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: JV2.navy,
                      ),
                    ),
                  ),
                  if ((_picture ?? '').isNotEmpty) ...[
                    const SizedBox(width: 14),
                    GestureDetector(
                      key: const Key('remove-photo'),
                      onTap: () => setState(() {
                        _picture = null;
                        _dirty = true;
                      }),
                      child: Text(
                        'profile.remove'.tr(),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: JV2.danger,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _langChip(String code) {
    final on = _lang == code;
    return GestureDetector(
      key: Key('lang-$code'),
      onTap: () => setState(() {
        _lang = code;
        _dirty = true;
      }),
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? JV2.navy : JV2.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: on ? JV2.navy : JV2.line),
        ),
        child: Text(
          code == 'en' ? 'English' : 'العربية',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
            color: on ? Colors.white : JV2.ink,
          ),
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController c, {
    String? key,
    bool readOnly = false,
    bool ltr = false,
    int lines = 1,
    int? maxLength,
    String? hint,
    Widget? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: _label)),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(minHeight: 50),
          alignment: AlignmentDirectional.centerStart,
          padding: EdgeInsets.symmetric(
            horizontal: 14,
            vertical: lines > 1 ? 4 : 0,
          ),
          decoration: BoxDecoration(
            color: readOnly ? JV2.fillFaint : JV2.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: JV2.line),
          ),
          child: TextField(
            key: key == null ? null : Key(key),
            controller: c,
            readOnly: readOnly,
            minLines: lines,
            maxLines: lines,
            maxLength: maxLength,
            textDirection: readOnly || ltr ? ui.TextDirection.ltr : null,
            style: TextStyle(
              fontSize: lines > 1 ? 14 : 15,
              height: lines > 1 ? 1.5 : null,
              color: readOnly ? JV2.inkSub : JV2.ink,
            ),
            textAlignVertical: TextAlignVertical.center,
            decoration: const InputDecoration(
              border: InputBorder.none,
              filled: false,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              counterText: '',
              isDense: false,
            ),
          ),
        ),
        if (hint != null) ...[
          const SizedBox(height: 7),
          SizedBox(
            width: double.infinity,
            child: Text(
              hint,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: JV2.inkSub,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
