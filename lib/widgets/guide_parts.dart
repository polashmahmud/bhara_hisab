import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/fmt.dart';
import 'parts.dart';

/// A step's number in a circle.
class StepNumber extends StatelessWidget {
  final int number;
  final double size;

  const StepNumber(this.number, {super.key, this.size = 24});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(color: AppColors.soft, shape: BoxShape.circle),
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: Txt.b(bn(number), size: size * 0.5, color: AppColors.ink2),
        ),
      ),
    ),
  );
}

/// What to do, in order.
class NumberedSteps extends StatelessWidget {
  final List<String> steps;

  const NumberedSteps(this.steps, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, text) in steps.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StepNumber(i + 1),
              const SizedBox(width: 10),
              Expanded(child: Txt(text, color: AppColors.ink2, height: 1.45)),
            ],
          ),
        ),
    ],
  );
}

/// What charge templates are for and how they are used.
class TemplateHelp extends StatelessWidget {
  const TemplateHelp({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt(
        'বিদ্যুৎ, পানি বা সার্ভিস চার্জ একবার লিখে রাখুন, প্রতি ভাড়াটিয়ার জন্য বারবার লিখতে হবে না। একেই বলে চার্জ টেমপ্লেট।',
        color: AppColors.ink2,
        height: 1.45,
      ),
      SizedBox(height: 14),
      TemplateSteps(),
    ],
  );
}

class TemplateSteps extends StatelessWidget {
  const TemplateSteps({super.key});

  @override
  Widget build(BuildContext context) => const NumberedSteps([
    'চার্জের নাম আর টাকা লিখুন। যেমন: পানি, মাসে ৳ ৫০০।',
    'মিটার থাকলে “মিটার দেখে” বেছে প্রতি ইউনিটের দাম দিন।',
    'নতুন ভাড়াটিয়া যোগের সময় চার্জটিতে টিক দিন। প্রতি মাসের ভাড়ার সাথে যোগ হবে।',
  ]);
}
