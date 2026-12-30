import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/fmt.dart';
import 'parts.dart';

/// Red is owed, green is paid up, even is neither.
enum HeroTone { owe, clear, even }

/// The one coloured card on a page: a rent slip, with what matters most on it
/// and the next thing to do on its stub.
class HeroCard extends StatelessWidget {
  final HeroTone tone;
  final String label;

  /// The big figure; [title] stands in when there is none.
  final double? amount;
  final String? title;
  final String? detail;
  final Widget? corner;
  final List<Widget> children;
  final List<Widget> stub;

  /// Smaller, for over the list beside a tenant.
  final bool compact;

  const HeroCard({
    super.key,
    this.tone = HeroTone.even,
    required this.label,
    this.amount,
    this.title,
    this.detail,
    this.corner,
    this.children = const [],
    this.stub = const [],
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (wash, ink) = switch (tone) {
      HeroTone.owe => (AppColors.redSoft, AppColors.red),
      HeroTone.clear => (AppColors.posSoft, AppColors.pos),
      HeroTone.even => (AppColors.even, AppColors.ink),
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: ColoredBox(
        color: wash,
        child: CustomPaint(
          painter: _Waves(ink.withValues(alpha: 0.09)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: compact
                    ? const EdgeInsets.fromLTRB(18, 14, 18, 16)
                    : const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Txt(label, color: AppColors.ink2),
                              if (amount case final v?)
                                BigMoney(
                                  v,
                                  color: ink,
                                  size: compact
                                      ? AppText.pageTitle
                                      : AppText.hero,
                                )
                              else if (title != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Txt.b(
                                    title!,
                                    size: compact
                                        ? AppText.display
                                        : AppText.pageTitle,
                                    color: ink,
                                    height: 1.25,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (corner != null) ...[
                          const SizedBox(width: 12),
                          corner!,
                        ],
                      ],
                    ),
                    if (detail != null)
                      Txt(detail!, color: AppColors.ink2, height: 1.4),
                    ...children,
                  ],
                ),
              ),
              if (stub.isNotEmpty) ...[
                SizedBox(
                  height: 18,
                  child: CustomPaint(
                    painter: _Tear(ink.withValues(alpha: 0.3)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
                  child: Wrap(spacing: 8, runSpacing: 8, children: stub),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A large amount: light digits, with the sign and paisa smaller beside them.
class BigMoney extends StatelessWidget {
  final double value;
  final Color color;
  final double size;

  const BigMoney(
    this.value, {
    super.key,
    this.color = AppColors.ink,
    this.size = AppText.hero,
  });

  @override
  Widget build(BuildContext context) {
    final text = tk(value);
    final at = text.indexOf('৳') + 1;
    final dot = text.indexOf('.');
    final small = TextStyle(fontSize: size * 0.5);
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            style: TextStyle(fontSize: size, height: 1.25, color: color),
            children: [
              TextSpan(text: text.substring(0, at), style: small),
              TextSpan(text: text.substring(at, dot < 0 ? null : dot)),
              if (dot > 0) TextSpan(text: text.substring(dot), style: small),
            ],
          ),
          maxLines: 1,
        ),
      ),
    );
  }
}

/// The dashed line a stub is torn along, with a notch at either end.
class _Tear extends CustomPainter {
  final Color color;

  const _Tear(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final hole = Paint()..color = AppColors.page;
    canvas
      ..drawCircle(Offset(0, y), 9, hole)
      ..drawCircle(Offset(size.width, y), 9, hole);
    final dash = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 18.0; x < size.width - 18; x += 7) {
      canvas.drawLine(Offset(x, y), Offset(x + 3.5, y), dash);
    }
  }

  @override
  bool shouldRepaint(_Tear old) => old.color != color;
}

/// Faint lines like those printed on a cheque, kept to the top corner so they
/// never run behind the figures below.
class _Waves extends CustomPainter {
  final Color color;

  const _Waves(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final from = size.width * 0.5;
    final pen = Paint()
      ..shader = LinearGradient(colors: [color.withValues(alpha: 0), color])
          .createShader(Rect.fromLTRB(from, 0, size.width, 100))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final path = Path();
      for (var x = from; x <= size.width + 4; x += 4) {
        final t = (x - from) / (size.width - from);
        final y = 58 - 34 * t + math.sin(t * 6 + i * 0.22) * 12 * t + i * 5 * t;
        x == from ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(_Waves old) => old.color != color;
}

/// White paper with torn edges, lying on the page.
class Receipt extends StatelessWidget {
  final List<Widget> children;

  const Receipt({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.soft,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: ClipPath(
      clipper: const _Torn(),
      child: Container(
        color: AppColors.raised,
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class _Torn extends CustomClipper<Path> {
  const _Torn();

  @override
  Path getClip(Size size) {
    const deep = 5.0;
    final n = (size.width / 10).round();
    final step = size.width / n;
    final p = Path()..moveTo(0, deep);
    for (var i = 0; i < n; i++) {
      p
        ..lineTo(step * (i + 0.5), 0)
        ..lineTo(step * (i + 1), deep);
    }
    p.lineTo(size.width, size.height - deep);
    for (var i = n; i > 0; i--) {
      p
        ..lineTo(step * (i - 0.5), size.height)
        ..lineTo(step * (i - 1), size.height - deep);
    }
    return p..close();
  }

  @override
  bool shouldReclip(_Torn old) => false;
}

/// Nothing here yet: a drawing, a line or two and what to do about it.
class Empty extends StatelessWidget {
  final String title;
  final String detail;
  final List<Widget> actions;

  const Empty({
    super.key,
    required this.title,
    required this.detail,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
    child: Column(
      children: [
        const HouseDrawing(),
        const SizedBox(height: 20),
        Txt.b(title, size: AppText.section, align: TextAlign.center),
        const SizedBox(height: 6),
        Txt(
          detail,
          color: AppColors.ink2,
          height: 1.45,
          align: TextAlign.center,
        ),
        if (actions.isNotEmpty) const SizedBox(height: 20),
        ...actions,
      ],
    ),
  );
}

/// A small street in one pen line with a few patches of colour.
class HouseDrawing extends StatelessWidget {
  const HouseDrawing({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: SizedBox(
      width: 190,
      height: 130,
      child: CustomPaint(painter: _Street()),
    ),
  );
}

class _Street extends CustomPainter {
  const _Street();

  @override
  void paint(Canvas canvas, Size size) {
    Paint fill(int c) => Paint()..color = Color(c);
    final pen = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Colour first, a little off the lines.
    canvas
      ..drawOval(const Rect.fromLTWH(30, 112, 134, 12), fill(0xFFF0DCC8))
      ..drawCircle(const Offset(160, 24), 10, fill(0xFFE8C798))
      ..drawRect(const Rect.fromLTWH(66, 26, 46, 86), fill(0xFFF0DCC8))
      ..drawPath(
        Path()
          ..moveTo(114, 78)
          ..lineTo(138, 58)
          ..lineTo(162, 78)
          ..close(),
        fill(0xFFDFB0A0),
      )
      ..drawOval(const Rect.fromLTWH(24, 66, 24, 32), fill(0xFFC9CFBB));

    // The block of flats, its windows and door.
    canvas
      ..drawRect(const Rect.fromLTWH(62, 22, 46, 92), pen)
      ..drawLine(const Offset(58, 22), const Offset(112, 22), pen);
    for (final y in [34.0, 54.0, 74.0]) {
      for (final x in [70.0, 90.0]) {
        canvas.drawRect(Rect.fromLTWH(x, y, 10, 11), pen);
      }
    }
    canvas
      ..drawRect(const Rect.fromLTWH(79, 95, 12, 19), pen)
      // The house beside it.
      ..drawPath(
        Path()
          ..moveTo(108, 80)
          ..lineTo(136, 56)
          ..lineTo(164, 80)
          ..moveTo(114, 76)
          ..lineTo(114, 114)
          ..moveTo(158, 76)
          ..lineTo(158, 114),
        pen,
      )
      ..drawRect(const Rect.fromLTWH(122, 88, 11, 11), pen)
      ..drawRect(const Rect.fromLTWH(140, 92, 11, 22), pen)
      // A tree, the sun and the ground.
      ..drawOval(const Rect.fromLTWH(22, 62, 24, 34), pen)
      ..drawLine(const Offset(34, 80), const Offset(34, 114), pen)
      ..drawCircle(const Offset(158, 22), 10, pen)
      ..drawPath(
        Path()
          ..moveTo(6, 116)
          ..quadraticBezierTo(50, 111, 95, 114)
          ..quadraticBezierTo(140, 117, 184, 112),
        pen,
      );
  }

  @override
  bool shouldRepaint(_Street old) => false;
}
