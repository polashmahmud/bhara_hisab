import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// A new rent from a month on; the months before keep theirs.
Future<void> openRentChangeSheet(BuildContext context, String tenantId) async {
  final b = context.read<Store>().book(tenantId);
  if (b == null) return;
  await showAppSheet<void>(context, (_) => _RentChangeForm(b));
}

class _RentChangeForm extends StatefulWidget {
  final Book book;

  const _RentChangeForm(this.book);

  @override
  State<_RentChangeForm> createState() => _RentChangeFormState();
}

class _RentChangeFormState extends State<_RentChangeForm> {
  late final _store = context.read<Store>();
  late String _month = _first(addMonth(monthOf(_store.today), 1));
  final _amount = TextEditingController();
  String? _error;

  /// The starting month's rent is the tenant's own.
  String _first(String m) {
    final after = addMonth(widget.book.tenant.since, 1);
    return m.compareTo(after) < 0 ? after : m;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseNum(_amount.text) ?? 0;
    final error = amount <= 0 ? 'নতুন ভাড়া লিখুন' : null;
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final same = widget.book.changes
        .where((c) => c.month == _month)
        .firstOrNull;
    await _store.saveRentChange(
      RentChange(
        id: same?.id ?? Store.newId(),
        tenantId: widget.book.id,
        month: _month,
        amount: amount,
      ),
    );
    nav.pop();
    showToast(messenger, '${mLabel(_month)} থেকে ভাড়া ${tk(amount)}');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHead(
        'ভাড়া বদলান',
        'এখন ${tk(widget.book.rentFor(monthOf(_store.today)))}। আগের মাসগুলো আগের ভাড়াতেই থাকবে।',
      ),
      RowsCard(
        rows: [
          FieldRow(
            'নতুন ভাড়া',
            _amount,
            key: const ValueKey('change_amount'),
            number: true,
            bold: true,
            hint: '০',
            suffix: 'টাকা',
          ),
          MonthRow(
            '${mLabel(_month)} থেকে',
            onBack: _first(addMonth(_month, -1)) == _month
                ? null
                : () => setState(() => _month = addMonth(_month, -1)),
            onNext: () => setState(() => _month = addMonth(_month, 1)),
          ),
        ],
      ),
      FormError(_error),
      AppButton(
        'নতুন ভাড়া রাখুন',
        key: const ValueKey('change_save'),
        onTap: _save,
      ),
    ],
  );
}
