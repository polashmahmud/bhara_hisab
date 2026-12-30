import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../data/store.dart';
import '../services/reminder.dart';
import '../sheets/charge_sheet.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'auth_screen.dart' show isPin;
import 'home_shell.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final session = context.read<Session>();
    final store = context.read<Store>();
    if (store.pending > 0) await store.sync();
    if (!context.mounted || !session.signedIn) return;
    final unsent = store.pending + store.refused;
    final ok = await confirm(
      context,
      title: 'লগআউট করবেন?',
      detail: unsent == 0
          ? 'সব তথ্য সার্ভারে আছে। আবার লগইন করলে ফিরে পাবেন।'
          : '${bn(unsent)}টি তথ্য সার্ভারে যায়নি। লগআউট করলে সেগুলো হারিয়ে যাবে।',
      action: 'লগআউট',
      danger: unsent > 0,
    );
    if (!ok) return;
    await session.logout();
    await store.detach();
    await Reminder.plan(on: false, dueDay: 1);
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final session = context.read<Session>();
    final store = context.read<Store>();
    final done = await showAppSheet<bool>(
      context,
      (_) => _PinForm(
        title: 'অ্যাকাউন্ট মুছুন',
        detail:
            'আপনার সব ভাড়াটিয়া, হিসাব আর নথি সার্ভার থেকে চিরতরে মুছে যাবে। '
            'এই নম্বরে আমাদের অন্য অ্যাপ চালালে সেখানকার তথ্যও মুছবে। আর ফেরানো যাবে না।',
        action: 'চিরতরে মুছুন',
        danger: true,
        submit: (current, _) => session.deleteAccount(current),
      ),
    );
    if (done == true) {
      await store.detach();
      await Reminder.plan(on: false, dueDay: 1);
    }
  }

  Future<void> _changePin(BuildContext context) async {
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);
    final done = await showAppSheet<bool>(
      context,
      (_) => _PinForm(
        title: 'পিন বদলান',
        detail: 'অন্য ফোনে লগইন থাকলে সেগুলো বেরিয়ে যাবে।',
        action: 'পিন বদলান',
        askNew: true,
        submit: session.changePin,
      ),
    );
    if (done == true) showToast(messenger, 'পিন বদলানো হয়েছে');
  }

  Future<void> _setDueDay(Store s, int day) async {
    await s.saveDueDay(day);
    await Reminder.plan(on: s.reminding, dueDay: day);
  }

  Future<void> _remind(BuildContext context, Store s, bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    if (on && !await _allowed()) {
      showToast(messenger, 'ফোনের সেটিং থেকে নোটিফিকেশনের অনুমতি দিন');
      return;
    }
    await s.setReminding(on);
    await Reminder.plan(on: on, dueDay: s.dueDay);
  }

  Future<bool> _allowed() async {
    try {
      return await Reminder.askPermission();
    } catch (e) {
      debugPrint('reminder: $e');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final account = context.watch<Session>().account;
    final when = s.syncedAt;
    final syncing = s.status == SyncStatus.syncing;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        TabTitle('সেটিং', bn(account?.phone ?? '')),
        const SectionTitle('ভাড়ার দিন'),
        RowsCard(
          rows: [
            MonthRow(
              'প্রতি মাসের ${bn(s.dueDay)} তারিখ',
              onBack: s.dueDay <= 1 ? null : () => _setDueDay(s, s.dueDay - 1),
              onNext: s.dueDay >= 28 ? null : () => _setDueDay(s, s.dueDay + 1),
            ),
            SwitchRow(
              'মনে করিয়ে দিন',
              detail: 'ওই দিন সকাল ৯টার দিকে নোটিফিকেশন',
              on: s.reminding,
              onChanged: (v) => _remind(context, s, v),
            ),
          ],
        ),
        SectionTitle(
          'চার্জ টেমপ্লেট',
          trailing: LinkText(
            '+ যোগ',
            key: const ValueKey('add_template'),
            onTap: () => openTemplateSheet(context),
          ),
        ),
        if (s.templates.isEmpty)
          const EmptyCard(
            'বিদ্যুৎ, পানি বা সার্ভিস চার্জ একবার লিখে রাখুন, নতুন ভাড়াটিয়ার সময় টিক দিলেই যোগ হবে',
          )
        else
          RowsCard(
            rows: [
              for (final t in s.templates)
                Tap(
                  onTap: () => openTemplateSheet(context, edit: t),
                  child: Fact(t.info.name, chargePrice(t.info)),
                ),
            ],
          ),
        const SectionTitle('সার্ভারে রাখা'),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  RoundIcon(
                    s.pending + s.refused == 0
                        ? LucideIcons.cloudCheck
                        : LucideIcons.cloudUpload,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt.b(
                          syncing
                              ? 'মিলিয়ে নেওয়া হচ্ছে…'
                              : s.pending == 0
                              ? 'সব তথ্য সার্ভারে আছে'
                              : '${bn(s.pending)}টি তথ্য পাঠানো বাকি',
                          size: AppText.body2,
                        ),
                        Txt.sub(
                          s.syncError ??
                              (when == null
                                  ? 'এখনো মেলানো হয়নি'
                                  : 'শেষবার ${ago(ymd(when), s.today)}, '
                                        '${bn(TimeOfDay.fromDateTime(when).format(context))}'),
                        ),
                      ],
                    ),
                  ),
                  IconTap(
                    LucideIcons.refreshCw,
                    label: 'এখনই মিলিয়ে নিন',
                    color: AppColors.green,
                    onTap: syncing ? null : s.sync,
                  ),
                ],
              ),
              if (s.refused > 0) ...[
                const SizedBox(height: 12),
                NoteBox(
                  tone: Tone.warn,
                  icon: LucideIcons.triangleAlert,
                  title: '${bn(s.refused)}টি তথ্য সার্ভার নেয়নি',
                  detail: 'তথ্যগুলো ফোনে আছে। অ্যাপ আপডেট করে আবার পাঠান।',
                ),
                const SizedBox(height: 8),
                AppButton(
                  'আবার পাঠান',
                  kind: ButtonKind.outline,
                  onTap: s.retryRefused,
                ),
              ],
            ],
          ),
        ),
        const SectionTitle('অ্যাকাউন্ট'),
        RowsCard(
          rows: [
            _Item(
              LucideIcons.lockKeyhole,
              'পিন বদলান',
              () => _changePin(context),
            ),
            _Item(LucideIcons.logOut, 'লগআউট', () => _logout(context)),
            _Item(
              LucideIcons.trash2,
              'অ্যাকাউন্ট মুছুন',
              () => _deleteAccount(context),
              color: AppColors.red,
            ),
          ],
        ),
      ],
    );
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  const _Item(this.icon, this.label, this.onTap, {this.color = AppColors.ink});

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, size: AppIcon.s18, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Txt(label, size: AppText.body2, color: color),
          ),
          const Icon(
            LucideIcons.chevronRight,
            size: AppIcon.s16,
            color: AppColors.ink3,
          ),
        ],
      ),
    ),
  );
}

/// Asks for the current PIN, and the new one when changing it.
class _PinForm extends StatefulWidget {
  final String title;
  final String detail;
  final String action;
  final bool askNew;
  final bool danger;
  final Future<void> Function(String current, String next) submit;

  const _PinForm({
    required this.title,
    required this.detail,
    required this.action,
    this.askNew = false,
    this.danger = false,
    required this.submit,
  });

  @override
  State<_PinForm> createState() => _PinFormState();
}

class _PinFormState extends State<_PinForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final error = !isPin(_current.text)
        ? 'বর্তমান ৬ সংখ্যার পিন লিখুন'
        : widget.askNew && !isPin(_next.text)
        ? 'নতুন পিন ৬ সংখ্যার হতে হবে'
        : widget.askNew && bnToEn(_next.text) != bnToEn(_again.text)
        ? 'দুবার লেখা নতুন পিন এক নয়'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _busy = true);
    final nav = Navigator.of(context);
    try {
      await widget.submit(bnToEn(_current.text), bnToEn(_next.text));
      if (mounted) nav.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt.b(widget.title, size: AppText.display),
      const SizedBox(height: 6),
      Txt(widget.detail, color: AppColors.ink2, height: 1.45),
      const SizedBox(height: 16),
      RowsCard(
        rows: [
          _field('বর্তমান পিন', _current),
          if (widget.askNew) ...[
            _field('নতুন পিন', _next),
            _field('আবার লিখুন', _again),
          ],
        ],
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Txt(_error!, color: AppColors.red),
        ),
      const SizedBox(height: 20),
      AppButton(
        widget.action,
        kind: widget.danger ? ButtonKind.danger : ButtonKind.primary,
        busy: _busy,
        onTap: _submit,
      ),
    ],
  );

  Widget _field(String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        SizedBox(width: 112, child: Txt.sub(label, size: AppText.label)),
        Expanded(
          child: TextField(
            controller: c,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9০-৯]')),
              LengthLimitingTextInputFormatter(6),
            ],
            style: const TextStyle(
              fontSize: AppText.title,
              fontWeight: FontWeight.w700,
              letterSpacing: 6,
            ),
            decoration: bareInput(null),
          ),
        ),
      ],
    ),
  );
}
