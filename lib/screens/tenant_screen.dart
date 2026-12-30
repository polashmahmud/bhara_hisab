import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../services/contact.dart';
import '../services/rent_pdf.dart';
import '../sheets/advance_sheet.dart';
import '../sheets/charge_sheet.dart';
import '../sheets/document_sheet.dart';
import '../sheets/message_sheet.dart';
import '../sheets/month_sheet.dart';
import '../sheets/move_out_sheet.dart';
import '../sheets/pay_sheet.dart';
import '../sheets/reading_sheet.dart';
import '../sheets/rent_change_sheet.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/hero_card.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'document_screen.dart';
import 'tenant_form.dart';
import 'tenants_screen.dart';

/// Everything about one tenant: a page of its own on a phone, beside the list
/// in a window.
class TenantScreen extends StatefulWidget {
  final String tenantId;

  const TenantScreen({super.key, required this.tenantId});

  @override
  State<TenantScreen> createState() => _TenantScreenState();
}

class _TenantScreenState extends State<TenantScreen> {
  static const _firstRows = 12;
  bool _allRows = false;

  /// The ledger, the money around it, or who they are.
  int _view = 0;

  Future<void> _delete(Tenant t) async {
    final nav = Navigator.of(context);
    if (await deleteTenants(context, {t.id}) && !isDesktop) nav.pop();
  }

  Future<void> _drop(String type, String id, String done) async {
    final s = context.read<Store>();
    final messenger = ScaffoldMessenger.of(context);
    final undo = await s.delete(type, id);
    showToast(messenger, done, undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final b = s.book(widget.tenantId);
    if (b == null) {
      return SubPage(
        title: 'ভাড়াটিয়া',
        back: !isDesktop,
        children: const [EmptyLine('এই ভাড়াটিয়া আর নেই')],
      );
    }
    final t = b.tenant;
    final cur = monthOf(s.today);
    final due = b.due(cur);
    final now = standing(b, s.today, s.dueDay);
    final payable = b.payMonth(cur);
    final rows = [...b.ledger(cur), ...b.ahead(cur)].reversed.toList();
    final unread = [
      for (final r in b.ledger(cur))
        if (!r.opening)
          for (final c in b.unread(r.month)) (r.month, c),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // In a window with room for it, the ledger and the rest go side by side.
        final wide = isDesktop && box.maxWidth >= 1000;
        final side = _view == 0 ? 1 : _view;
        return SubPage(
          back: !isDesktop,
          width: wide ? 1160 : 720,
          title: t.name,
          subtitle: flatOf(s, t),
          action: IconTap(
            LucideIcons.pencil,
            key: const ValueKey('edit_tenant'),
            label: 'এডিট করুন',
            onTap: () => openPage(context, TenantForm(edit: t)),
          ),
          children: [
            HeroCard(
              tone: due <= 0
                  ? HeroTone.clear
                  : now.months > 1 || dayOf(s.today) > s.dueDay
                  ? HeroTone.owe
                  : HeroTone.even,
              label: due > 0 ? 'মোট বাকি' : now.text,
              amount: due > 0 ? due : null,
              title: 'কিছু বাকি নেই',
              detail: [
                if (due > 0) now.text,
                'মাসে ${tk(b.rentFor(cur))}',
                if (b.credit > 0) 'অগ্রিম ${tk(b.credit)}',
              ].join(' · '),
              corner: TenantAvatar(t, size: 48),
              stub: [
                if (payable != null)
                  AppButton(
                    due > 0 ? 'ভাড়া আদায়' : 'আগাম ভাড়া',
                    key: const ValueKey('pay'),
                    small: true,
                    onTap: () => openPaySheet(context, b.id),
                  ),
                AppButton(
                  'মেসেজ',
                  small: true,
                  kind: ButtonKind.onTint,
                  onTap: () => openMessageSheet(
                    context,
                    b.id,
                    b.owed(cur).firstOrNull?.month ?? b.lastMonth(cur),
                  ),
                ),
                if (t.phone.isNotEmpty)
                  isDesktop
                      ? AppButton(
                          bn(t.phone),
                          icon: LucideIcons.copy,
                          small: true,
                          kind: ButtonKind.onTint,
                          onTap: () =>
                              copyText(context, t.phone, 'নম্বর কপি হয়েছে'),
                        )
                      : AppButton(
                          'কল',
                          small: true,
                          kind: ButtonKind.onTint,
                          onTap: () => call(context, t.phone),
                        ),
              ],
              children: [
                if (!t.active || t.leaseEnd != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (!t.active) Pill('${dmy(t.leftDate!)} চলে গেছেন'),
                        if (t.leaseEnd case final end? when t.active)
                          _expiry('চুক্তি', end, s.today),
                      ],
                    ),
                  ),
              ],
            ),
            for (final (month, c) in unread.reversed.take(3))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Tap(
                  key: ValueKey('unread_${c.id}_$month'),
                  onTap: () => openReadingSheet(context, b.id, c, month),
                  child: NoteBox(
                    tone: Tone.warn,
                    icon: LucideIcons.gauge,
                    title: '${mLabel(month)}: ${c.info.name} রিডিং বাকি',
                    detail: 'রিডিং দিলে বিলটি ভাড়ার সাথে যোগ হবে। চাপুন।',
                  ),
                ),
              ),
            const SizedBox(height: 20),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionTitle('খতিয়ান', first: true),
                        ..._ledger(s, b, rows),
                      ],
                    ),
                  ),
                  const SizedBox(width: 56),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextTabs(
                          const ['টাকা', 'তথ্য'],
                          side - 1,
                          (i) => setState(() => _view = i + 1),
                        ),
                        const SizedBox(height: 8),
                        ...side == 1 ? _money(b) : _about(s, b),
                      ],
                    ),
                  ),
                ],
              )
            else ...[
              TextTabs(
                const ['খতিয়ান', 'টাকা', 'তথ্য'],
                _view,
                (i) => setState(() => _view = i),
              ),
              const SizedBox(height: 8),
              ...switch (_view) {
                0 => _ledger(s, b, rows),
                1 => _money(b),
                _ => _about(s, b),
              },
            ],
          ],
        );
      },
    );
  }

  List<Widget> _ledger(Store s, Book b, List<RentRow> rows) => [
    if (rows.isEmpty)
      EmptyLine('${mLabel(b.tenant.since)} থেকে হিসাব শুরু হবে।')
    else
      for (final r in _allRows ? rows : rows.take(_firstRows)) _Month(b, r),
    if (!_allRows && rows.length > _firstRows)
      Center(
        child: LinkText(
          'আগের আরও ${bn(rows.length - _firstRows)} মাস',
          onTap: () => setState(() => _allRows = true),
        ),
      ),
    const SizedBox(height: 16),
    AppButton(
      'খতিয়ান PDF',
      icon: LucideIcons.fileText,
      kind: ButtonKind.soft,
      onTap: () => openPdf(
        context,
        'খতিয়ান ${b.tenant.name}',
        'khatian.pdf',
        () => statementPdf([
          (book: b, building: s.property(b.tenant.propertyId)?.name),
        ], s.today),
      ),
    ),
  ];

  List<Widget> _money(Book b) => [
    SectionTitle(
      'অগ্রিম',
      first: true,
      count: 'হাতে ${tk(b.credit)}',
      trailing: Row(
        children: [
          if (b.credit > 0) ...[
            LinkText(
              'ফেরত',
              key: const ValueKey('refund_advance'),
              onTap: () => openAdvanceSheet(context, b.id, refund: true),
            ),
            const SizedBox(width: 8),
          ],
          LinkText(
            'যোগ করুন',
            key: const ValueKey('add_advance'),
            onTap: () => openAdvanceSheet(context, b.id),
          ),
        ],
      ),
    ),
    _advances(b),
    SectionTitle(
      'ভাড়ার সাথে চার্জ',
      trailing: LinkText(
        'যোগ করুন',
        key: const ValueKey('add_charge'),
        onTap: () => openChargeSheet(context, b.id),
      ),
    ),
    if (b.charges.isEmpty)
      const EmptyLine('বিদ্যুৎ, পানি বা সার্ভিস চার্জ থাকলে যোগ করুন।')
    else
      for (final c in b.charges)
        LedgerRow(
          leading: IconTile(chargeIcon(c.info)),
          title: c.info.name,
          detail: [
            chargePrice(c.info),
            if (c.since != null) '${mLabel(c.since!)} থেকে',
          ].join(' · '),
          trailing: rowArrow,
          onTap: () => openChargeSheet(context, b.id, edit: c),
        ),
    SectionTitle(
      'মাসিক ভাড়া',
      trailing: LinkText(
        'ভাড়া বদলান',
        key: const ValueKey('change_rent'),
        onTap: () => openRentChangeSheet(context, b.id),
      ),
    ),
    for (final c in b.changes.reversed)
      _Line(
        title: '${mLabel(c.month)} থেকে',
        value: tk(c.amount),
        onDelete: () => _drop(
          'rent_changes',
          c.id,
          '${mLabel(c.month)}-এর ভাড়া বদল মুছে ফেলা হয়েছে',
        ),
      ),
    _Line(title: '${mLabel(b.tenant.since)} থেকে', value: tk(b.tenant.rent)),
  ];

  List<Widget> _about(Store s, Book b) => [
    ..._details(b.tenant),
    SectionTitle(
      'নথি',
      count: b.documents.isEmpty ? null : '${bn(b.documents.length)}টি',
      trailing: LinkText(
        'যোগ করুন',
        key: const ValueKey('add_document'),
        onTap: () => openDocumentSheet(context, b.id),
      ),
    ),
    if (b.documents.isEmpty)
      const EmptyLine('এনআইডি, চুক্তিপত্র আর অন্যান্য কাগজের ছবি রাখুন।')
    else
      for (final d in b.documents)
        Tap(
          wash: true,
          onTap: () => openDocument(context, d),
          child: _Line(
            icon: d.isPdf ? LucideIcons.fileText : LucideIcons.image,
            title: d.name,
            detail: [
              if (d.name != d.type) d.type,
              if (d.expiry case final e?)
                '${e.compareTo(s.today) < 0 ? 'মেয়াদ শেষ' : 'মেয়াদ'} ${dmy(e)}',
              if (s.refusal(d.fileId) case final why?)
                why
              else if (s.waiting(d.fileId))
                'সার্ভারে যাওয়া বাকি',
            ].join(' · '),
            onDelete: () =>
                _drop('documents', d.id, '${d.name} মুছে ফেলা হয়েছে'),
          ),
        ),
    const SizedBox(height: 32),
    if (b.tenant.active)
      AppButton(
        'চলে গেছেন',
        key: const ValueKey('move_out'),
        icon: LucideIcons.logOut,
        kind: ButtonKind.soft,
        onTap: () => openMoveOutSheet(context, b.id),
      )
    else
      AppButton(
        'ফিরিয়ে আনুন',
        key: const ValueKey('bring_back'),
        icon: LucideIcons.undo2,
        kind: ButtonKind.soft,
        onTap: () => bringBack(context, b.id),
      ),
    AppButton(
      'ভাড়াটিয়া মুছুন',
      kind: ButtonKind.danger,
      onTap: () => _delete(b.tenant),
    ),
  ];

  Widget _expiry(String what, String date, String today) =>
      switch (daysBetween(today, date)) {
        < 0 => Pill.tone('$whatর মেয়াদ শেষ', Tone.bad),
        final d when d <= 60 => Pill.tone(
          '$whatর মেয়াদ আর ${bn(d)} দিন',
          Tone.warn,
        ),
        _ => Pill('$what ${dmy(date)} পর্যন্ত'),
      };

  Widget _advances(Book b) {
    // What was taken from the pot is part of its story too.
    final lines = <(String, Widget)>[
      for (final a in b.advances)
        (
          a.date,
          _Line(
            title: '${a.refund ? '−' : '+'} ${tk(a.amount)}',
            detail: [
              dmy(a.date),
              a.refund ? 'ফেরত' : 'জমা',
              if (a.note.isNotEmpty) a.note,
            ].join(' · '),
            onDelete: b.canRemove(a)
                ? () => _drop('advances', a.id, 'মুছে ফেলা হয়েছে')
                : null,
          ),
        ),
      for (final p in b.payments)
        if (p.fromAdvance > 0)
          (
            p.date,
            _Line(
              title: '− ${tk(p.fromAdvance)}',
              detail:
                  '${dmy(p.date)} · ${p.month == openingMonth ? 'পূর্বের বকেয়া' : mLabel(p.month)} ভাড়ায়',
            ),
          ),
    ]..sort((x, y) => y.$1.compareTo(x.$1));
    final deposit = b.tenant.deposit;
    if (lines.isEmpty && deposit <= 0) {
      return const EmptyLine('জামানত বা অগ্রিম নেওয়া হয়নি।');
    }
    return RowList(
      rows: [
        for (final (_, w) in lines) w,
        if (deposit > 0)
          _Line(
            title: '+ ${tk(deposit)}',
            detail: '${mLabel(b.tenant.since)} · শুরুর জামানত',
          ),
      ],
    );
  }

  List<Widget> _details(Tenant t) {
    final facts = [
      ('মোবাইল', bn(t.phone)),
      ('অন্য মোবাইল', bn(t.altPhone)),
      ('উঠেছেন', t.moveInDate == null ? '' : dmy(t.moveInDate!)),
      (
        'ভাড়ার নিয়ম',
        t.advanceRent ? 'চলতি মাসেরটা ওই মাসে' : 'মাস শেষে পরের মাসে',
      ),
      ('এনআইডি', bn(t.nid)),
      ('পেশা', t.occupation),
      ('সদস্য', t.members == null ? '' : '${bn(t.members!)}জন'),
      ('স্থায়ী ঠিকানা', t.address),
      (
        'জরুরি যোগাযোগ',
        [
          t.emergencyName,
          bn(t.emergencyPhone),
        ].where((x) => x.isNotEmpty).join(' · '),
      ),
      ('নোট', t.note),
    ].where((f) => f.$2.isNotEmpty);
    final list = RowList(rows: [for (final (k, v) in facts) Fact(k, v)]);
    return [
      const SectionTitle('পরিচয়', first: true),
      // To copy a number or an address from.
      isDesktop ? SelectionArea(child: list) : list,
    ];
  }
}

class _Month extends StatelessWidget {
  final Book book;
  final RentRow row;

  const _Month(this.book, this.row);

  @override
  Widget build(BuildContext context) {
    final (text, icon, bg, fg) = statusLook(row.status);
    return LedgerRow(
      key: ValueKey('month_${row.month}'),
      leading: IconTile(icon, bg: bg, fg: fg),
      title: row.label,
      detail: row.status == RowStatus.part
          ? '${tk(row.paid)} দিয়েছেন, বাকি ${tk(row.left)}'
          : [
              if (row.rentDetail.isNotEmpty) row.rentDetail,
              if (row.charges.isNotEmpty)
                'ভাড়া + ${row.charges.map((c) => c.name).join(', ')}',
            ].join(' · '),
      value: tk(row.due > 0 ? row.due : row.paid),
      valueDetail: text,
      onTap: () => openMonthSheet(context, book.id, row.month),
    );
  }
}

class _Line extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String detail;
  final String? value;
  final VoidCallback? onDelete;

  const _Line({
    this.icon,
    required this.title,
    this.detail = '',
    this.value,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) => LedgerRow(
    leading: icon == null ? null : IconTile(icon!),
    title: title,
    detail: detail,
    value: value,
    trailing: onDelete == null
        ? null
        : IconTap(
            LucideIcons.trash2,
            label: 'মুছুন',
            color: AppColors.ink3,
            onTap: onDelete,
          ),
  );
}
