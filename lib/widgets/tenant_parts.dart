import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../util/rent_calc.dart';
import 'parts.dart';

/// How money was handed over.
const payVias = ['ক্যাশ', 'বিকাশ', 'নগদ', 'রকেট', 'ব্যাংক'];
const viaAdvance = 'অগ্রিম থেকে';

(String, IconData, Color bg, Color fg) statusLook(RowStatus s) => switch (s) {
  RowStatus.paid => (
    'শোধ',
    LucideIcons.check,
    AppColors.posSoft,
    AppColors.green,
  ),
  RowStatus.part => (
    'আংশিক',
    LucideIcons.circleDot,
    AppColors.amberSoft,
    AppColors.amberInk,
  ),
  RowStatus.unpaid => (
    'বাকি',
    LucideIcons.circleAlert,
    AppColors.redSoft,
    AppColors.red,
  ),
  RowStatus.advance => (
    'অগ্রিম',
    LucideIcons.arrowUpRight,
    AppColors.infoSoft,
    AppColors.info,
  ),
  RowStatus.none => ('নেই', LucideIcons.minus, AppColors.soft, AppColors.ink2),
};

class StatusPill extends StatelessWidget {
  final RowStatus status;

  const StatusPill(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (text, icon, bg, fg) = statusLook(status);
    return Pill(text, icon: icon, bg: bg, fg: fg);
  }
}

IconData chargeIcon(ChargeInfo c) => switch (c.name) {
  final n when n.contains('বিদ্যুৎ') => LucideIcons.zap,
  final n when n.contains('পানি') => LucideIcons.droplet,
  final n when n.contains('গ্যাস') => LucideIcons.flame,
  final n when n.contains('পার্কিং') => LucideIcons.car,
  final n when n.contains('লিফট') => LucideIcons.arrowUpDown,
  final n when n.contains('সার্ভিস') => LucideIcons.sparkles,
  _ => LucideIcons.receiptText,
};

String chargePrice(ChargeInfo c) =>
    c.metered ? '${tk(c.rate)} / ${c.unit}' : '${tk(c.amount)} প্রতি মাস';

String flatOf(Store s, Tenant t) {
  final p = s.property(t.propertyId);
  return p == null ? t.unit : '${p.name} · ${t.unit}';
}

/// The tenant's photo, or the first letter of their name until there is one.
class TenantAvatar extends StatefulWidget {
  final Tenant tenant;
  final double size;

  const TenantAvatar(this.tenant, {super.key, this.size = 40});

  @override
  State<TenantAvatar> createState() => _TenantAvatarState();
}

class _TenantAvatarState extends State<TenantAvatar> {
  Future<Uint8List>? _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TenantAvatar old) {
    super.didUpdateWidget(old);
    if (old.tenant.photoId != widget.tenant.photoId) _load();
  }

  void _load() {
    final id = widget.tenant.photoId;
    _photo = id == null
        ? null
        : (context.read<Store>().files.get(id)..ignore());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _photo,
    builder: (context, snap) => ClipRRect(
      borderRadius: BorderRadius.circular(widget.size),
      child: snap.data != null && _photo != null
          ? Image.memory(
              snap.data!,
              width: widget.size,
              height: widget.size,
              fit: BoxFit.cover,
              cacheWidth: (widget.size * MediaQuery.devicePixelRatioOf(context))
                  .round(),
              errorBuilder: (_, _, _) => _letter(),
            )
          : _letter(),
    ),
  );

  /// Each person keeps one quiet colour wherever they show up.
  static const _tints = [
    Color(0xFFE4DCD5),
    Color(0xFFD9E3DC),
    Color(0xFFD8E1E8),
    Color(0xFFEBDDD2),
    Color(0xFFE3DDE8),
    Color(0xFFE9E3CC),
  ];

  Widget _letter() => SizedBox.square(
    dimension: widget.size,
    child: ColoredBox(
      color:
          _tints[widget.tenant.id.codeUnits.fold(0, (a, c) => a + c) %
              _tints.length],
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: Txt.b(
            widget.tenant.name.trim().characters.take(1).string,
            size: widget.size * 0.42,
          ),
        ),
      ),
    ),
  );
}

/// A small label with a figure under it.
class Figure extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final double size;

  const Figure(
    this.label,
    this.value, {
    super.key,
    this.color = AppColors.ink,
    this.size = AppText.section,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Txt.sub(label, maxLines: 1),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Txt.b(value, size: size, color: color, height: 1.35),
      ),
    ],
  );
}

/// Label on the left, value on the right.
class Fact extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final bool bold;

  const Fact(
    this.label,
    this.value, {
    super.key,
    this.color = AppColors.ink,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 2, child: Txt(label, color: AppColors.ink2)),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Txt(
            value,
            align: TextAlign.right,
            color: color,
            weight: bold ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );
}

/// A thing or a person, and what it comes to.
class LedgerRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String detail;
  final String? value;
  final Color valueColor;

  /// Under the value: which way it goes, or how it stands.
  final String? valueDetail;
  final Widget? trailing;
  final Color color;
  final VoidCallback? onTap;

  const LedgerRow({
    super.key,
    this.leading,
    required this.title,
    this.detail = '',
    this.value,
    this.valueColor = AppColors.ink,
    this.valueDetail,
    this.trailing,
    this.color = AppColors.ink,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: BoxConstraints(minHeight: isDesktop ? 56 : 60),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(title, size: AppText.bodyLg, color: color, maxLines: 2),
                if (detail.isNotEmpty)
                  Txt.sub(
                    detail,
                    size: AppText.label,
                    maxLines: 2,
                    height: 1.35,
                  ),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Txt.b(
                      value!,
                      size: AppText.bodyLg,
                      color: valueColor,
                    ),
                  ),
                  if (valueDetail != null)
                    Txt.sub(
                      valueDetail!,
                      size: AppText.label,
                      align: TextAlign.right,
                      maxLines: 2,
                    ),
                ],
              ),
            ),
          ],
          ?trailing,
        ],
      ),
    );
    return onTap == null ? row : Tap(onTap: onTap, wash: true, child: row);
  }
}

/// Points on, at the end of a row that opens something.
const rowArrow = Padding(
  padding: EdgeInsets.only(left: 8),
  child: Icon(
    LucideIcons.chevronRight,
    size: AppIcon.s18,
    color: AppColors.ink3,
  ),
);

/// ‹ month › in a row, either side dead at its end.
class MonthRow extends StatelessWidget {
  final String text;
  final VoidCallback? onBack;
  final VoidCallback? onNext;

  const MonthRow(this.text, {super.key, this.onBack, this.onNext});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 7),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.soft,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Row(
      children: [
        IconTap(LucideIcons.chevronLeft, label: 'আগেরটি', onTap: onBack),
        Expanded(
          child: Txt(text, size: AppText.bodyLg, align: TextAlign.center),
        ),
        IconTap(LucideIcons.chevronRight, label: 'পরেরটি', onTap: onNext),
      ],
    ),
  );
}

/// A small whole number, changed with − and +.
class CountRow extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const CountRow(
    this.label,
    this.value, {
    super.key,
    this.min = 1,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Txt(label, size: AppText.bodyLg)),
        IconTap(
          LucideIcons.minus,
          label: '$label কমান',
          color: AppColors.green,
          onTap: value <= min ? null : () => onChanged(value - 1),
        ),
        SizedBox(
          width: 40,
          child: Txt.b(
            bn(value),
            size: AppText.section,
            align: TextAlign.center,
          ),
        ),
        IconTap(
          LucideIcons.plus,
          label: '$label বাড়ান',
          color: AppColors.green,
          onTap: value >= max ? null : () => onChanged(value + 1),
        ),
      ],
    ),
  );
}

/// Optional fields folded under one line until they are wanted.
class FoldCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final bool open;
  final VoidCallback onTap;
  final List<Widget> rows;

  const FoldCard({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.open,
    required this.onTap,
    required this.rows,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            expanded: open,
            child: Tap(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(icon, size: AppIcon.s18, color: AppColors.ink2),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(title, size: AppText.bodyLg),
                          Txt.sub(detail, size: AppText.label, height: 1.35),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      open ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                      size: AppIcon.s18,
                      color: AppColors.ink3,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: RowList(rows: rows),
            ),
        ],
      ),
    ),
  );
}

class SheetHead extends StatelessWidget {
  final String title;
  final String detail;

  const SheetHead(this.title, this.detail, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(title),
        const SizedBox(height: 4),
        Txt(detail, color: AppColors.ink2, height: 1.4),
      ],
    ),
  );
}

/// The line over a form's button that says what is wrong.
class FormError extends StatelessWidget {
  final String? text;

  const FormError(this.text, {super.key});

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox(height: 20)
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Semantics(
            liveRegion: true,
            child: Txt(text!, color: AppColors.red),
          ),
        );
}

/// A row with a switch.
class SwitchRow extends StatelessWidget {
  final String title;
  final String? detail;
  final bool on;
  final ValueChanged<bool> onChanged;

  const SwitchRow(
    this.title, {
    super.key,
    this.detail,
    required this.on,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(title, size: AppText.bodyLg),
              if (detail != null)
                Txt.sub(detail!, size: AppText.label, height: 1.35),
            ],
          ),
        ),
        Semantics(
          label: title,
          child: Switch(value: on, onChanged: onChanged),
        ),
      ],
    ),
  );
}

/// One quiet line where a list would be.
class EmptyLine extends StatelessWidget {
  final String text;

  const EmptyLine(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Txt(text, color: AppColors.ink2, height: 1.45),
  );
}

Future<String?> pickDate(
  BuildContext context,
  String current, {
  bool future = false,
}) async {
  final now = DateTime.parse(todayStr());
  final last = future ? DateTime(now.year + 15) : now;
  var start = DateTime.parse(current);
  if (start.isAfter(last)) start = last;
  final d = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(1990),
    lastDate: last,
  );
  return d == null ? null : ymd(d);
}
