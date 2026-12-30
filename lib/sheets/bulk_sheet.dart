import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// Collects everything owed from several tenants. True when done.
Future<bool> openBulkSheet(BuildContext context, {Set<String>? only}) async =>
    await showAppSheet<bool>(context, (_) => _BulkForm(only)) ?? false;

class _BulkForm extends StatefulWidget {
  final Set<String>? only;

  const _BulkForm(this.only);

  @override
  State<_BulkForm> createState() => _BulkFormState();
}

class _BulkFormState extends State<_BulkForm> {
  late final _store = context.read<Store>();
  late final _cur = monthOf(_store.today);
  late final List<Book> _owing = [
    for (final b in _store.books)
      if ((widget.only?.contains(b.id) ?? b.tenant.active) && b.due(_cur) > 0)
        b,
  ];
  late final _on = {for (final b in _owing) b.id};
  String _via = payVias.first;

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final undo = await _store.savePayments([
      for (final b in _owing)
        if (_on.contains(b.id))
          for (final r in b.owed(_cur))
            Payment(
              id: Store.newId(),
              tenantId: b.id,
              month: r.month,
              date: _store.today,
              amount: r.left,
              via: _via,
            ),
    ]);
    nav.pop(true);
    showToast(
      messenger,
      '${bn(_on.length)}জনের ভাড়া আদায় হয়েছে',
      undo: undo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _owing
        .where((b) => _on.contains(b.id))
        .fold<double>(0, (a, b) => a + b.due(_cur));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHead(
          'একসাথে আদায়',
          'যারা পুরো টাকা দিয়েছেন তাঁদের বেছে রাখুন। আগের বকেয়াও শোধ হবে।',
        ),
        if (_owing.isEmpty)
          const EmptyCard('কারও কিছু বাকি নেই')
        else ...[
          RowsCard(
            rows: [
              for (final b in _owing)
                Tap(
                  key: ValueKey('bulk_${b.id}'),
                  onTap: () => setState(
                    () => _on.contains(b.id) ? _on.remove(b.id) : _on.add(b.id),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(
                          _on.contains(b.id)
                              ? LucideIcons.squareCheckBig
                              : LucideIcons.square,
                          size: AppIcon.s20,
                          color: AppColors.green,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Txt.b(b.tenant.name, maxLines: 1),
                              Txt.sub(
                                '${b.tenant.unit} · ${b.owed(_cur).map((r) => r.opening ? 'আগের' : mShort(r.month)).join(', ')}',
                                maxLines: 1,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Txt.b(tk(b.due(_cur)), color: AppColors.red),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const FieldTitle('কীভাবে দিলেন'),
          ChipLine(
            children: [
              for (final v in payVias)
                AppChip(
                  v,
                  on: _via == v,
                  onTap: () => setState(() => _via = v),
                ),
            ],
          ),
          const SizedBox(height: 20),
          AppButton(
            '${tk(total)} আদায় রাখুন',
            key: const ValueKey('bulk_save'),
            onTap: _on.isEmpty ? null : _save,
          ),
        ],
      ],
    );
  }
}
