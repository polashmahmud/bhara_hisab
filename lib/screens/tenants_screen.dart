import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../sheets/bulk_sheet.dart';
import '../sheets/move_out_sheet.dart';
import '../sheets/pay_sheet.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/hero_card.dart';
import '../widgets/parts.dart';
import '../widgets/sync_line.dart';
import '../widgets/tenant_parts.dart';
import 'desktop_shell.dart';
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
      isDesktop
          ? context.read<HomeNav>().select(b.id)
          : openPage(context, TenantScreen(tenantId: b.id));
      return;
    }
    setState(
      () => picked.contains(b.id) ? picked.remove(b.id) : picked.add(b.id),
    );
  }

  /// What can be done with a tenant: a sheet on a phone, and in a window a menu
  /// where the right button was pressed.
  Future<void> _menu(Book b, [Offset at = Offset.zero]) async {
    if (_picked != null) return;
    final t = b.tenant;
    final s = context.read<Store>();
    final actions = [
      if (b.payMonth(monthOf(s.today)) != null)
        ('pay', LucideIcons.banknote, 'ভাড়া আদায়'),
      ('edit', LucideIcons.pencil, 'এডিট করুন'),
      if (t.active)
        ('out', LucideIcons.logOut, 'চলে গেছেন')
      else
        ('back', LucideIcons.undo2, 'ফিরিয়ে আনুন'),
      ('pick', LucideIcons.listChecks, 'একাধিক বাছুন'),
      ('delete', LucideIcons.trash2, 'মুছে ফেলুন'),
    ];
    final what = isDesktop
        ? await _popup(actions, at)
        : await showAppSheet<String>(
            context,
            (ctx) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SheetHead(t.name, flatOf(s, t)),
                RowList(
                  rows: [
                    for (final (id, icon, text) in actions)
                      LedgerRow(
                        key: ValueKey('menu_$id'),
                        leading: IconTile(
                          icon,
                          fg: id == 'delete' ? AppColors.red : AppColors.ink2,
                        ),
                        title: text,
                        color: id == 'delete' ? AppColors.red : AppColors.ink,
                        onTap: () => Navigator.pop(ctx, id),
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
    final hero = here.isEmpty
        ? null
        : _MonthHero(
            sum,
            here.where((b) => b.due(cur) > 0).toList(),
            cur,
            late: sum.older > 0 || dayOf(s.today) > s.dueDay,
            quiet: picked != null,
          );
    final filter = owing == 0 || owing == here.length
        ? null
        : Segmented(
            options: [
              (_Show.all, 'সব ${bn(here.length)}'),
              (_Show.owing, 'বাকি ${bn(owing)}'),
              (_Show.clear, 'শোধ ${bn(here.length - owing)}'),
            ],
            value: _show,
            onChanged: (v) => setState(() => _show = v),
          );
    List<Widget> people([Book? open]) => [
      for (final MapEntry(key: p, value: list) in groups.entries)
        ..._group(s, p, list, open),
      if (shown.isEmpty && here.isNotEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 20),
          child: EmptyLine('এখানে কেউ নেই'),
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
        if (_gone)
          for (final b in gone) _row(s, b, open),
      ],
    ];

    if (isDesktop && s.books.isEmpty) {
      return PageList(
        children: [
          TabTitle('ভাড়াটিয়া', mLabel(cur), action: _addButton()),
          const _Welcome(),
        ],
      );
    }
    return PopScope(
      canPop: picked == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _picked = null);
      },
      child: isDesktop
          ? _beside(
              s,
              // Someone is always open: the one chosen, or the first.
              s.book(context.watch<HomeNav>().tenant ?? '') ??
                  shown.firstOrNull ??
                  s.books.first,
              hero,
              filter,
              people,
            )
          : Column(
              children: [
                Expanded(
                  child: PageList(
                    children: [
                      TabTitle('ভাড়াটিয়া', mLabel(cur), action: _addButton()),
                      const SyncLine(),
                      if (s.books.isEmpty)
                        const _Welcome()
                      else ...[
                        ?hero,
                        if (s.books.length > 4) ...[
                          const SizedBox(height: 20),
                          _searchBox(),
                        ],
                        if (filter != null) ...[
                          const SizedBox(height: 20),
                          filter,
                        ],
                        ...people(),
                      ],
                    ],
                  ),
                ),
                if (picked != null) _pickBar(s, picked),
              ],
            ),
    );
  }

  /// A window: the list, and the tenant [open] beside it.
  Widget _beside(
    Store s,
    Book open,
    Widget? hero,
    Widget? filter,
    List<Widget> Function([Book?]) people,
  ) => LayoutBuilder(
    builder: (context, box) => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: (box.maxWidth * 0.36).clamp(340.0, 440.0),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TabTitle(
                      'ভাড়াটিয়া',
                      mLabel(monthOf(s.today)),
                      action: Row(
                        children: [
                          IconTap(
                            LucideIcons.listChecks,
                            key: const ValueKey('pick'),
                            label: 'একাধিক বাছুন',
                            color: AppColors.ink2,
                            onTap: () => setState(
                              () => _picked = _picked == null ? {} : null,
                            ),
                          ),
                          const SizedBox(width: 4),
                          _addButton(),
                        ],
                      ),
                    ),
                    _searchBox(),
                    if (filter != null) ...[const SizedBox(height: 12), filter],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
                  children: [?hero, ...people(open)],
                ),
              ),
              if (_picked case final picked?) _pickBar(s, picked),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: TenantScreen(key: ValueKey(open.id), tenantId: open.id),
        ),
      ],
    ),
  );

  Future<String?> _popup(List<(String, IconData, String)> actions, Offset at) =>
      showMenu<String>(
        context: context,
        // Over the sidebar too, so that Escape closes the menu and no page.
        useRootNavigator: true,
        position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
        color: AppColors.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.inner),
        ),
        items: [
          for (final (id, icon, text) in actions)
            PopupMenuItem(
              key: ValueKey('menu_$id'),
              value: id,
              height: 40,
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: AppIcon.s16,
                    color: id == 'delete' ? AppColors.red : AppColors.ink2,
                  ),
                  const SizedBox(width: 12),
                  Txt(
                    text,
                    color: id == 'delete' ? AppColors.red : AppColors.ink,
                  ),
                ],
              ),
            ),
        ],
      );

  Widget _addButton() {
    final size = isDesktop ? 40.0 : 48.0;
    final button = Tap(
      key: const ValueKey('add_tenant'),
      label: 'নতুন ভাড়াটিয়া',
      onTap: () => openPage(context, const TenantForm()),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isDesktop ? AppColors.green : AppColors.soft,
          shape: BoxShape.circle,
        ),
        child: Icon(
          LucideIcons.plus,
          size: AppIcon.s20,
          color: isDesktop ? Colors.white : null,
        ),
      ),
    );
    return isDesktop
        ? Tooltip(
            message: kIsWeb ? 'নতুন ভাড়াটিয়া' : 'নতুন ভাড়াটিয়া (Ctrl+N)',
            excludeFromSemantics: true,
            child: button,
          )
        : button;
  }

  Widget _searchBox() => SoftBox(
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 14 : 16),
      child: Row(
        children: [
          const Icon(
            LucideIcons.search,
            size: AppIcon.s18,
            color: AppColors.ink3,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const ValueKey('search'),
              controller: _search,
              focusNode: isDesktop ? context.read<HomeNav>().search : null,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: isDesktop ? AppText.body : AppText.bodyLg,
              ),
              decoration: bareInput('নাম, ফ্ল্যাট বা মোবাইল').copyWith(
                contentPadding: EdgeInsets.symmetric(
                  vertical: isDesktop ? 12 : 15,
                ),
              ),
            ),
          ),
          if (isDesktop)
            if (_search.text.isEmpty)
              const Txt.sub('Ctrl+F')
            else
              IconTap(
                LucideIcons.x,
                label: 'মুছুন',
                color: AppColors.ink3,
                onTap: () => setState(_search.clear),
              ),
        ],
      ),
    ),
  );

  List<Widget> _group(Store s, Property? p, List<Book> list, Book? open) => [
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
    for (final b in list) _row(s, b, open),
  ];

  Widget _row(Store s, Book b, Book? open) {
    final t = b.tenant;
    final cur = monthOf(s.today);
    final now = standing(b, s.today, s.dueDay);
    final due = b.due(cur);
    final on = _picked?.contains(b.id) ?? false;
    return Semantics(
      selected: _picked == null ? b == open : on,
      child: GestureDetector(
        onLongPress: isDesktop ? null : () => _menu(b),
        onSecondaryTapUp: isDesktop ? (d) => _menu(b, d.globalPosition) : null,
        child: CustomPaint(
          painter: _picked == null && b == open
              ? const RowTint(AppColors.greenSoft)
              : null,
          child: LedgerRow(
            key: ValueKey('open_${t.id}'),
            leading: _picked == null
                ? TenantAvatar(t, size: 46)
                : SizedBox.square(
                    dimension: 46,
                    child: Icon(
                      on ? LucideIcons.circleCheckBig : LucideIcons.circle,
                      size: 28,
                      color: on ? AppColors.green : AppColors.ink3,
                    ),
                  ),
            title: t.name,
            detail: t.unit,
            value: tk(due > 0 ? due : b.rentFor(cur)),
            valueColor: due > 0 ? AppColors.red : AppColors.ink,
            valueDetail: now.text,
            onTap: () => _tap(b),
          ),
        ),
      ),
    );
  }

  Widget _pickBar(Store s, Set<String> picked) => Container(
    margin: EdgeInsets.fromLTRB(16, 4, 16, isDesktop ? 16 : 4),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.soft,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      children: [
        IconTap(
          LucideIcons.x,
          label: 'বাছাই বাতিল',
          onTap: () => setState(() => _picked = null),
        ),
        Expanded(
          child: Txt(
            picked.isEmpty ? 'নামে চাপুন' : '${bn(picked.length)}জন',
            maxLines: 1,
          ),
        ),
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
        'শুধু চলে গিয়ে থাকলে “চলে গেছেন” বাছুন, হিসাব থেকে যাবে।',
    action: 'মুছে ফেলুন',
    danger: true,
  );
  if (!ok) return false;
  final undo = await s.deleteTenants(ids);
  showToast(messenger, '$who মুছে ফেলা হয়েছে', undo: undo);
  return true;
}

/// How the month stands across everyone, and collecting what is owed.
class _MonthHero extends StatelessWidget {
  final MonthSum sum;
  final List<Book> owing;
  final String cur;

  /// Someone is past the day rent was due.
  final bool late;

  /// While choosing tenants the bar below has the actions.
  final bool quiet;

  const _MonthHero(
    this.sum,
    this.owing,
    this.cur, {
    required this.late,
    required this.quiet,
  });

  @override
  Widget build(BuildContext context) {
    final total = owing.fold<double>(0, (a, b) => a + b.due(cur));
    if (owing.isEmpty) {
      return HeroCard(
        compact: isDesktop,
        tone: HeroTone.clear,
        label: sum.count == 0 ? 'এ মাসে' : 'এ মাসে আদায়',
        amount: sum.count == 0 ? null : sum.collected,
        title: 'কিছু বাকি নেই',
        detail: sum.count == 0
            ? 'ভাড়া নেওয়ার সময় হলে এখানে দেখা যাবে।'
            : '${bn(sum.count)}জনের সবাই ভাড়া দিয়েছেন।',
      );
    }
    final collect = quiet
        ? null
        : owing.length > 1
        ? AppButton(
            'একসাথে আদায়',
            key: const ValueKey('bulk'),
            small: true,
            onTap: () => openBulkSheet(context),
          )
        : AppButton(
            'ভাড়া আদায়',
            key: const ValueKey('collect_one'),
            small: true,
            onTap: () => openPaySheet(context, owing.single.id),
          );
    return HeroCard(
      compact: isDesktop,
      tone: late ? HeroTone.owe : HeroTone.even,
      label: isDesktop ? '${bn(owing.length)}জনের কাছে বাকি' : 'মোট বাকি',
      amount: total,
      detail: isDesktop ? null : '${bn(owing.length)}জনের কাছে',
      corner: isDesktop ? collect : null,
      stub: [if (!isDesktop) ?collect],
      children: [
        SizedBox(height: isDesktop ? 8 : 16),
        ProgressBar(
          percent: sum.expected > 0 ? sum.collected / sum.expected * 100 : 0,
        ),
        SizedBox(height: isDesktop ? 8 : 12),
        if (isDesktop)
          Txt.sub(
            [
              'এ মাসে ${tk(sum.expected)}-এর মধ্যে ${tk(sum.collected)} আদায়',
              if (sum.older > 0) 'আগের বকেয়া ${tk(sum.older)}',
            ].join(' · '),
            color: AppColors.ink2,
            height: 1.4,
          )
        else
          Row(
            children: [
              for (final (label, v) in [
                ('এ মাসে আদায়', sum.collected),
                ('এ মাসের ভাড়া', sum.expected),
                if (sum.older > 0) ('আগের বকেয়া', sum.older),
              ])
                Expanded(child: Figure(label, tk(v))),
            ],
          ),
      ],
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => Empty(
    title: 'এখনো কেউ নেই',
    detail: 'নাম, ফ্ল্যাট আর ভাড়া দিলেই প্রতি মাসের হিসাব নিজে থেকে তৈরি হবে।',
    actions: [
      AppButton(
        'ভাড়াটিয়া যোগ করুন',
        key: const ValueKey('first_tenant'),
        small: true,
        onTap: () => openPage(context, const TenantForm()),
      ),
      const SizedBox(height: 8),
      LinkText(
        'ধাপে ধাপে দেখিয়ে দিন',
        key: const ValueKey('setup_again'),
        onTap: () => context.read<Store>().setSetup(SetupMark.started),
      ),
    ],
  );
}
