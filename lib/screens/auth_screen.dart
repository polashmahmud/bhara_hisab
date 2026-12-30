import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../data/store.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../widgets/parts.dart';

final _phonePattern = RegExp(r'^(?:\+?88)?01[3-9]\d{8}$');

bool isPhone(String raw) =>
    _phonePattern.hasMatch(bnToEn(raw).replaceAll(RegExp(r'[\s-]'), ''));

bool isPin(String raw) => RegExp(r'^\d{6}$').hasMatch(bnToEn(raw));

/// Sign-in and sign-up on one page: a mobile number and a six-digit PIN.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late final _session = context.read<Session>();
  late final _phone = TextEditingController(text: _session.account?.phone);
  final _pin = TextEditingController();
  final _again = TextEditingController();
  bool _new = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _pin.dispose();
    _again.dispose();
    super.dispose();
  }

  String? _check() {
    if (!isPhone(_phone.text)) return '১১ সংখ্যার মোবাইল নম্বর লিখুন';
    if (!isPin(_pin.text)) return 'পিন ৬ সংখ্যার';
    if (_new && bnToEn(_pin.text) != bnToEn(_again.text)) {
      return 'দুবার লেখা পিন এক নয়';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final problem = _check();
    setState(() => _error = problem);
    if (problem != null) return;
    setState(() => _busy = true);
    final store = context.read<Store>();
    final phone = bnToEn(_phone.text.trim());
    final pin = bnToEn(_pin.text);
    try {
      await (_new ? _session.register(phone, pin) : _session.login(phone, pin));
      TextInput.finishAutofillContext();
      await store.attach();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Leaves an ended sign-in behind; what was never sent is lost with it.
  Future<void> _useAnother() async {
    final store = context.read<Store>();
    final unsent = store.pending + store.refused;
    final ok = await confirm(
      context,
      title: 'অন্য অ্যাকাউন্টে যাবেন?',
      detail: unsent == 0
          ? 'এই ফোন থেকে আগের অ্যাকাউন্টের তথ্য সরে যাবে। সার্ভারে সব আছে।'
          : '${bn(unsent)}টি তথ্য এখনো সার্ভারে যায়নি, সেগুলো মুছে যাবে।',
      action: 'হ্যাঁ, যাব',
      danger: unsent > 0,
    );
    if (!ok) return;
    await _session.logout();
    await store.detach();
    if (mounted) setState(_phone.clear);
  }

  @override
  Widget build(BuildContext context) {
    final expired = context.select<Session, bool>((s) => s.expired);
    return Scaffold(
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: AppMark(size: 60),
              ),
              const SizedBox(height: 20),
              const Txt.b('ভাড়া হিসাব', size: AppText.pageTitle),
              const SizedBox(height: 4),
              Txt(
                expired
                    ? 'আপনার লগইনের মেয়াদ শেষ। পিন দিয়ে আবার ঢুকুন, ফোনের তথ্য আগের মতোই আছে।'
                    : _new
                    ? 'মোবাইল নম্বর আর একটি পিন, আর কিছু লাগবে না।'
                    : 'মোবাইল নম্বর আর পিন দিয়ে ঢুকুন।',
                size: AppText.bodyLg,
                color: AppColors.ink2,
                height: 1.4,
              ),
              const SizedBox(height: 28),
              _Input(
                key: const ValueKey('phone'),
                controller: _phone,
                icon: LucideIcons.smartphone,
                label: 'মোবাইল নম্বর',
                hint: '০১৭১২৩৪৫৬৭৮',
                enabled: !expired,
                autofill: AutofillHints.telephoneNumber,
              ),
              const SizedBox(height: 12),
              _Input(
                key: const ValueKey('pin'),
                controller: _pin,
                icon: LucideIcons.lockKeyhole,
                label: _new ? 'নতুন পিন (৬ সংখ্যা)' : 'পিন',
                pin: true,
                autofill: _new
                    ? AutofillHints.newPassword
                    : AutofillHints.password,
                onDone: _new ? null : _submit,
              ),
              if (_new) ...[
                const SizedBox(height: 12),
                _Input(
                  key: const ValueKey('pin_again'),
                  controller: _again,
                  icon: LucideIcons.lockKeyhole,
                  label: 'পিনটি আবার লিখুন',
                  pin: true,
                  onDone: _submit,
                ),
                const SizedBox(height: 10),
                const Txt.sub(
                  'পিনটি মনে রাখুন। এসএমএসে পিন ফেরত পাওয়ার ব্যবস্থা নেই।',
                  size: AppText.meta2,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Txt(_error!, color: AppColors.red),
                ),
              ],
              const SizedBox(height: 24),
              AppButton(
                _new ? 'অ্যাকাউন্ট খুলুন' : 'লগইন',
                key: const ValueKey('submit'),
                busy: _busy,
                onTap: _submit,
              ),
              const SizedBox(height: 12),
              Center(
                child: expired
                    ? LinkText('অন্য অ্যাকাউন্টে যান', onTap: _useAnother)
                    : LinkText(
                        _new
                            ? 'অ্যাকাউন্ট আছে? লগইন করুন'
                            : 'নতুন? অ্যাকাউন্ট খুলুন',
                        onTap: () => setState(() {
                          _new = !_new;
                          _error = null;
                        }),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Input extends StatelessWidget {
  final TextEditingController controller;
  final IconData icon;
  final String label;
  final String? hint;
  final bool pin;
  final bool enabled;
  final String? autofill;
  final VoidCallback? onDone;

  const _Input({
    super.key,
    required this.controller,
    required this.icon,
    required this.label,
    this.hint,
    this.pin = false,
    this.enabled = true,
    this.autofill,
    this.onDone,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    obscureText: pin,
    keyboardType: pin ? TextInputType.number : TextInputType.phone,
    inputFormatters: [
      FilteringTextInputFormatter.allow(
        RegExp(pin ? '[0-9০-৯]' : '[0-9০-৯+ -]'),
      ),
      LengthLimitingTextInputFormatter(pin ? 6 : 17),
    ],
    autofillHints: autofill == null ? null : [autofill!],
    textInputAction: onDone == null
        ? TextInputAction.next
        : TextInputAction.done,
    onSubmitted: onDone == null ? null : (_) => onDone!(),
    style: TextStyle(
      fontSize: AppText.title,
      fontWeight: FontWeight.w700,
      letterSpacing: pin ? 6 : 0.5,
      color: enabled ? AppColors.ink : AppColors.ink3,
    ),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(
        fontSize: AppText.body,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        color: AppColors.ink3,
      ),
      hintText: hint,
      hintStyle: const TextStyle(
        fontWeight: FontWeight.w400,
        color: AppColors.ink4,
      ),
      prefixIcon: Icon(icon, size: AppIcon.s20, color: AppColors.ink3),
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: _border(AppColors.line),
      disabledBorder: _border(AppColors.line),
      focusedBorder: _border(AppColors.green),
    ),
  );

  static OutlineInputBorder _border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.tile),
    borderSide: BorderSide(color: c, width: c == AppColors.green ? 1.5 : 1),
  );
}
