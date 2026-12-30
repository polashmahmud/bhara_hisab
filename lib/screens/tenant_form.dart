import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// Adds a tenant, or edits one.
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
  late final _deposit = _money(_old?.deposit);
  late final _opening = _money(_old?.openingDue);
  late final _openingNote = TextEditingController(text: _old?.openingDueNote);
  late final _altPhone = TextEditingController(text: _old?.altPhone);
  late final _nid = TextEditingController(text: _old?.nid);
  late final _job = TextEditingController(text: _old?.occupation);
  late final _members = TextEditingController(text: editNum(_old?.members));
  late final _address = TextEditingController(text: _old?.address);
  late final _sosName = TextEditingController(text: _old?.emergencyName);
  late final _sosPhone = TextEditingController(text: _old?.emergencyPhone);
  late final _note = TextEditingController(text: _old?.note);

  late String? _property = _store
      .property(_old?.propertyId ?? widget.propertyId)
      ?.id;
  late String _since = _old?.since ?? monthOf(_store.today);
  late String? _moveIn = _old?.moveInDate;
  late bool _advance = _old?.advanceRent ?? true;
  late bool _proRate = _old?.proRate ?? false;
  late String? _leaseStart = _old?.leaseStart;
  late String? _leaseEnd = _old?.leaseEnd;
  late String? _photo = _old?.photoId;
  late bool _more =
      _old != null &&
      [
        _old.altPhone,
        _old.nid,
        _old.occupation,
        _old.address,
        _old.emergencyName,
        _old.emergencyPhone,
        _old.leaseEnd ?? '',
      ].any((x) => x.isNotEmpty);
  final _charges = <String>{};
  String? _error;

  static TextEditingController _money(double? v) =>
      TextEditingController(text: v == null || v == 0 ? '' : editNum(v));

  @override
  void dispose() {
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

  String? _check(Tenant t) {
    if (t.name.isEmpty) return 'ভাড়াটিয়ার নাম লিখুন';
    if (t.unit.isEmpty) return 'ফ্ল্যাট লিখুন';
    if (t.rent <= 0) return 'মাসিক ভাড়া লিখুন';
    if (_proRate && _moveIn == null) {
      return 'দিনের হিসাবে ভাড়া নিতে কবে উঠেছেন লিখুন';
    }
    if (t.active) {
      final other = _store.livingIn(t.propertyId, t.unit, except: t.id);
      if (other != null) return 'এই ফ্ল্যাটে ${other.name} আছেন';
    }
    final old = _old == null ? null : _store.book(_old.id);
    if (old != null && old.credit < old.tenant.deposit - t.deposit) {
      return 'জামানতের টাকা থেকে আগেই খরচ হয়েছে, এত কমানো যাবে না';
    }
    return null;
  }

  Future<void> _save() async {
    final t = _read();
    final error = _check(t);
    setState(() => _error = error);
    if (error != null) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await _store.saveTenant(
      t,
      charges: [
        for (final c in _store.templates)
          if (_charges.contains(c.id)) c.info,
      ],
    );
    nav.pop();
    showToast(
      messenger,
      _old == null ? '${t.name} যোগ হয়েছেন' : 'পরিবর্তন রাখা হয়েছে',
    );
  }

  Future<void> _pickPhoto() async {
    final messenger = ScaffoldMessenger.of(context);
    final from = await askImageSource(context, canRemove: _photo != null);
    if (from == null) return;
    if (from.remove) {
      setState(() => _photo = null);
      return;
    }
    final bytes = await takeImage(messenger, from.source!, side: 800);
    if (bytes == null) return;
    final id = await _store.addFile(bytes);
    if (mounted) setState(() => _photo = id);
  }

  void _setMoveIn(String? date) => setState(() {
    _moveIn = date;
    if (date != null && _old == null) _since = monthOf(date);
  });

  @override
  Widget build(BuildContext context) {
    final book = _old == null ? null : _store.book(_old.id);
    final property = _store.property(_property);
    final vacant = property == null
        ? const <String>[]
        : vacantUnits(property, _store.books);
    return SubPage(
      title: _old == null ? 'নতুন ভাড়াটিয়া' : 'ভাড়াটিয়া এডিট',
      children: [
        Center(
          child: Tap(
            onTap: _pickPhoto,
            label: 'ছবি দিন',
            child: Column(
              children: [
                if (_photo == null)
                  const RoundIcon(LucideIcons.camera, size: 72)
                else
                  TenantAvatar(_read(), size: 72),
                const SizedBox(height: 6),
                Txt.sub(_photo == null ? 'ছবি দিন (ঐচ্ছিক)' : 'ছবি বদলান'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        RowsCard(
          rows: [
            FieldRow(
              'নাম',
              _name,
              key: const ValueKey('t_name'),
              hint: 'যেমন: রহিম উদ্দিন',
              bold: true,
            ),
            FieldRow(
              'মোবাইল',
              _phone,
              key: const ValueKey('t_phone'),
              hint: 'ঐচ্ছিক',
              phone: true,
            ),
          ],
        ),
        if (_store.properties.isNotEmpty) ...[
          const FieldTitle('ভবন'),
          ChipLine(
            children: [
              for (final p in _store.properties)
                AppChip(
                  p.name,
                  on: _property == p.id,
                  onTap: () => setState(() => _property = p.id),
                ),
              AppChip(
                'ভবন ছাড়া',
                on: _property == null,
                onTap: () => setState(() => _property = null),
              ),
            ],
          ),
        ],
        const FieldTitle('ফ্ল্যাট ও ভাড়া'),
        if (vacant.isNotEmpty) ...[
          ChipLine(
            children: [
              for (final u in vacant)
                AppChip(
                  u,
                  on: unitKey(u) == unitKey(_unit.text),
                  onTap: () => setState(() => _unit.text = u),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        RowsCard(
          rows: [
            FieldRow(
              'ফ্ল্যাট',
              _unit,
              key: const ValueKey('t_unit'),
              hint: 'যেমন: ৩এ',
              onChanged: (_) => setState(() {}),
            ),
            FieldRow(
              book != null && book.changes.isNotEmpty
                  ? 'শুরুর ভাড়া'
                  : 'মাসিক ভাড়া',
              _rent,
              key: const ValueKey('t_rent'),
              number: true,
              bold: true,
              hint: '০',
              suffix: 'টাকা',
            ),
          ],
        ),
        if (_old != null)
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Txt.sub(
              'এখানে বদলালে আগের মাসগুলোর হিসাবও বদলাবে। ভাড়া বাড়লে খতিয়ানের «ভাড়া বদলান» ব্যবহার করুন।',
              height: 1.4,
            ),
          ),
        const FieldTitle('কবে থেকে'),
        RowsCard(
          rows: [
            MonthRow(
              '${mLabel(_since)} থেকে ভাড়া',
              onBack: () => setState(() => _since = addMonth(_since, -1)),
              onNext: _since.compareTo(addMonth(monthOf(_store.today), 12)) >= 0
                  ? null
                  : () => setState(() => _since = addMonth(_since, 1)),
            ),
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
              'চলতি মাসের ভাড়া ওই মাসেই',
              detail: _advance
                  ? 'জানুয়ারির ভাড়া জানুয়ারিতে'
                  : 'জানুয়ারির ভাড়া ফেব্রুয়ারিতে',
              on: _advance,
              onChanged: (v) => setState(() => _advance = v),
            ),
            SwitchRow(
              'ভাঙা মাসে দিনের হিসাব',
              detail: 'মাসের মাঝে উঠলে বা গেলে যে কদিন ছিলেন সে কদিনের ভাড়া',
              on: _proRate,
              onChanged: (v) => setState(() => _proRate = v),
            ),
          ],
        ),
        const FieldTitle('আগের টাকা'),
        RowsCard(
          rows: [
            FieldRow(
              'জামানত',
              _deposit,
              key: const ValueKey('t_deposit'),
              number: true,
              hint: 'নিয়ে থাকলে লিখুন',
              suffix: 'টাকা',
            ),
            FieldRow(
              'পুরোনো বকেয়া',
              _opening,
              key: const ValueKey('t_opening'),
              number: true,
              hint: 'থাকলে লিখুন',
              suffix: 'টাকা',
              onChanged: (_) => setState(() {}),
            ),
            if ((parseNum(_opening.text) ?? 0) > 0)
              FieldRow('কোন সময়ের', _openingNote, hint: 'ঐচ্ছিক'),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Txt.sub(
            'জামানত অগ্রিম হিসেবে জমা থাকে, পরে যেকোনো মাসের ভাড়া এখান থেকে কাটা যায়।',
            height: 1.4,
          ),
        ),
        if (_old == null && _store.templates.isNotEmpty) ...[
          const FieldTitle('ভাড়ার সাথে যোগ হবে'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _store.templates)
                AppChip(
                  '${c.info.name} · ${chargePrice(c.info)}',
                  on: _charges.contains(c.id),
                  onTap: () => setState(
                    () => _charges.contains(c.id)
                        ? _charges.remove(c.id)
                        : _charges.add(c.id),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (!_more)
          LinkText(
            '+ এনআইডি, পেশা, চুক্তির মেয়াদ ও আরও তথ্য',
            onTap: () => setState(() => _more = true),
          )
        else ...[
          const FieldTitle('আরও তথ্য', hint: 'সব ঐচ্ছিক'),
          RowsCard(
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
                  onClear: value == null
                      ? null
                      : () => setState(() => set(null)),
                  onTap: () async {
                    final d = await pickDate(
                      context,
                      value ?? _store.today,
                      future: true,
                    );
                    if (d != null && mounted) setState(() => set(d));
                  },
                ),
            ],
          ),
        ],
        const FieldTitle('নোট'),
        RowsCard(rows: [FieldRow('নোট', _note, hint: 'ঐচ্ছিক')]),
        FormError(_error),
        AppButton(
          _old == null ? 'ভাড়াটিয়া যোগ করুন' : 'পরিবর্তন রাখুন',
          key: const ValueKey('t_save'),
          onTap: _save,
        ),
      ],
    );
  }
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
            kind: ButtonKind.outline,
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
