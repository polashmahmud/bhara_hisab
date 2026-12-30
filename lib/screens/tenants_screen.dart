import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../sheets/bulk_sheet.dart';
import '../sheets/move_out_sheet.dart';
import '../sheets/pay_sheet.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/sync_line.dart';
import '../widgets/tenant_parts.dart';
import 'home_shell.dart';
import 'tenant_form.dart';
import 'tenant_screen.dart';

enum _Show { all, owing, clear }

class TenantsScreen extends StatefulWidget {
  const TenantsScreen({super.key});

  @override
  State<TenantsScreen> createState() => _TenantsScreenState();
}

class _TenantsScreenState extends State<TenantsScreen> {
  final _search = TextEditingController();
  _Show _show = _Show.all;
  bool _gone = false;

  /// Tenants ticked for one action; null when not choosing.
  Set<String>? _picked;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Store s, Book b) {
    final q = unitKey(_search.text);
    return q.isEmpty ||
        [
          b.tenant.name,
          b.tenant.unit,
          b.tenant.phone,
          s.property(b.tenant.propertyId)?.name ?? '',
        ].any((x) => unitKey(x).contains(q));
  }

  void _tap(Book b) {
    final picked = _picked;
    if (picked == null) {
      openPage(context, TenantScreen(tenantId: b.id));
      return;
    }
    setState(
      () => picked.contains(b.id) ? picked.remove(b.id) : picked.add(b.id),
    );
  }

  Future<void> _menu(Book b) async {
    if (_picked != null) return;
    final t = b.tenant;
    final s = context.read<Store>();
    final what = await showAppSheet<String>(
      context,
      (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHead(t.name, flatOf(s, t)),
          RowsCard(
            rows: [
              for (final (id, icon, text) in [
                if (b.payMonth(monthOf(s.today)) != null)
                  ('pay', LucideIcons.banknote, 'ভাড়া আদায়'),
                ('edit', LucideIcons.pencil, 'এডিট করুন'),
                if (t.active)
                  ('out', LucideIcons.logOut, 'চলে গেছেন')
                else
                  ('back', LucideIcons.undo2, 'ফিরিয়ে আনুন'),
                ('pick', LucideIcons.listChecks, 'একাধিক বাছুন'),
                ('delete', LucideIcons.trash2, 'মুছে ফেলুন'),
              ])
                Tap(
                  key: ValueKey('menu_$id'),
                  onTap: () => Navigator.pop(ctx, id),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: AppIcon.s18,
                          color: id == 'delete' ? AppColors.red : AppColors.ink,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Txt(
                            text,
                            size: AppText.body2,
                            color: id == 'delete'
                                ? AppColors.red
                                : AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (what) {
      case 'pay':
        await openPaySheet(context, b.id);
      case 'edit':
        await openPage(context, TenantForm(edit: t));
      case 'out':
        await openMoveOutSheet(context, b.id);
      case 'back':
        await bringBack(context, b.id);
      case 'pick':
        setState(() => _picked = {b.id});
      case 'delete':
        await deleteTenants(context, {b.id});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final cur = monthOf(s.today);
    final sum = MonthSum.of(s.books, cur);
    final here = s.active.toList();
    final owing = here.where((b) => b.due(cur) > 0).length;
    final shown = [
      for (final b in here)
        if (_matches(s, b) &&
            switch (_show) {
              _Show.all => true,
              _Show.owing => b.due(cur) > 0,
              _Show.clear => b.due(cur) <= 0,
            })
          b,
    ];
    final gone = s.gone.where((b) => _matches(s, b)).toList();
    final groups = <Property?, List<Book>>{};
    for (final b in shown) {
      (groups[s.property(b.tenant.propertyId)] ??= []).add(b);
    }

    final picked = _picked;
    return PopScope(
      canPop: picked == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _picked = null);
      },
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: TabTitle('ভাড়াটিয়া', mLabel(cur))),
                    Tap(
                      key: const ValueKey('add_tenant'),
                      label: 'নতুন ভাড়াটিয়া',
                      onTap: () => openPage(context, const TenantForm()),
                      child: const RoundIcon(
                        LucideIcons.plus,
                        size: 44,
                        bg: AppColors.green,
                        fg: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SyncLine(),
                const SizedBox(height: 16),
                if (s.books.isEmpty)
                  const _Welcome()
                else ...[
                  if (here.isNotEmpty) _MonthCard(sum, s.dueDay),
                  if (s.books.length > 4) ...[
                    const SizedBox(height: 12),
                    AppCard(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.search,
                            size: AppIcon.s18,
                            color: AppColors.ink3,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: TextField(
                                key: const ValueKey('search'),
                                controller: _search,
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(fontSize: AppText.body2),
                                decoration: bareInput(
                                  'নাম, ফ্ল্যাট বা মোবাইল খুঁজুন',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (here.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ChipLine(
                      children: [
                        for (final (v, text) in [
                          (_Show.all, 'সব ${bn(here.length)}'),
                          (_Show.owing, 'বাকি ${bn(owing)}'),
                          (_Show.clear, 'শোধ ${bn(here.length - owing)}'),
                        ])
                          AppChip(
                            text,
                            on: _show == v,
                            onTap: () => setState(() => _show = v),
                          ),
                        if (owing > 1 && picked == null)
                          AppChip(
                            'একসাথে আদায়',
                            key: const ValueKey('bulk'),
                            leading: const Icon(
                              LucideIcons.banknote,
                              size: AppIcon.s14,
                              color: AppColors.green,
                            ),
                            onTap: () => openBulkSheet(context),
                          ),
                      ],
                    ),
                  ],
                  for (final MapEntry(key: p, value: list) in groups.entries)
                    ..._group(s, p, list),
                  if (shown.isEmpty && here.isNotEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: EmptyCard('এখানে কেউ নেই'),
                    ),
                  if (gone.isNotEmpty) ...[
                    SectionTitle(
                      'আগের ভাড়াটিয়া',
                      count: '${bn(gone.length)}জন',
                      trailing: LinkText(
                        _gone ? 'লুকান' : 'দেখুন',
                        key: const ValueKey('show_gone'),
                        onTap: () => setState(() => _gone = !_gone),
                      ),
                    ),
                    if (_gone) ..._tiles(s, gone),
                  ],
                ],
              ],
            ),
          ),
          if (picked != null) _pickBar(s, picked),
        ],
      ),
    );
  }

  List<Widget> _group(Store s, Property? p, List<Book> list) => [
    SectionTitle(
      p?.name ?? 'ভবন ছাড়া',
      count: [
        '${bn(list.length)}জন',
        if (p != null)
          switch (vacantUnits(p, s.books).length) {
            0 => '',
            final n => '${bn(n)}টি ফ্ল্যাট খালি',
          },
      ].where((x) => x.isNotEmpty).join(' · '),
    ),
    ..._tiles(s, list),
  ];

  List<Widget> _tiles(Store s, List<Book> list) => [
    for (var i = 0; i < list.length; i += 2)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _tile(s, list[i])),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < list.length
                    ? _tile(s, list[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
  ];

  Widget _tile(Store s, Book b) {
    final t = b.tenant;
    final cur = monthOf(s.today);
    final now = standing(b, s.today, s.dueDay);
    final due = b.due(cur);
    final (bg, fg) = toneColors(switch (now.months) {
      0 => Tone.ok,
      1 => Tone.warn,
      _ => Tone.bad,
    });
    final on = _picked?.contains(b.id) ?? false;
    return Semantics(
      selected: on,
      child: GestureDetector(
        onLongPress: () => _menu(b),
        child: Tap(
          key: ValueKey('open_${t.id}'),
          onTap: () => _tap(b),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: AppColors.card().copyWith(
              border: Border.all(
                color: on ? AppColors.green : Colors.transparent,
                width: 2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (_picked != null)
                      Icon(
                        on ? LucideIcons.circleCheckBig : LucideIcons.circle,
                        size: 36,
                        color: on ? AppColors.green : AppColors.track,
                      )
                    else
                      TenantAvatar(t, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Txt.b(t.unit, maxLines: 1, color: AppColors.ink2),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Txt.b(t.name, size: AppText.body2, maxLines: 1),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Txt.b(
                    tk(due > 0 ? due : b.rentFor(cur)),
                    size: AppText.title,
                    color: due > 0 ? fg : AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                const Spacer(),
                Pill(now.text, bg: bg, fg: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pickBar(Store s, Set<String> picked) => Container(
    padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
    decoration: const BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: Row(
      children: [
        IconTap(
          LucideIcons.x,
          label: 'বাছাই বাতিল',
          onTap: () => setState(() => _picked = null),
        ),
        Expanded(child: Txt('${bn(picked.length)}জন', maxLines: 1)),
        IconTap(
          LucideIcons.banknote,
          key: const ValueKey('picked_pay'),
          label: 'ভাড়া আদায়',
          color: AppColors.green,
          onTap: picked.isEmpty
              ? null
              : () async {
                  final done = await openBulkSheet(context, only: picked);
                  if (mounted && done) setState(() => _picked = null);
                },
        ),
        IconTap(
          LucideIcons.trash2,
          key: const ValueKey('picked_delete'),
          label: 'মুছুন',
          color: AppColors.red,
          onTap: picked.isEmpty
              ? null
              : () async {
                  final done = await deleteTenants(context, {...picked});
                  if (mounted && done) setState(() => _picked = null);
                },
        ),
      ],
    ),
  );
}

/// Asks, deletes, and offers to undo. True when deleted.
Future<bool> deleteTenants(BuildContext context, Set<String> ids) async {
  final s = context.read<Store>();
  final messenger = ScaffoldMessenger.of(context);
  final one = ids.length == 1 ? s.book(ids.first)?.tenant.name : null;
  final who = one ?? '${bn(ids.length)}জন ভাড়াটিয়া';
  final ok = await confirm(
    context,
    title: '$who মুছবেন?',
    detail:
        'ভাড়া, অগ্রিম, রিডিং আর নথিসহ সব হিসাব মুছে যাবে। '
        'শুধু চলে গিয়ে থাকলে «চলে গেছেন» বাছুন, হিসাব থেকে যাবে।',
    action: 'মুছে ফেলুন',
    danger: true,
  );
  if (!ok) return false;
  final undo = await s.deleteTenants(ids);
  showToast(messenger, '$who মুছে ফেলা হয়েছে', undo: undo);
  return true;
}

class _MonthCard extends StatelessWidget {
  final MonthSum sum;
  final int dueDay;

  const _MonthCard(this.sum, this.dueDay);

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Figure(
                'এ মাসে আদায়',
                tk(sum.collected),
                size: AppText.pageTitle,
                color: AppColors.green,
              ),
            ),
            const SizedBox(width: 12),
            Pill(
              '${bn(sum.count)} জনে ${bn(sum.paid)} জন শোধ',
              bg: sum.paid == sum.count ? AppColors.sage : AppColors.cream,
              fg: sum.paid == sum.count ? AppColors.green : AppColors.ink2,
            ),
          ],
        ),
        const SizedBox(height: 8),
        ProgressBar(
          percent: sum.expected > 0 ? sum.collected / sum.expected * 100 : 0,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: Figure('মোট প্রাপ্য', tk(sum.expected))),
            const SizedBox(width: 8),
            Expanded(
              child: Figure(
                'বাকি',
                tk(sum.left),
                color: sum.left > 0 ? AppColors.red : AppColors.ink,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Figure(
                'আগের বকেয়া',
                tk(sum.older),
                color: sum.older > 0 ? AppColors.red : AppColors.ink,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: RoundIcon(LucideIcons.users, size: 52),
        ),
        const SizedBox(height: 14),
        const Txt.b('প্রথম ভাড়াটিয়া যোগ করুন', size: AppText.title),
        const SizedBox(height: 4),
        const Txt(
          'নাম, ফ্ল্যাট আর ভাড়া দিলেই প্রতি মাসের হিসাব নিজে থেকে তৈরি হবে।',
          color: AppColors.ink2,
          height: 1.45,
        ),
        const SizedBox(height: 18),
        AppButton(
          'ভাড়াটিয়া যোগ করুন',
          key: const ValueKey('first_tenant'),
          icon: LucideIcons.plus,
          onTap: () => openPage(context, const TenantForm()),
        ),
      ],
    ),
  );
}
