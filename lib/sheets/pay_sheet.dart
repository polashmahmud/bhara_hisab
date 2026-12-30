import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'message_sheet.dart';

/// Takes rent for [month], or for the month next in line.
Future<void> openPaySheet(
  BuildContext context,
  String tenantId, {
  String? month,
}) async {
  final s = context.read<Store>();
  final b = s.book(tenantId);
  final m = month ?? b?.payMonth(monthOf(s.today));
  if (b == null || m == null) return;
  await showAppSheet<void>(context, (_) => _PayForm(b, m));
}

class _PayForm extends StatefulWidget {
  final Book book;
  final String month;

  const _PayForm(this.book, this.month);

  @override
  State<_PayForm> createState() => _PayFormState();
}

class _PayFormState extends State<_PayForm> {
  late final _store = context.read<Store>();
  late final Book _b = widget.book;
  late final _owed = _b.owed(monthOf(_store.today));
  late String _month = widget.month;
  final _amount = TextEditingController();
  final _fromAdvance = TextEditingController();
  final _note = TextEditingController();
  late String _date = _store.today;
  String _via = payVias.first;
  bool _useAdvance = false;

  /// Every month owed in one go, each to its own month.
  bool _all = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fill();
  }

  void _fill() {
    final left = _b.row(_month).left;
    _amount.text = left > 0 ? editNum(left, decimals: 2) : '';
  }

  @override
  void dispose() {
    _amount.dispose();
    _fromAdvance.dispose();
    _note.dispose();
    super.dispose();
  }

  void _go(String month) => setState(() {
    _month = month;
    _useAdvance = false;
    _error = null;
    _fill();
  });

  /// Months are stepped through as they come, after what was owed before.
  String? _step(int by) {
    final t = _b.tenant;
    if (_month == openingMonth) return by > 0 ? t.since : null;
    final next = addMonth(_month, by);
    if (next.compareTo(t.since) < 0) {
      return t.openingDue > 0 ? openingMonth : null;
    }
    final cur = monthOf(_store.today);
    final last = t.active ? addMonth(cur, 12) : _b.lastMonth(cur);
    return next.compareTo(last) > 0 ? null : next;
  }

  List<Payment> _payments() {
    if (_all) {
      return [for (final r in _owed) _payment(r.month, r.left, 0)];
    }
    final amount = parseNum(_amount.text) ?? 0;
    return [
      _payment(
        _month,
        amount,
        _useAdvance ? parseNum(_fromAdvance.text) ?? 0 : 0,
      ),
    ];
  }

  Payment _payment(String month, double amount, double fromAdvance) => Payment(
    id: Store.newId(),
    tenantId: _b.id,
    month: month,
    date: _date,
    amount: amount,
    fromAdvance: fromAdvance,
    via: amount > 0 && fromAdvance == amount ? viaAdvance : _via,
    note: _note.text,
  );

  Future<void> _save() async {
    final all = _payments();
    final error = _all
        ? null
        : _b.checkPayment(_month, all.single.amount, all.single.fromAdvance);
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final undo = await _store.savePayments(all);
    final total = all.fold<double>(0, (a, p) => a + p.amount);
    nav.pop();
    showToast(
      messenger,
      '${_b.tenant.name}: ${tk(total)} আদায় হয়েছে',
      undo: undo,
      action: _b.tenant.phone.isEmpty || _all
          ? null
          : (
              'রসিদ পাঠান',
              () => openMessageSheet(nav.context, _b.id, all.single.month),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _b.row(_month);
    final credit = _b.credit;
    final back = _step(-1);
    final next = _step(1);
    final cur = monthOf(_store.today);
    final early =
        !r.opening && _month.compareTo(_b.collectMonth(cur)) > 0 && r.left > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHead(
          'ভাড়া আদায়',
          '${_b.tenant.name} · ${flatOf(_store, _b.tenant)}',
        ),
        if (!_all)
          RowsCard(
            rows: [
              MonthRow(
                early ? '${r.label} (আগাম)' : r.label,
                onBack: back == null ? null : () => _go(back),
                onNext: next == null ? null : () => _go(next),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Figure(
                        'বাকি',
                        tk(r.left),
                        size: AppText.display,
                        color: r.left > 0 ? AppColors.red : AppColors.green,
                      ),
                    ),
                    Expanded(child: Figure('মোট প্রাপ্য', tk(r.due))),
                    Expanded(child: Figure('হাতে অগ্রিম', tk(credit))),
                  ],
                ),
              ),
            ],
          ),
        if (_owed.length > 1) ...[
          const SizedBox(height: 8),
          AppCard(
            child: SwitchRow(
              'সব বাকি একসাথে · ${tk(_b.due(cur))}',
              key: const ValueKey('pay_all'),
              detail: 'প্রতি মাসের টাকা সেই মাসের ঘরে বসবে',
              on: _all,
              onChanged: (v) => setState(() {
                _all = v;
                _error = null;
              }),
            ),
          ),
        ],
        const SizedBox(height: 12),
        RowsCard(
          rows: [
            if (!_all)
              FieldRow(
                'কত নিলেন',
                _amount,
                key: const ValueKey('pay_amount'),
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
            if (!_all && credit > 0) ...[
              SwitchRow(
                'অগ্রিম থেকে কাটুন',
                key: const ValueKey('use_advance'),
                on: _useAdvance,
                onChanged: (v) => setState(() {
                  _useAdvance = v;
                  final want = parseNum(_amount.text) ?? 0;
                  _fromAdvance.text = editNum(
                    want < credit ? want : credit,
                    decimals: 2,
                  );
                }),
              ),
              if (_useAdvance)
                FieldRow(
                  'অগ্রিম থেকে',
                  _fromAdvance,
                  key: const ValueKey('pay_advance'),
                  number: true,
                  suffix: 'টাকা',
                ),
            ],
          ],
        ),
        const FieldTitle('কীভাবে দিলেন'),
        ChipLine(
          children: [
            for (final v in payVias)
              AppChip(v, on: _via == v, onTap: () => setState(() => _via = v)),
          ],
        ),
        FormError(_error),
        AppButton('আদায় রাখুন', key: const ValueKey('pay_save'), onTap: _save),
      ],
    );
  }
}
