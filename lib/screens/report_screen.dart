import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../services/rent_pdf.dart';
import '../sheets/month_sheet.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/hero_card.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'document_screen.dart';
import 'home_shell.dart';

/// A year of rent: the total, each month, each building, each tenant.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String _year = curMonth().substring(0, 4);

  /// The bar being looked at; null for the latest.
  String? _month;

  void _go(String year) => setState(() {
    _year = year;
    _month = null;
  });

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    if (s.books.isEmpty) {
      return PageList(
        children: const [
          TabTitle('রিপোর্ট', 'বছরে কত উঠল, কার কত বাকি।'),
          Empty(
            title: 'এখনো কিছু দেখানোর নেই',
            detail: 'ভাড়াটিয়া যোগ করলে এখানে পুরো বছরের হিসাব দেখা যাবে।',
          ),
        ],
      );
    }
    final cur = monthOf(s.today);
    final years = {
      cur.substring(0, 4),
      for (final b in s.books) ...[
        for (final r in b.ledger(cur))
          if (!r.opening) r.month.substring(0, 4),
        for (final p in b.payments) p.date.substring(0, 4),
      ],
    }.toList()..sort();
    final at = years.indexOf(_year);

    // Each tenant's months of this year, by month number.
    final byBook = {
      for (final b in s.books)
        b: {
          for (final r in [...b.ledger(cur), ...b.ahead(cur)])
            if (r.month.startsWith(_year)) r.month: r,
        },
    }..removeWhere((_, rows) => rows.isEmpty);
    final months = [
      for (var i = 1; i <= 12; i++) '$_year-${i.toString().padLeft(2, '0')}',
    ];
    double sum(Iterable<RentRow> rows, double Function(RentRow r) f) =>
        rows.fold(0, (a, r) => a + f(r));
    final all = byBook.values.expand((m) => m.values);
    final due = sum(all, (r) => r.due);
    final left = sum(all, (r) => r.left);
    final paid = sum(all, (r) => r.paid);
    final cash = s.books.fold<double>(0, (a, b) => a + b.cashIn(_year));
    final credit = s.active.fold<double>(0, (a, b) => a + b.credit);
    final monthRows = [
      for (final m in months) (m, [for (final rows in byBook.values) ?rows[m]]),
    ].where((x) => x.$2.isNotEmpty).toList();

    final groups = <Property?, double>{};
    for (final MapEntry(key: b, value: rows) in byBook.entries) {
      final p = s.property(b.tenant.propertyId);
      groups[p] = (groups[p] ?? 0) + sum(rows.values, (r) => r.paid);
    }

    final yearRow = MonthRow(
      '${bn(_year)} সাল',
      onBack: at <= 0 ? null : () => _go(years[at - 1]),
      onNext: at < 0 || at >= years.length - 1
          ? null
          : () => _go(years[at + 1]),
    );
    final total = HeroCard(
      label: 'এ বছরের ভাড়া আদায়',
      amount: paid,
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Figure('প্রাপ্য', tk(due))),
            const SizedBox(width: 8),
            Expanded(
              child: Figure(
                'বাকি',
                tk(left),
                color: left > 0 ? AppColors.red : AppColors.ink,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Figure('হাতে অগ্রিম', tk(credit))),
          ],
        ),
        const SizedBox(height: 12),
        Txt.sub(
          'হাতে এসেছে ${tk(cash)}: নগদ ভাড়া আর জমা অগ্রিম, শুরুর জামানত বাদে।',
          size: AppText.label,
          color: AppColors.ink2,
          height: 1.4,
        ),
      ],
    );
    final bars = _MonthBars(
      values: {for (final (m, rows) in monthRows) m: sum(rows, (r) => r.paid)},
      months: months,
      at: _month ?? (_year == cur.substring(0, 4) ? cur : months.last),
      onTap: (m) => setState(() => _month = m),
    );

    return PageList(
      width: 1080,
      children: [
        TabTitle(
          'রিপোর্ট',
          'বছরে কত উঠল, কার কত বাকি।',
          action: isDesktop ? SizedBox(width: 240, child: yearRow) : null,
        ),
        if (isDesktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: total),
              const SizedBox(width: 40),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionTitle('মাসে মাসে আদায়', first: true),
                    bars,
                  ],
                ),
              ),
            ],
          )
        else ...[
          yearRow,
          const SizedBox(height: 12),
          total,
          const SectionTitle('মাসে মাসে আদায়'),
          bars,
        ],
        const SectionTitle('মাস × ভাড়াটিয়া', count: 'ঘরে চাপলে বিস্তারিত'),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              isDesktop
                  ? _wideMatrix(context, byBook, months)
                  : _matrix(context, byBook, months),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final st in RowStatus.values) StatusPill(st)],
              ),
            ],
          ),
        ),
        if (groups.length > 1) ...[
          const SectionTitle('ভবন অনুযায়ী আদায়'),
          for (final MapEntry(key: p, value: v) in groups.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Txt(
                          p?.name ?? 'ভবন ছাড়া',
                          size: AppText.bodyLg,
                          maxLines: 1,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Txt.b(tk(v)),
                      if (paid > 0) ...[
                        const SizedBox(width: 8),
                        Txt.sub(pct(v / paid * 100), size: AppText.label),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  ProgressBar(
                    percent: paid > 0 ? v / paid * 100 : 0,
                    color: AppColors.green,
                  ),
                ],
              ),
            ),
        ],
        const SectionTitle('মাস ধরে', count: 'যে মাসের ভাড়া · PDF নিতে চাপুন'),
        RowList(
          rows: [
            for (final (m, rows) in monthRows.reversed)
              LedgerRow(
                title: mLabel(m),
                detail: sum(rows, (r) => r.left) > 0
                    ? 'বাকি ${tk(sum(rows, (r) => r.left))} · ${bn(rows.where((r) => r.left > 0).length)}জন'
                    : 'সবাই শোধ',
                value: tk(sum(rows, (r) => r.paid)),
                trailing: const Padding(
                  padding: EdgeInsets.only(left: 12),
                  child: Icon(
                    LucideIcons.fileText,
                    size: AppIcon.s18,
                    color: AppColors.ink3,
                  ),
                ),
                onTap: () => openPdf(
                  context,
                  'ভাড়া আদায় ${mLabel(m)}',
                  'bhara-$m.pdf',
                  () => monthPdf(_pages(s, s.books), m, s.today),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        AppButton(
          'সবার খতিয়ান PDF',
          icon: LucideIcons.fileText,
          kind: ButtonKind.soft,
          onTap: s.active.isEmpty
              ? null
              : () => openPdf(
                  context,
                  'সবার খতিয়ান',
                  'khatian-shobar.pdf',
                  () => statementPdf(_pages(s, s.active), s.today),
                ),
        ),
      ],
    );
  }

  List<PdfTenant> _pages(Store s, Iterable<Book> books) => [
    for (final b in books)
      (book: b, building: s.property(b.tenant.propertyId)?.name),
  ];

  Widget _matrix(
    BuildContext context,
    Map<Book, Map<String, RentRow>> byBook,
    List<String> months,
  ) {
    const head = 20.0;
    const line = 42.0;
    // The names stay in place while the months scroll past them.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: head),
                for (final b in byBook.keys)
                  SizedBox(
                    height: line,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt.b(b.tenant.unit, size: AppText.meta, maxLines: 1),
                        Txt.sub(b.tenant.name, size: AppText.meta, maxLines: 1),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              // A new year opens on its latest months.
              key: ValueKey(_year),
              scrollDirection: Axis.horizontal,
              reverse: int.parse(curMonth().substring(5)) > 6,
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final m in months)
                        SizedBox(
                          width: 36,
                          height: head,
                          child: Txt.sub(
                            mShort(m),
                            size: AppText.meta,
                            align: TextAlign.center,
                            maxLines: 1,
                          ),
                        ),
                    ],
                  ),
                  for (final MapEntry(key: b, value: rows) in byBook.entries)
                    Row(
                      children: [
                        for (final m in months) _cell(context, b, m, rows[m]),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Every month of the year at once, for a window.
  Widget _wideMatrix(
    BuildContext context,
    Map<Book, Map<String, RentRow>> byBook,
    List<String> months,
  ) {
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 180),
            for (final m in months)
              Expanded(
                child: Txt.sub(mShort(m), align: TextAlign.center, maxLines: 1),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (final MapEntry(key: b, value: rows) in byBook.entries)
          Row(
            children: [
              SizedBox(
                width: 180,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(b.tenant.name, maxLines: 1),
                    Txt.sub(b.tenant.unit, maxLines: 1),
                  ],
                ),
              ),
              for (final m in months)
                Expanded(child: _cell(context, b, m, rows[m])),
            ],
          ),
      ],
    );
  }

  Widget _cell(BuildContext context, Book b, String month, RentRow? r) {
    final (width, height) = isDesktop ? (null, 44.0) : (36.0, 42.0);
    if (r == null) return SizedBox(width: width, height: height);
    final (text, icon, bg, fg) = statusLook(r.status);
    final cell = Tap(
      onTap: () => openMonthSheet(context, b.id, month),
      label: '${b.tenant.name}, ${mLabel(month)}, $text',
      child: SizedBox(
        width: width,
        height: height,
        child: Center(
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: AppIcon.s14, color: fg),
          ),
        ),
      ),
    );
    return isDesktop
        ? Tooltip(
            message:
                '${mLabel(month)}: $text, ${tk(r.due > 0 ? r.due : r.paid)}',
            excludeFromSemantics: true,
            child: cell,
          )
        : cell;
  }
}

/// Rent received for each month of a year. The bar tapped shows its amount;
/// the list of months further down has them all.
class _MonthBars extends StatelessWidget {
  final Map<String, double> values;
  final List<String> months;
  final String at;
  final ValueChanged<String> onTap;

  const _MonthBars({
    required this.values,
    required this.months,
    required this.at,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const height = 120.0;
    final top = values.values.fold<double>(0, (a, v) => v > a ? v : a);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt.b(tk(values[at] ?? 0), size: AppText.display),
        Txt.sub(mLabel(at), size: AppText.label),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final m in months)
              Expanded(
                child: Tap(
                  key: ValueKey('bar_$m'),
                  label: '${mLabel(m)}, ${tk(values[m] ?? 0)}',
                  onTap: () => onTap(m),
                  child: ExcludeSemantics(
                    child: Column(
                      children: [
                        SizedBox(
                          height: height,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: isDesktop ? 20 : 14,
                              height: (values[m] ?? 0) > 0
                                  ? 6 + (height - 6) * values[m]! / top
                                  : 3,
                              decoration: BoxDecoration(
                                color: (values[m] ?? 0) <= 0
                                    ? AppColors.track
                                    : m == at
                                    ? AppColors.green
                                    : const Color(0xFFA39B95),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        MediaQuery.withNoTextScaling(
                          child: Txt.sub(
                            bn(int.parse(m.substring(5))),
                            color: m == at ? AppColors.green : AppColors.ink3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
