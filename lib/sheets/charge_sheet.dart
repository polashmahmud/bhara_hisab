import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../util/fmt.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// A charge on one tenant's rent.
Future<void> openChargeSheet(
  BuildContext context,
  String tenantId, {
  Charge? edit,
}) => showAppSheet<void>(
  context,
  (_) => _ChargeForm(
    tenantId: tenantId,
    id: edit?.id,
    info: edit?.info,
    since: edit?.since,
  ),
);

/// A charge kept ready for new tenants.
Future<void> openTemplateSheet(BuildContext context, {ChargeTemplate? edit}) =>
    showAppSheet<void>(
      context,
      (_) => _ChargeForm(id: edit?.id, info: edit?.info),
    );

class _ChargeForm extends StatefulWidget {
  /// Null for a template.
  final String? tenantId;
  final String? id;
  final ChargeInfo? info;
  final String? since;

  const _ChargeForm({this.tenantId, this.id, this.info, this.since});

  @override
  State<_ChargeForm> createState() => _ChargeFormState();
}

class _ChargeFormState extends State<_ChargeForm> {
  static const _names = [
    'বিদ্যুৎ',
    'পানি',
    'গ্যাস',
    'সার্ভিস চার্জ',
    'পার্কিং',
  ];

  late final _store = context.read<Store>();
  late final _name = TextEditingController(text: widget.info?.name);
  late final _unit = TextEditingController(text: widget.info?.unit ?? 'ইউনিট');
  late final _price = TextEditingController();
  late bool _metered = widget.info?.metered ?? false;
  late String _since =
      widget.since ??
      _store.book(widget.tenantId ?? '')?.tenant.since ??
      monthOf(_store.today);
  String? _error;

  bool get _isNew => widget.id == null;
  bool get _template => widget.tenantId == null;

  @override
  void initState() {
    super.initState();
    if (widget.info case final c?) {
      _price.text = editNum(c.metered ? c.rate : c.amount, decimals: 2);
    }
    // A charge added later usually starts now, not years back.
    if (_isNew) {
      final cur = monthOf(_store.today);
      if (_since.compareTo(cur) < 0) _since = cur;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _price.dispose();
    super.dispose();
  }

  void _use(ChargeInfo c) => setState(() {
    _name.text = c.name;
    _metered = c.metered;
    _unit.text = c.unit;
    _price.text = editNum(c.metered ? c.rate : c.amount, decimals: 2);
  });

  Future<void> _save() async {
    final price = parseNum(_price.text) ?? 0;
    final error = _name.text.trim().isEmpty
        ? 'চার্জের নাম লিখুন'
        : price <= 0
        ? (_metered ? 'প্রতি এককের দাম লিখুন' : 'মাসে কত টাকা লিখুন')
        : null;
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final info = ChargeInfo(
      name: _name.text.trim(),
      metered: _metered,
      amount: _metered ? 0 : price,
      rate: _metered ? price : 0,
      unit: _unit.text.trim().isEmpty ? 'ইউনিট' : _unit.text.trim(),
    );
    final id = widget.id ?? Store.newId();
    await (_template
        ? _store.saveTemplate(ChargeTemplate(id: id, info: info))
        : _store.saveCharge(
            Charge(
              id: id,
              tenantId: widget.tenantId!,
              info: info,
              since: _since,
            ),
          ));
    nav.pop();
    showToast(messenger, '${info.name} রাখা হয়েছে');
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    if (!_template) {
      final ok = await confirm(
        context,
        title: '${widget.info!.name} মুছবেন?',
        detail: 'আগের মাসগুলোর হিসাব থেকেও এই চার্জ আর তার রিডিং উঠে যাবে।',
        action: 'মুছুন',
        danger: true,
      );
      if (!ok) return;
    }
    final undo = _template
        ? await _store.delete('charge_templates', widget.id!)
        : await _store.deleteCharge(widget.id!);
    nav.pop();
    showToast(messenger, '${widget.info!.name} মুছে ফেলা হয়েছে', undo: undo);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHead(
        _template
            ? (_isNew ? 'নতুন টেমপ্লেট' : 'টেমপ্লেট এডিট')
            : (_isNew ? 'নতুন চার্জ' : 'চার্জ এডিট'),
        _template
            ? 'একবার লিখে রাখলে নতুন ভাড়াটিয়ার সময় শুধু টিক দিলেই হবে।'
            : 'ভাড়ার সাথে প্রতি মাসে যা যোগ হবে।',
      ),
      if (_isNew) ...[
        ChipLine(
          children: [
            if (!_template)
              for (final t in _store.templates)
                AppChip(
                  '${t.info.name} · ${chargePrice(t.info)}',
                  onTap: () => _use(t.info),
                ),
            for (final n in _names)
              AppChip(
                n,
                on: _name.text == n,
                onTap: () => setState(() => _name.text = n),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
      RowsCard(
        rows: [
          FieldRow(
            'নাম',
            _name,
            key: const ValueKey('charge_name'),
            hint: 'যেমন: পানি',
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AppChip(
                  'মাসে নির্দিষ্ট টাকা',
                  on: !_metered,
                  onTap: () => setState(() => _metered = false),
                ),
                AppChip(
                  'মিটার দেখে',
                  key: const ValueKey('charge_metered'),
                  on: _metered,
                  onTap: () => setState(() => _metered = true),
                ),
              ],
            ),
          ),
          FieldRow(
            _metered ? 'এককের দাম' : 'মাসে কত',
            _price,
            key: const ValueKey('charge_price'),
            number: true,
            bold: true,
            hint: '০',
            suffix: 'টাকা',
          ),
          if (_metered) FieldRow('একক', _unit, hint: 'ইউনিট'),
          if (!_template)
            MonthRow(
              '${mLabel(_since)} থেকে',
              onBack: () => setState(() => _since = addMonth(_since, -1)),
              onNext: () => setState(() => _since = addMonth(_since, 1)),
            ),
        ],
      ),
      if (!_isNew && !_template)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Txt.sub(
            'দাম বদলালে আগের মাসের হিসাবও বদলাবে। সামনে থেকে নতুন দাম চাইলে নতুন চার্জ যোগ করুন।',
            height: 1.4,
          ),
        ),
      FormError(_error),
      AppButton('রাখুন', key: const ValueKey('charge_save'), onTap: _save),
      if (!_isNew) ...[
        const SizedBox(height: 8),
        AppButton('মুছুন', kind: ButtonKind.danger, onTap: _delete),
      ],
    ],
  );
}
