import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'message_sheet.dart';
import 'pay_sheet.dart';
import 'reading_sheet.dart';

/// One month in full: what it was made of and each payment towards it.
Future<void> openMonthSheet(
  BuildContext context,
  String tenantId,
  String month,
) => showAppSheet<void>(context, (_) => _MonthDetail(tenantId, month));

class _MonthDetail extends StatelessWidget {
  final String tenantId;
  final String month;

  const _MonthDetail(this.tenantId, this.month);

  Future<void> _delete(BuildContext context, Payment p) async {
    final s = context.read<Store>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final undo = await s.delete('payments', p.id);
    nav.pop();
    showToast(messenger, '${tk(p.amount)} আদায় মুছে ফেলা হয়েছে', undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final b = s.book(tenantId);
    if (b == null) return const Txt('ভাড়াটিয়া আর নেই');
    final r = b.row(month);
    final pays = b.payments.where((p) => p.month == month).toList();
    final note = b.tenant.openingDueNote;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHead(r.label, '${b.tenant.name} · ${b.tenant.unit}'),
        RowsCard(
          rows: [
            if (r.opening && note.isNotEmpty) Fact('কোন সময়ের', note),
            if (!r.opening && r.due > 0)
              Fact(
                r.rentDetail.isEmpty ? 'ভাড়া' : 'ভাড়া (${r.rentDetail})',
                tk(r.rent),
              ),
            for (final c in r.charges)
              Fact(
                c.name,
                c.detail.isEmpty
                    ? tk(c.amount)
                    : '${tk(c.amount)}\n${c.detail}',
              ),
            Fact('মোট প্রাপ্য', tk(r.due), bold: true),
            Fact('আদায়', tk(r.paid)),
            Fact(
              'বাকি',
              r.left > 0 ? tk(r.left) : 'নেই',
              bold: true,
              color: r.left > 0 ? AppColors.red : AppColors.green,
            ),
          ],
        ),
        for (final c in b.charges)
          if (c.info.metered &&
              !r.opening &&
              r.due > 0 &&
              (c.since == null || c.since!.compareTo(month) <= 0))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AppButton(
                b.readingOf(c.id, month) == null
                    ? '${c.info.name} রিডিং দিন'
                    : '${c.info.name} রিডিং বদলান',
                kind: ButtonKind.outline,
                icon: LucideIcons.gauge,
                onTap: () => openReadingSheet(context, b.id, c, month),
              ),
            ),
        if (pays.isNotEmpty) ...[
          const FieldTitle('যা দিয়েছেন'),
          RowsCard(
            rows: [
              for (final p in pays)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt.b(tk(p.amount)),
                            Txt.sub(
                              [
                                dmy(p.date),
                                p.via,
                                if (p.fromAdvance > 0 && p.cash > 0)
                                  'অগ্রিম থেকে ${tk(p.fromAdvance)}',
                                if (p.note.isNotEmpty) p.note,
                              ].join(' · '),
                              height: 1.35,
                            ),
                          ],
                        ),
                      ),
                      IconTap(
                        LucideIcons.trash2,
                        label: 'আদায় মুছুন',
                        color: AppColors.ink3,
                        onTap: () => _delete(context, p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (r.left > 0) ...[
          AppButton(
            'ভাড়া আদায়',
            icon: LucideIcons.banknote,
            onTap: () {
              final nav = Navigator.of(context)..pop();
              openPaySheet(nav.context, b.id, month: month);
            },
          ),
          const SizedBox(height: 8),
        ],
        if (r.due > 0)
          AppButton(
            r.paid > 0 ? 'রসিদ পাঠান' : 'বিল পাঠান',
            icon: LucideIcons.send,
            kind: ButtonKind.outline,
            onTap: () => openMessageSheet(context, b.id, month),
          ),
      ],
    );
  }
}
