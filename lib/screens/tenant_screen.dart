import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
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
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'document_screen.dart';
import 'tenant_form.dart';
import 'tenants_screen.dart';

/// Everything about one tenant.
class TenantScreen extends StatefulWidget {
  final String tenantId;

  const TenantScreen({super.key, required this.tenantId});

  @override
  State<TenantScreen> createState() => _TenantScreenState();
}

class _TenantScreenState extends State<TenantScreen> {
  static const _firstRows = 12;
  bool _allRows = false;

  Future<void> _delete(Store s, Tenant t) async {
    final nav = Navigator.of(context);
    if (await deleteTenants(context, {t.id})) nav.pop();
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
      return const SubPage(
        title: 'ভাড়াটিয়া',
        children: [EmptyCard('এই ভাড়াটিয়া আর নেই')],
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
    return SubPage(
      title: t.name,
      subtitle: flatOf(s, t),
      action: IconTap(
        LucideIcons.pencil,
        key: const ValueKey('edit_tenant'),
        label: 'এডিট করুন',
        onTap: () => openPage(context, TenantForm(edit: t)),
      ),
      children: [
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TenantAvatar(t, size: 56),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Figure(
                      due > 0 ? 'মোট বাকি' : 'মাসিক ভাড়া',
                      tk(due > 0 ? due : b.rentFor(cur)),
                      size: AppText.pageTitle,
                      color: due > 0 ? AppColors.red : AppColors.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Pill.tone(now.text, switch (now.months) {
                    0 => Tone.ok,
                    1 => Tone.warn,
                    _ => Tone.bad,
                  }),
                  if (!t.active) Pill('${dmy(t.leftDate!)} চলে গেছেন'),
                  if (due > 0) Pill('ভাড়া ${tk(b.rentFor(cur))}'),
                  Pill('অগ্রিম ${tk(b.credit)}'),
                  if (t.leaseEnd case final end? when t.active)
                    _expiry('চুক্তি', end, s.today),
                ],
              ),
              if (payable != null) ...[
                const SizedBox(height: 16),
                AppButton(
                  due > 0 ? 'ভাড়া আদায়' : 'আগাম ভাড়া নিন',
                  key: const ValueKey('pay'),
                  icon: LucideIcons.banknote,
                  onTap: () => openPaySheet(context, b.id),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final (i, (icon, text, onTap)) in [
                    (
                      LucideIcons.phone,
                      'কল',
                      t.phone.isEmpty ? null : () => call(context, t.phone),
                    ),
                    (
                      LucideIcons.send,
                      'মেসেজ',
                      () => openMessageSheet(
                        context,
                        b.id,
                        b.owed(cur).firstOrNull?.month ?? b.lastMonth(cur),
                      ),
                    ),
                    (
                      LucideIcons.fileText,
                      'PDF',
                      () => sharePdf(
                        context,
                        'khatian.pdf',
                        () => statementPdf([
                          (book: b, building: s.property(t.propertyId)?.name),
                        ], s.today),
                      ),
                    ),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _Quick(icon, text, onTap)),
                  ],
                ],
              ),
            ],
          ),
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
        const SectionTitle('খতিয়ান', count: 'মাস ধরে'),
        if (rows.isEmpty)
          EmptyCard('${mLabel(t.since)} থেকে হিসাব শুরু হবে')
        else
          RowsCard(
            rows: [
              for (final r in _allRows ? rows : rows.take(_firstRows))
                _Month(b, r),
              if (!_allRows && rows.length > _firstRows)
                Center(
                  child: LinkText(
                    'আগের আরও ${bn(rows.length - _firstRows)} মাস',
                    onTap: () => setState(() => _allRows = true),
                  ),
                ),
            ],
          ),
        SectionTitle(
          'অগ্রিম',
          count: 'হাতে ${tk(b.credit)}',
          trailing: Row(
            children: [
              if (b.credit > 0)
                LinkText(
                  'ফেরত',
                  key: const ValueKey('refund_advance'),
                  onTap: () => openAdvanceSheet(context, b.id, refund: true),
                ),
              const SizedBox(width: 8),
              LinkText(
                '+ যোগ',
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
            '+ যোগ',
            key: const ValueKey('add_charge'),
            onTap: () => openChargeSheet(context, b.id),
          ),
        ),
        if (b.charges.isEmpty)
          const EmptyCard('বিদ্যুৎ, পানি বা সার্ভিস চার্জ থাকলে যোগ করুন')
        else
          RowsCard(
            rows: [
              for (final c in b.charges)
                Tap(
                  onTap: () => openChargeSheet(context, b.id, edit: c),
                  child: _Line(
                    icon: chargeIcon(c.info),
                    title: c.info.name,
                    detail: c.since == null ? '' : '${mLabel(c.since!)} থেকে',
                    value: chargePrice(c.info),
                  ),
                ),
            ],
          ),
        SectionTitle(
          'ভাড়ার ইতিহাস',
          trailing: LinkText(
            'ভাড়া বদলান',
            key: const ValueKey('change_rent'),
            onTap: () => openRentChangeSheet(context, b.id),
          ),
        ),
        RowsCard(
          rows: [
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
            _Line(title: '${mLabel(t.since)} থেকে', value: tk(t.rent)),
          ],
        ),
        SectionTitle(
          'নথি',
          count: b.documents.isEmpty ? null : '${bn(b.documents.length)}টি',
          trailing: LinkText(
            '+ যোগ',
            key: const ValueKey('add_document'),
            onTap: () => openDocumentSheet(context, b.id),
          ),
        ),
        if (b.documents.isEmpty)
          const EmptyCard('এনআইডি, চুক্তিপত্র আর অন্যান্য কাগজের ছবি রাখুন')
        else
          RowsCard(
            rows: [
              for (final d in b.documents)
                Tap(
                  onTap: () => openPage(context, DocumentScreen(d)),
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
            ],
          ),
        ..._details(t),
        const SizedBox(height: 24),
        if (t.active)
          AppButton(
            'চলে গেছেন',
            key: const ValueKey('move_out'),
            icon: LucideIcons.logOut,
            kind: ButtonKind.outline,
            onTap: () => openMoveOutSheet(context, b.id),
          )
        else
          AppButton(
            'ফিরিয়ে আনুন',
            key: const ValueKey('bring_back'),
            icon: LucideIcons.undo2,
            kind: ButtonKind.outline,
            onTap: () => bringBack(context, b.id),
          ),
        const SizedBox(height: 8),
        AppButton(
          'ভাড়াটিয়া মুছুন',
          kind: ButtonKind.danger,
          onTap: () => _delete(s, t),
        ),
      ],
    );
  }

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
      return const EmptyCard('জামানত বা অগ্রিম নেওয়া হয়নি');
    }
    return RowsCard(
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
    return [
      const SectionTitle('পরিচয়'),
      RowsCard(rows: [for (final (k, v) in facts) Fact(k, v)]),
    ];
  }
}

/// Makes a PDF and opens the phone's share sheet.
Future<void> sharePdf(
  BuildContext context,
  String name,
  Future<Uint8List> Function() make,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Printing.sharePdf(bytes: await make(), filename: name);
  } catch (e) {
    debugPrint('pdf: $e');
    showToast(messenger, 'PDF তৈরি করা যায়নি');
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  const _Quick(this.icon, this.text, this.onTap);

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    child: Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.paper2,
          borderRadius: BorderRadius.circular(AppRadius.tile),
        ),
        child: Column(
          children: [
            Icon(icon, size: AppIcon.s18, color: AppColors.green),
            const SizedBox(height: 4),
            Txt(text, size: AppText.meta2, maxLines: 1),
          ],
        ),
      ),
    ),
  );
}

class _Month extends StatelessWidget {
  final Book book;
  final RentRow row;

  const _Month(this.book, this.row);

  @override
  Widget build(BuildContext context) => Tap(
    key: ValueKey('month_${row.month}'),
    onTap: () => openMonthSheet(context, book.id, row.month),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt.b(row.label),
                Txt.sub(
                  row.status == RowStatus.part
                      ? '${tk(row.paid)} দিয়েছেন, বাকি ${tk(row.left)}'
                      : [
                          if (row.rentDetail.isNotEmpty) row.rentDetail,
                          if (row.charges.isNotEmpty)
                            'ভাড়া + ${row.charges.map((c) => c.name).join(', ')}',
                        ].join(' · '),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Txt.b(tk(row.due > 0 ? row.due : row.paid)),
              const SizedBox(height: 4),
              StatusPill(row.status),
            ],
          ),
        ],
      ),
    ),
  );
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
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 54),
    padding: EdgeInsets.fromLTRB(16, 8, onDelete == null ? 16 : 4, 8),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: AppIcon.s18, color: AppColors.green),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(title, weight: FontWeight.w700),
              if (detail.isNotEmpty) Txt.sub(detail, height: 1.35),
            ],
          ),
        ),
        if (value != null) ...[
          const SizedBox(width: 8),
          Txt(value!, size: AppText.label2),
        ],
        if (onDelete != null)
          IconTap(
            LucideIcons.trash2,
            label: 'মুছুন',
            color: AppColors.ink3,
            onTap: onDelete,
          ),
      ],
    ),
  );
}
