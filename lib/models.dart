/// Everything the app stores. Each model's [toJson] is exactly the row
/// core-api's rent module accepts, minus id / updated_at / deleted, which the
/// store keeps beside it.
library;

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;
String _s(Object? v) => v as String? ?? '';
String? _null(String s) => s.trim().isEmpty ? null : s.trim();

/// A building and its flats.
class Property {
  final String id;
  final String name;
  final String address;
  final List<String> units;

  const Property({
    required this.id,
    required this.name,
    this.address = '',
    this.units = const [],
  });

  factory Property.fromJson(String id, Map<String, dynamic> j) => Property(
    id: id,
    name: _s(j['name']),
    address: _s(j['address']),
    units: [for (final u in j['units'] as List? ?? const []) '$u'],
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'address': _null(address),
    'units': units,
  };
}

class Tenant {
  final String id;
  final String? propertyId;
  final String name;
  final String unit;
  final String phone;
  final String altPhone;
  final String? photoId;

  /// The rent at [since]; later changes are [RentChange]s.
  final double rent;

  /// Taken at the start; it opens the advance pot.
  final double deposit;

  /// First month of rent, `yyyy-MM`.
  final String since;
  final String? moveInDate;

  /// Pays for the running month. When false, for the month just ended.
  final bool advanceRent;

  /// A part month is charged by the days lived in it.
  final bool proRate;

  /// Owed from before the app was used.
  final double openingDue;
  final String openingDueNote;

  /// Null while living here.
  final String? leftDate;
  final String? leaseStart;
  final String? leaseEnd;
  final String nid;
  final String occupation;
  final String address;
  final int? members;
  final String emergencyName;
  final String emergencyPhone;
  final String note;

  const Tenant({
    required this.id,
    required this.name,
    required this.unit,
    required this.rent,
    required this.since,
    this.propertyId,
    this.phone = '',
    this.altPhone = '',
    this.photoId,
    this.deposit = 0,
    this.moveInDate,
    this.advanceRent = true,
    this.proRate = false,
    this.openingDue = 0,
    this.openingDueNote = '',
    this.leftDate,
    this.leaseStart,
    this.leaseEnd,
    this.nid = '',
    this.occupation = '',
    this.address = '',
    this.members,
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.note = '',
  });

  bool get active => leftDate == null;

  factory Tenant.fromJson(String id, Map<String, dynamic> j) => Tenant(
    id: id,
    propertyId: j['property_id'] as String?,
    name: _s(j['name']),
    unit: _s(j['unit']),
    phone: _s(j['phone']),
    altPhone: _s(j['alt_phone']),
    photoId: j['photo_id'] as String?,
    rent: _d(j['rent']),
    deposit: _d(j['deposit']),
    since: _s(j['since']),
    moveInDate: j['move_in_date'] as String?,
    advanceRent: j['advance_rent'] as bool? ?? true,
    proRate: j['pro_rate'] as bool? ?? false,
    openingDue: _d(j['opening_due']),
    openingDueNote: _s(j['opening_due_note']),
    leftDate: j['status'] == 'left' ? j['left_date'] as String? : null,
    leaseStart: j['lease_start'] as String?,
    leaseEnd: j['lease_end'] as String?,
    nid: _s(j['nid']),
    occupation: _s(j['occupation']),
    address: _s(j['address']),
    members: (j['members'] as num?)?.toInt(),
    emergencyName: _s(j['emergency_name']),
    emergencyPhone: _s(j['emergency_phone']),
    note: _s(j['note']),
  );

  Map<String, dynamic> toJson() => {
    'property_id': propertyId,
    'name': name,
    'unit': unit,
    'phone': _null(phone),
    'alt_phone': _null(altPhone),
    'photo_id': photoId,
    'rent': rent,
    'deposit': deposit,
    'since': since,
    'move_in_date': moveInDate,
    'advance_rent': advanceRent,
    'pro_rate': proRate,
    'opening_due': openingDue,
    'opening_due_note': _null(openingDueNote),
    'status': active ? 'active' : 'left',
    'left_date': leftDate,
    'lease_start': leaseStart,
    'lease_end': leaseEnd,
    'nid': _null(nid),
    'occupation': _null(occupation),
    'address': _null(address),
    'members': members,
    'emergency_name': _null(emergencyName),
    'emergency_phone': _null(emergencyPhone),
    'note': _null(note),
  };

  /// The same tenant gone on [date], or back again when it is null.
  Tenant withLeft(String? date) => Tenant.fromJson(id, {
    ...toJson(),
    'status': date == null ? 'active' : 'left',
    'left_date': date,
  });

  Tenant withPhoto(String? fileId) =>
      Tenant.fromJson(id, {...toJson(), 'photo_id': fileId});
}

/// A new monthly rent, from [month] on.
class RentChange {
  final String id;
  final String tenantId;
  final String month;
  final double amount;

  const RentChange({
    required this.id,
    required this.tenantId,
    required this.month,
    required this.amount,
  });

  factory RentChange.fromJson(String id, Map<String, dynamic> j) => RentChange(
    id: id,
    tenantId: _s(j['tenant_id']),
    month: _s(j['month']),
    amount: _d(j['amount']),
  );

  Map<String, dynamic> toJson() => {
    'tenant_id': tenantId,
    'month': month,
    'amount': amount,
  };
}

/// What a charge is, whoever pays it: a fixed sum a month, or a price per
/// unit on a sub-meter.
class ChargeInfo {
  final String name;
  final bool metered;
  final double amount;
  final double rate;
  final String unit;

  const ChargeInfo({
    required this.name,
    this.metered = false,
    this.amount = 0,
    this.rate = 0,
    this.unit = 'ইউনিট',
  });

  factory ChargeInfo.fromJson(Map<String, dynamic> j) => ChargeInfo(
    name: _s(j['name']),
    metered: j['kind'] == 'meter',
    amount: _d(j['amount']),
    rate: _d(j['rate']),
    unit: _s(j['unit']),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'kind': metered ? 'meter' : 'fixed',
    'amount': metered ? 0 : amount,
    'rate': metered ? rate : 0,
    'unit': unit,
  };
}

class Charge {
  final String id;
  final String tenantId;
  final ChargeInfo info;

  /// First month billed; null for all of them.
  final String? since;

  const Charge({
    required this.id,
    required this.tenantId,
    required this.info,
    this.since,
  });

  factory Charge.fromJson(String id, Map<String, dynamic> j) => Charge(
    id: id,
    tenantId: _s(j['tenant_id']),
    info: ChargeInfo.fromJson(j),
    since: j['since'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'tenant_id': tenantId,
    ...info.toJson(),
    'since': since,
  };
}

/// A charge kept ready for the next tenant.
class ChargeTemplate {
  final String id;
  final ChargeInfo info;

  const ChargeTemplate({required this.id, required this.info});

  factory ChargeTemplate.fromJson(String id, Map<String, dynamic> j) =>
      ChargeTemplate(id: id, info: ChargeInfo.fromJson(j));

  Map<String, dynamic> toJson() => info.toJson();
}

/// A sub-meter's figures for one month.
class Reading {
  final String id;
  final String chargeId;
  final String month;
  final double previous;
  final double current;

  const Reading({
    required this.id,
    required this.chargeId,
    required this.month,
    required this.previous,
    required this.current,
  });

  double get units => current - previous;

  factory Reading.fromJson(String id, Map<String, dynamic> j) => Reading(
    id: id,
    chargeId: _s(j['charge_id']),
    month: _s(j['month']),
    previous: _d(j['previous']),
    current: _d(j['current']),
  );

  Map<String, dynamic> toJson() => {
    'charge_id': chargeId,
    'month': month,
    'previous': previous,
    'current': current,
  };
}

/// Money towards one month's rent.
class Payment {
  final String id;
  final String tenantId;

  /// `yyyy-MM`, or [openingMonth] for what was owed before the app.
  final String month;
  final String date;
  final double amount;

  /// The part of [amount] taken from the advance pot.
  final double fromAdvance;
  final String via;
  final String note;

  const Payment({
    required this.id,
    required this.tenantId,
    required this.month,
    required this.date,
    required this.amount,
    this.fromAdvance = 0,
    this.via = 'ক্যাশ',
    this.note = '',
  });

  /// What actually changed hands that day.
  double get cash => amount - fromAdvance;

  factory Payment.fromJson(String id, Map<String, dynamic> j) => Payment(
    id: id,
    tenantId: _s(j['tenant_id']),
    month: _s(j['month']),
    date: _s(j['date']),
    amount: _d(j['amount']),
    fromAdvance: _d(j['from_advance']),
    via: _s(j['via']),
    note: _s(j['note']),
  );

  Map<String, dynamic> toJson() => {
    'tenant_id': tenantId,
    'month': month,
    'date': date,
    'amount': amount,
    'from_advance': fromAdvance,
    'via': via,
    'note': _null(note),
  };
}

const openingMonth = '0000-00';

/// Money put into the advance pot, or given back from it.
class Advance {
  final String id;
  final String tenantId;
  final bool refund;
  final String date;
  final double amount;
  final String note;

  const Advance({
    required this.id,
    required this.tenantId,
    required this.date,
    required this.amount,
    this.refund = false,
    this.note = '',
  });

  factory Advance.fromJson(String id, Map<String, dynamic> j) => Advance(
    id: id,
    tenantId: _s(j['tenant_id']),
    refund: j['kind'] == 'out',
    date: _s(j['date']),
    amount: _d(j['amount']),
    note: _s(j['note']),
  );

  Map<String, dynamic> toJson() => {
    'tenant_id': tenantId,
    'kind': refund ? 'out' : 'in',
    'date': date,
    'amount': amount,
    'note': _null(note),
  };
}

const documentTypes = [
  'এনআইডি',
  'চুক্তিপত্র',
  'পুলিশ ভেরিফিকেশন',
  'ছবি',
  'অন্যান্য',
];

class Document {
  final String id;
  final String tenantId;
  final String type;
  final String name;
  final String fileId;
  final String mime;
  final int size;
  final String? expiry;

  const Document({
    required this.id,
    required this.tenantId,
    required this.type,
    required this.name,
    required this.fileId,
    required this.mime,
    required this.size,
    this.expiry,
  });

  bool get isPdf => mime == 'application/pdf';

  factory Document.fromJson(String id, Map<String, dynamic> j) => Document(
    id: id,
    tenantId: _s(j['tenant_id']),
    type: _s(j['type']),
    name: _s(j['name']),
    fileId: _s(j['file_id']),
    mime: _s(j['mime']),
    size: (j['size'] as num?)?.toInt() ?? 0,
    expiry: j['expiry'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'tenant_id': tenantId,
    'type': type,
    'name': name,
    'file_id': fileId,
    'mime': mime,
    'size': size,
    'expiry': expiry,
  };
}
