import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// Puts money into a tenant's advance pot, or gives some back.
Future<void> openAdvanceSheet(
  BuildContext context,
  String tenantId, {
  bool refund = false,
}) async {
  final b = context.read<Store>().book(tenantId);
  if (b == null) return;
  await showAppSheet<void>(context, (_) => _AdvanceForm(b, refund));
}

class _AdvanceForm extends StatefulWidget {
  final Book book;
  final bool refund;

  const _AdvanceForm(this.book, this.refund);

  @override
  State<_AdvanceForm> createState() => _AdvanceFormState();
}

class _AdvanceFormState extends State<_AdvanceForm> {
  late final _store = context.read<Store>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late String _date = _store.today;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseNum(_amount.text) ?? 0;
    final credit = widget.book.credit;
    final error = amount <= 0
        ? 'কত টাকা লিখুন'
        : widget.refund && amount > credit
        ? 'হাতে আছে ${tk(credit)}, এর বেশি ফেরত দেওয়া যাবে না'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await _store.saveAdvance(
      Advance(
        id: Store.newId(),
        tenantId: widget.book.id,
        refund: widget.refund,
        date: _date,
        amount: amount,
        note: _note.text,
      ),
    );
    nav.pop();
    showToast(
      messenger,
      widget.refund
          ? '${tk(amount)} ফেরত লেখা হয়েছে'
          : '${tk(amount)} অগ্রিম জমা হয়েছে',
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHead(
        widget.refund ? 'অগ্রিম ফেরত' : 'অগ্রিম যোগ',
        '${widget.book.tenant.name} · হাতে আছে ${tk(widget.book.credit)}',
      ),
      RowsCard(
        rows: [
          FieldRow(
            'কত টাকা',
            _amount,
            key: const ValueKey('advance_amount'),
            number: true,
            bold: true,
            hint: '০',
            suffix: 'টাকা',
          ),
          DateRow(
            'তারিখ',
            dayLabel(_date, _store.today),
            onTap: () async {
              final d = await pickDate(context, _date);
              if (d != null && mounted) setState(() => _date = d);
            },
          ),
          FieldRow('নোট', _note, hint: 'ঐচ্ছিক'),
        ],
      ),
      FormError(_error),
      AppButton(
        widget.refund ? 'ফেরত রাখুন' : 'অগ্রিম রাখুন',
        key: const ValueKey('advance_save'),
        onTap: _save,
      ),
    ],
  );
}
