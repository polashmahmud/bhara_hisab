import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

Future<void> openMoveOutSheet(BuildContext context, String tenantId) async {
  final b = context.read<Store>().book(tenantId);
  if (b == null) return;
  await showAppSheet<void>(context, (_) => _MoveOutForm(b));
}

/// Lets a tenant who left live here again, unless the flat was let since.
Future<void> bringBack(BuildContext context, String tenantId) async {
  final s = context.read<Store>();
  final messenger = ScaffoldMessenger.of(context);
  final t = s.book(tenantId)?.tenant;
  if (t == null) return;
  final other = s.livingIn(t.propertyId, t.unit);
  if (other != null) {
    showToast(messenger, 'এই ফ্ল্যাটে এখন ${other.name} আছেন');
    return;
  }
  await s.saveTenant(t.withLeft(null));
  showToast(messenger, '${t.name} আবার ভাড়াটিয়া তালিকায়');
}

class _MoveOutForm extends StatefulWidget {
  final Book book;

  const _MoveOutForm(this.book);

  @override
  State<_MoveOutForm> createState() => _MoveOutFormState();
}

class _MoveOutFormState extends State<_MoveOutForm> {
  late final _store = context.read<Store>();
  late final Book _b = widget.book;
  final _refund = TextEditingController();
  late String _date = _store.today;
  String? _error;

  @override
  void dispose() {
    _refund.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final refund = parseNum(_refund.text) ?? 0;
    final error = monthOf(_date).compareTo(_b.tenant.since) < 0
        ? 'ভাড়া শুরু হয়েছে ${mLabel(_b.tenant.since)} থেকে, তার আগের তারিখ হবে না'
        : refund > _b.credit
        ? 'হাতে আছে ${tk(_b.credit)}, এর বেশি ফেরত দেওয়া যাবে না'
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final undo = await _store.moveOut(_b.tenant, _date, refund: refund);
    nav.pop();
    showToast(messenger, '${_b.tenant.name} চলে গেছেন', undo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final then = Book(
      _b.tenant.withLeft(_date),
      changes: _b.changes,
      charges: _b.charges,
      readings: _b.readings,
      payments: _b.payments,
    );
    final due = then.due(monthOf(_store.today));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHead(
          'চলে গেছেন',
          '${_b.tenant.name}-এর নামে আর ভাড়া উঠবে না। আগের হিসাব থেকে যাবে।',
        ),
        RowsCard(
          rows: [
            DateRow(
              'কবে গেছেন',
              dmy(_date),
              onTap: () async {
                final d = await pickDate(context, _date);
                if (d != null && mounted) setState(() => _date = d);
              },
            ),
            Fact(
              'বাকি থাকবে',
              tk(due),
              color: due > 0 ? AppColors.red : AppColors.ink,
              bold: true,
            ),
            Fact('হাতে অগ্রিম', tk(_b.credit), bold: true),
            if (_b.credit > 0)
              FieldRow(
                'ফেরত দিলেন',
                _refund,
                key: const ValueKey('refund'),
                number: true,
                hint: '০',
                suffix: 'টাকা',
              ),
          ],
        ),
        if (due > 0 && _b.credit > 0)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Txt.sub(
              'বকেয়া অগ্রিম থেকে কাটতে চাইলে আগে «ভাড়া আদায়» থেকে কেটে নিন।',
              height: 1.4,
            ),
          ),
        FormError(_error),
        AppButton(
          'চলে গেছেন',
          key: const ValueKey('move_out_save'),
          icon: LucideIcons.logOut,
          onTap: _save,
        ),
      ],
    );
  }
}
