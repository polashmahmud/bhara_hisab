import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../services/pictures.dart';
import '../sheets/charge_sheet.dart';
import '../sheets/property_sheet.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/hero_card.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';
import 'desktop_shell.dart';

/// Adds a tenant one step at a time, or edits one on a single page.
class TenantForm extends StatefulWidget {
  final Tenant? edit;

  /// The flat to start from, when it was picked on the buildings page.
  final String? propertyId;
  final String unit;

  const TenantForm({super.key, this.edit, this.propertyId, this.unit = ''});

  @override
  State<TenantForm> createState() => _TenantFormState();
}

class _TenantFormState extends State<TenantForm> {
  late final _store = context.read<Store>();
  late final Tenant? _old = widget.edit;

  late final _name = TextEditingController(text: _old?.name);
  late final _phone = TextEditingController(text: _old?.phone);
  late final _unit = TextEditingController(text: _old?.unit ?? widget.unit);
  late final _rent = TextEditingController(text: editNum(_old?.rent));
  late final _deposit = _sum(_old?.deposit);
  late final _opening = _sum(_old?.openingDue);
  late final _openingNote = TextEditingController(text: _old?.openingDueNote);
  late final _altPhone = TextEditingController(text: _old?.altPhone);
  late final _nid = TextEditingController(text: _old?.nid);
  late final _job = TextEditingController(text: _old?.occupation);
  late final _members = TextEditingController(text: editNum(_old?.members));
  late final _address = TextEditingController(text: _old?.address);
  late final _sosName = TextEditingController(text: _old?.emergencyName);
  late final _sosPhone = TextEditingController(text: _old?.emergencyPhone);
  late final _note = TextEditingController(text: _old?.note);

  // With one building there is nothing to choose.
  late String? _property = _old == null && _store.properties.length == 1
      ? _store.properties.single.id
      : _store.property(_old?.propertyId ?? widget.propertyId)?.id;
  late String _since = _old?.since ?? monthOf(_store.today);
  late String? _moveIn = _old?.moveInDate;
  late bool _advance = _old?.advanceRent ?? false;
  late bool _proRate = _old?.proRate ?? false;
  late String? _leaseStart = _old?.leaseStart;
  late String? _leaseEnd = _old?.leaseEnd;
  late String? _photo = _old?.photoId;

  // Optional parts stay folded until wanted; an edit opens those in use.
  late bool _moneyOpen =
      _old != null && (_old.deposit > 0 || _old.openingDue > 0);
  late bool _rulesOpen =
      _old != null && (_old.moveInDate != null || _old.proRate);
  late bool _moreOpen =
      _old != null &&
      [
        _old.altPhone,
        _old.nid,
        _old.occupation,
        _old.address,
        _old.emergencyName,
        _old.emergencyPhone,
        _old.leaseStart ?? '',
        _old.leaseEnd ?? '',
        _old.note,
      ].any((x) => x.isNotEmpty);

  static const _steps = ['পরিচয়', 'ফ্ল্যাট', 'ভাড়া', 'চার্জ'];
  int _step = 0;
  final _scroll = ScrollController();
  final _keys = FocusNode();

  /// A building, or none, has been chosen: its flats can be shown.
  late bool _placed =
      _old != null || _property != null || _store.properties.isEmpty;

  /// Typing a flat that is not among the vacant ones.
  bool _otherUnit = false;
  final _charges = <String>{};
  String? _error;

  static TextEditingController _sum(double? v) =>
      TextEditingController(text: v == null || v == 0 ? '' : editNum(v));

  @override
  void dispose() {
    _scroll.dispose();
    _keys.dispose();
    for (final c in [
      _name,
      _phone,
      _unit,
      _rent,
      _deposit,
      _opening,
      _openingNote,
      _altPhone, //
      _nid, _job, _members, _address, _sosName, _sosPhone, _note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Tenant _read() => Tenant(
    id: _old?.id ?? Store.newId(),
    propertyId: _property,
    name: _name.text.trim(),
    unit: _unit.text.trim(),
    phone: _phone.text,
    altPhone: _altPhone.text,
    photoId: _photo,
    rent: parseNum(_rent.text) ?? 0,
    deposit: parseNum(_deposit.text) ?? 0,
    since: _since,
    moveInDate: _moveIn,
    advanceRent: _advance,
    proRate: _proRate,
    openingDue: parseNum(_opening.text) ?? 0,
    openingDueNote: _openingNote.text,
    leftDate: _old?.leftDate,
    leaseStart: _leaseStart,
    leaseEnd: _leaseEnd,
    nid: _nid.text,
    occupation: _job.text,
    address: _address.text,
    members: parseNum(_members.text)?.toInt(),
    emergencyName: _sosName.text,
    emergencyPhone: _sosPhone.text,
    note: _note.text,
  );

  /// What is wrong in one step, if anything.
  String? _check(int step, Tenant t) {
    switch (step) {
      case 0:
        if (t.name.isEmpty) return 'ভাড়াটিয়ার নাম লিখুন';
      case 1:
        if (!_placed) return 'কোন ভবন বাছুন';
        if (t.unit.isEmpty) return 'কোন ফ্ল্যাট বলুন';
        if (t.active) {
          final other = _store.livingIn(t.propertyId, t.unit, except: t.id);
          if (other != null) return 'এই ফ্ল্যাটে ${other.name} আছেন';
        }
      case 2:
        if (t.rent <= 0) return 'মাসিক ভাড়া লিখুন';
        if (_proRate && _moveIn == null) {
          _rulesOpen = true;
          return 'দিনের হিসাবে ভাড়া নিতে কবে উঠেছেন লিখুন';
        }
        final old = _old == null ? null : _store.book(_old.id);
        if (old != null && old.credit < old.tenant.deposit - t.deposit) {
          _moneyOpen = true;
          return 'জামানতের টাকা থেকে আগেই খরচ হয়েছে, এত কমানো যাবে না';
        }
    }
    return null;
  }

  /// Opens a step, or the first one before it that still lacks something.
  void _go(int to) {
    if (isDesktop) {
      // So that Enter goes on to the step after.
      _keys.requestFocus();
    } else {
      FocusScope.of(context).unfocus();
    }
    final t = _read();
    var step = to;
    String? error;
    for (var i = 0; i < to && error == null; i++) {
      error = _check(i, t);
      if (error != null) step = i;
    }
    final moved = step != _step;
    setState(() {
      _step = step;
      _error = error;
    });
    if (moved && _scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _save() async {
    final t = _read();
    for (var i = 0; i < _steps.length; i++) {
      final error = _check(i, t);
      if (error == null) continue;
      setState(() {
        _error = error;
        _step = i;
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    // Only in a window, and not during the first steps.
    final home = context.read<HomeNav?>();
    await _store.saveTenant(
      t,
      charges: [
        for (final c in _store.templates)
          if (_charges.contains(c.id)) c.info,
      ],
    );
    nav.pop();
    home?.select(t.id);
    showToast(
      messenger,
      _old == null ? '${t.name} যোগ হয়েছেন' : 'পরিবর্তন রাখা হয়েছে',
    );
  }

  Future<void> _pickPhoto() async {
    final messenger = ScaffoldMessenger.of(context);
    final Uint8List? bytes;
    if (isDesktop) {
      bytes = await pickPicture(messenger, side: 800);
    } else {
      final from = await askImageSource(context, canRemove: _photo != null);
      if (from == null) return;
      if (from.remove) {
        setState(() => _photo = null);
        return;
      }
      bytes = await takeImage(messenger, from.source!, side: 800);
    }
    if (bytes == null) return;
    final id = await _store.addFile(bytes);
    if (mounted) setState(() => _photo = id);
  }

  void _setMoveIn(String? date) => setState(() {
    _moveIn = date;
    if (date != null && _old == null) _since = monthOf(date);
  });

  void _setProperty(String? id) => setState(() {
    if (_placed && id == _property) return;
    _property = id;
    _placed = true;
    // A flat picked in the other building is not one here.
    if (_old == null) _unit.clear();
    _otherUnit = false;
  });

  /// A charge written here is meant for this tenant, so it comes ticked.
  Future<void> _addTemplate() async {
    final before = {for (final c in _store.templates) c.id};
    await openTemplateSheet(context);
    if (!mounted) return;
    setState(() {
      for (final c in _store.templates) {
        if (!before.contains(c.id)) _charges.add(c.id);
      }
    });
  }

  Future<void> _addBuilding() async {
    final before = {for (final p in _store.properties) p.id};
    await openPropertySheet(context);
    if (!mounted) return;
    for (final p in _store.properties) {
      if (!before.contains(p.id)) return _setProperty(p.id);
    }
  }

  @override
  Widget build(BuildContext context) => _old == null ? _wizard() : _editPage();

  Widget _wizard() {
    final last = _step == _steps.length - 1;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _go(_step - 1);
      },
      child: SubPage(
        title: 'নতুন ভাড়াটিয়া',
        controller: _scroll,
        focusNode: _keys,
        top: _StepTabs(_steps, _step, _go),
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) FormError(_error),
            Row(
              children: [
                if (_step > 0) ...[
                  Expanded(
                    child: AppButton(
                      'আগের',
                      key: const ValueKey('t_back'),
                      kind: ButtonKind.soft,
                      onTap: () => _go(_step - 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  flex: 2,
                  child: last
                      ? AppButton(
                          'যোগ করুন',
                          key: const ValueKey('t_save'),
                          onTap: _save,
                        )
                      : AppButton(
                          'পরের ধাপ',
                          key: const ValueKey('t_next'),
                          onTap: () => _go(_step + 1),
                        ),
                ),
              ],
            ),
          ],
        ),
        children: [
          ...switch (_step) {
            0 => [
              const _StepHead(
                'কে ভাড়া নিচ্ছেন?',
                'নাম লিখুন। ছবি আর মোবাইল নম্বর থাকলে পরে চিনতে ও যোগাযোগে সুবিধা।',
              ),
              ..._who(),
            ],
            1 => [
              const _StepHead(
                'কোথায় থাকবেন?',
                'আগে ভবন বাছুন, তারপর সেই ভবনের খালি ফ্ল্যাট বা রুম।',
              ),
              ..._place(),
            ],
            2 => [
              const _StepHead(
                'ভাড়া কত?',
                'মাসে কত টাকা আর কোন মাস থেকে হিসাব শুরু হবে।',
              ),
              ..._money(),
            ],
            _ => [
              const _StepHead(
                'ভাড়ার সাথে আর কী নেবেন?',
                'যা নেবেন টিক দিন, প্রতি মাসের ভাড়ার সাথে যোগ হবে। কিছু না নিলে খালি রাখুন।',
              ),
              ..._chargeList(),
              ..._summary(),
            ],
          },
        ],
      ),
    );
  }

  Widget _editPage() => SubPage(
    title: 'ভাড়াটিয়া এডিট',
    children: [
      ..._who(),
      const SizedBox(height: 4),
      ..._place(),
      const FieldTitle('ভাড়া'),
      ..._money(),
      _moreFold(),
      FormError(_error),
      AppButton('পরিবর্তন রাখুন', key: const ValueKey('t_save'), onTap: _save),
    ],
  );

  List<Widget> _who() => [
    Center(
      child: Tap(
        key: const ValueKey('t_photo'),
        onTap: _pickPhoto,
        label: 'ছবি দিন',
        child: Column(
          children: [
            if (_photo == null)
              Container(
                width: 92,
                height: 92,
                decoration: const BoxDecoration(
                  color: AppColors.soft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isDesktop ? LucideIcons.imagePlus : LucideIcons.camera,
                  size: 30,
                  color: AppColors.ink2,
                ),
              )
            else
              TenantAvatar(_read(), size: 92),
            const SizedBox(height: 8),
            Txt(
              _photo != null
                  ? 'ছবি বদলান'
                  : isDesktop
                  ? 'ছবি দিন'
                  : 'ছবি তুলুন',
              color: AppColors.green,
            ),
          ],
        ),
      ),
    ),
    if (isDesktop && _photo != null)
      Center(
        child: LinkText('ছবি সরান', onTap: () => setState(() => _photo = null)),
      ),
    const SizedBox(height: 16),
    RowList(
      rows: [
        FieldRow(
          'নাম',
          _name,
          key: const ValueKey('t_name'),
          hint: 'যেমন: রহিম উদ্দিন',
        ),
        FieldRow(
          'মোবাইল',
          _phone,
          key: const ValueKey('t_phone'),
          hint: '০১৭১২৩৪৫৬৭৮',
          phone: true,
        ),
      ],
    ),
  ];

  List<Widget> _place() {
    final property = _store.property(_property);
    final vacant = property == null
        ? const <String>[]
        : vacantUnits(property, _store.books);
    final typing = _old != null || vacant.isEmpty || _otherUnit;
    return [
      const FieldTitle('কোন ভবন'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in _store.properties)
            AppChip(
              p.name,
              key: ValueKey('building_${p.id}'),
              on: _placed && _property == p.id,
              icon: LucideIcons.building2,
              onTap: () => _setProperty(p.id),
            ),
          if (_store.properties.isNotEmpty)
            AppChip(
              'ভবন ছাড়া',
              on: _placed && _property == null,
              onTap: () => _setProperty(null),
            ),
          AppChip(
            'নতুন ভবন',
            key: const ValueKey('t_add_building'),
            icon: LucideIcons.plus,
            onTap: _addBuilding,
          ),
        ],
      ),
      if (_placed) ...[
        FieldTitle(
          'কোন ফ্ল্যাট বা রুম',
          hint: property == null || property.units.isEmpty
              ? null
              : vacant.isEmpty
              ? 'খালি নেই'
              : '${bn(vacant.length)}টি খালি',
        ),
        if (vacant.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in vacant)
                AppChip(
                  u,
                  key: ValueKey('unit_$u'),
                  on: !_otherUnit && unitKey(u) == unitKey(_unit.text),
                  onTap: () => setState(() {
                    _unit.text = u;
                    _otherUnit = false;
                  }),
                ),
              if (_old == null)
                AppChip(
                  'অন্য ফ্ল্যাট',
                  key: const ValueKey('unit_other'),
                  on: _otherUnit,
                  onTap: () => setState(() {
                    _unit.clear();
                    _otherUnit = true;
                  }),
                ),
            ],
          ),
          if (typing) const SizedBox(height: 10),
        ],
        if (typing)
          FieldRow(
            'ফ্ল্যাটের নাম বা নম্বর',
            _unit,
            key: const ValueKey('t_unit'),
            hint: 'যেমন: ৩এ',
            onChanged: (_) => setState(() {}),
          ),
      ],
    ];
  }

  List<Widget> _money() {
    final book = _old == null ? null : _store.book(_old.id);
    return [
      RowList(
        rows: [
          FieldRow(
            book != null && book.changes.isNotEmpty
                ? 'শুরুর ভাড়া'
                : 'মাসিক ভাড়া',
            _rent,
            key: const ValueKey('t_rent'),
            number: true,
            hint: '০',
            suffix: 'টাকা',
          ),
          MonthRow(
            '${mLabel(_since)} থেকে ভাড়া',
            onBack: () => setState(() => _since = addMonth(_since, -1)),
            onNext: _since.compareTo(addMonth(monthOf(_store.today), 12)) >= 0
                ? null
                : () => setState(() => _since = addMonth(_since, 1)),
          ),
          SwitchRow(
            'চলতি মাসের ভাড়া ওই মাসেই',
            key: const ValueKey('t_advance_rent'),
            detail: _advance
                ? '${mLabel(_since)}-এর ভাড়া ওই মাসেই নেবেন'
                : '${mLabel(_since)}-এর ভাড়া নেবেন ${mLabel(addMonth(_since, 1))}-এ',
            on: _advance,
            onChanged: (v) => setState(() => _advance = v),
          ),
        ],
      ),
      if (_old != null)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Txt.sub(
            'এখানে বদলালে আগের মাসগুলোর হিসাবও বদলাবে। ভাড়া বাড়লে ভাড়াটিয়ার পাতার “ভাড়া বদলান” ব্যবহার করুন।',
            height: 1.4,
          ),
        ),
      const FieldTitle('থাকলে দিন', hint: 'না দিলেও চলবে'),
      FoldCard(
        key: const ValueKey('fold_money'),
        icon: LucideIcons.wallet,
        title: 'জামানত ও পুরোনো বকেয়া',
        detail: 'আগে টাকা নিয়ে থাকলে বা বাকি থাকলে',
        open: _moneyOpen,
        onTap: () => setState(() => _moneyOpen = !_moneyOpen),
        rows: [
          FieldRow(
            'জামানত',
            _deposit,
            key: const ValueKey('t_deposit'),
            number: true,
            hint: '০',
            suffix: 'টাকা',
          ),
          FieldRow(
            'পুরোনো বকেয়া',
            _opening,
            key: const ValueKey('t_opening'),
            number: true,
            hint: '০',
            suffix: 'টাকা',
            onChanged: (_) => setState(() {}),
          ),
          if ((parseNum(_opening.text) ?? 0) > 0)
            FieldRow('কোন সময়ের', _openingNote, hint: 'ঐচ্ছিক'),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Txt.sub(
              'জামানত অগ্রিম হিসেবে জমা থাকে, পরে যেকোনো মাসের ভাড়া এখান থেকে কাটা যায়।',
              height: 1.4,
            ),
          ),
        ],
      ),
      FoldCard(
        key: const ValueKey('fold_rules'),
        icon: LucideIcons.calendarDays,
        title: 'মাসের মাঝে উঠলে',
        detail: 'ওঠার তারিখ আর দিনের হিসাবে ভাড়া',
        open: _rulesOpen,
        onTap: () => setState(() => _rulesOpen = !_rulesOpen),
        rows: [
          DateRow(
            'উঠেছেন',
            _moveIn == null ? 'ঐচ্ছিক' : dmy(_moveIn!),
            onClear: _moveIn == null ? null : () => _setMoveIn(null),
            onTap: () async {
              final d = await pickDate(
                context,
                _moveIn ?? '$_since-01',
                future: true,
              );
              if (d != null && mounted) _setMoveIn(d);
            },
          ),
          SwitchRow(
            'ভাঙা মাসে দিনের হিসাব',
            detail: 'মাসের মাঝে উঠলে বা গেলে যে কদিন ছিলেন সে কদিনের ভাড়া',
            on: _proRate,
            onChanged: (v) => setState(() => _proRate = v),
          ),
        ],
      ),
    ];
  }

  List<Widget> _chargeList() => [
    RowList(
      rows: [
        for (final c in _store.templates) _chargeRow(c),
        Center(
          child: LinkText(
            _store.templates.isEmpty
                ? '+ বিদ্যুৎ, পানি বা সার্ভিস চার্জ'
                : '+ নতুন চার্জ',
            key: const ValueKey('t_add_charge'),
            onTap: _addTemplate,
          ),
        ),
      ],
    ),
  ];

  /// What is about to be saved, to look over once.
  List<Widget> _summary() {
    final t = _read();
    return [
      const FieldTitle('সব ঠিক আছে?'),
      Receipt(
        children: [
          Fact('নাম', t.name),
          Fact('ফ্ল্যাট', flatOf(_store, t)),
          Fact('মাসিক ভাড়া', tk(t.rent), bold: true),
          Fact('হিসাব শুরু', mLabel(t.since)),
          if (t.deposit > 0) Fact('জামানত', tk(t.deposit)),
          if (t.openingDue > 0) Fact('পুরোনো বকেয়া', tk(t.openingDue)),
        ],
      ),
    ];
  }

  /// Seldom needed, so only an edit asks for it.
  Widget _moreFold() => FoldCard(
    key: const ValueKey('fold_more'),
    icon: LucideIcons.idCard,
    title: 'এনআইডি ও আরও তথ্য',
    detail: 'পেশা, ঠিকানা, চুক্তির মেয়াদ, নোট',
    open: _moreOpen,
    onTap: () => setState(() => _moreOpen = !_moreOpen),
    rows: [
      FieldRow('অন্য মোবাইল', _altPhone, phone: true),
      FieldRow('এনআইডি নম্বর', _nid, number: true),
      FieldRow('পেশা', _job),
      FieldRow('সদস্য', _members, number: true, suffix: 'জন'),
      FieldRow('স্থায়ী ঠিকানা', _address),
      FieldRow('জরুরি নাম', _sosName),
      FieldRow('জরুরি মোবাইল', _sosPhone, phone: true),
      for (final (label, value, set) in [
        ('চুক্তি শুরু', _leaseStart, (String? d) => _leaseStart = d),
        ('চুক্তি শেষ', _leaseEnd, (String? d) => _leaseEnd = d),
      ])
        DateRow(
          label,
          value == null ? 'বাছাই করুন' : dmy(value),
          onClear: value == null ? null : () => setState(() => set(null)),
          onTap: () async {
            final d = await pickDate(
              context,
              value ?? _store.today,
              future: true,
            );
            if (d != null && mounted) setState(() => set(d));
          },
        ),
      FieldRow('নোট', _note),
    ],
  );

  Widget _chargeRow(ChargeTemplate c) {
    final on = _charges.contains(c.id);
    return Semantics(
      checked: on,
      child: Tap(
        key: ValueKey('t_charge_${c.id}'),
        onTap: () =>
            setState(() => on ? _charges.remove(c.id) : _charges.add(c.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            children: [
              Icon(
                on ? LucideIcons.squareCheckBig : LucideIcons.square,
                size: AppIcon.s20,
                color: on ? AppColors.green : AppColors.ink3,
              ),
              const SizedBox(width: 12),
              Expanded(child: Txt(c.info.name, size: AppText.bodyLg)),
              const SizedBox(width: 8),
              Expanded(
                child: Txt.sub(chargePrice(c.info), align: TextAlign.right),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The steps across the top: done, now, and to come. Any can be opened.
class _StepTabs extends StatelessWidget {
  final List<String> names;
  final int at;
  final ValueChanged<int> onTap;

  const _StepTabs(this.names, this.at, this.onTap);

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 4),
    child: Row(
      children: [
        for (final (i, name) in names.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Semantics(
              selected: i == at,
              child: Tap(
                key: ValueKey('t_tab_$i'),
                onTap: () => onTap(i),
                child: Column(
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= at ? AppColors.green : AppColors.track,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Txt(
                      '${bn(i + 1)}. $name',
                      size: AppText.label,
                      maxLines: 1,
                      color: i == at ? AppColors.green : AppColors.ink3,
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class _StepHead extends StatelessWidget {
  final String title;
  final String detail;

  const _StepHead(this.title, this.detail);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt.b(title, size: AppText.display),
        const SizedBox(height: 4),
        Txt(detail, color: AppColors.ink2, height: 1.45),
      ],
    ),
  );
}

typedef ImageFrom = ({ImageSource? source, bool remove});

Future<ImageFrom?> askImageSource(
  BuildContext context, {
  bool canRemove = false,
}) => showAppSheet<ImageFrom>(
  context,
  (ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (icon, text, from) in <(IconData, String, ImageFrom)>[
        (
          LucideIcons.camera,
          'ক্যামেরায় তুলুন',
          (source: ImageSource.camera, remove: false),
        ),
        (
          LucideIcons.image,
          'গ্যালারি থেকে নিন',
          (source: ImageSource.gallery, remove: false),
        ),
        if (canRemove)
          (LucideIcons.trash2, 'ছবি সরান', (source: null, remove: true)),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppButton(
            text,
            icon: icon,
            kind: ButtonKind.soft,
            onTap: () => Navigator.pop(ctx, from),
          ),
        ),
    ],
  ),
);

/// A picture made small enough to send over a slow line. Null when none was
/// taken, after saying why if it was not the person's choice.
Future<Uint8List?> takeImage(
  ScaffoldMessengerState messenger,
  ImageSource source, {
  double side = 1800,
}) async {
  try {
    final x = await ImagePicker().pickImage(
      source: source,
      maxWidth: side,
      maxHeight: side,
      imageQuality: 82,
    );
    return await x?.readAsBytes();
  } catch (e) {
    debugPrint('image: $e');
    showToast(messenger, 'ছবি নেওয়া যায়নি। ফোনের অনুমতি দেখুন।');
    return null;
  }
}
