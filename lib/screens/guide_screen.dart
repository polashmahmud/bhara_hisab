import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../platform.dart';
import '../theme.dart';
import '../widgets/guide_parts.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// How to do each everyday job, one card a job.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const _jobs = [
    (
      LucideIcons.building2,
      'ভবন ও ফ্ল্যাট',
      [
        '“ভবন” পাতায় “ভবন যোগ করুন” চাপুন।',
        'নাম, কয় তলা আর প্রতি তলায় কয়টি ফ্ল্যাট দিন। তালিকা নিজে থেকে তৈরি হবে।',
      ],
    ),
    (
      LucideIcons.userPlus,
      'নতুন ভাড়াটিয়া',
      [
        '“ভবন” পাতায় খালি ফ্ল্যাটে চাপুন, অথবা “ভাড়াটিয়া” পাতার + চাপুন।',
        'চারটি ধাপে ছবি ও নাম, ভবন ও ফ্ল্যাট, ভাড়া আর চার্জ দিন।',
        'এনআইডি, পেশা বা চুক্তির মেয়াদ রাখতে চাইলে পরে ভাড়াটিয়ার পাতার এডিট থেকে দিন।',
      ],
    ),
    (
      LucideIcons.banknote,
      'ভাড়া আদায়',
      [
        'ভাড়াটিয়ার নামে চাপ দিয়ে “ভাড়া আদায়” চাপুন।',
        'কত দিলেন লিখুন। কম দিলে বাকিটা বকেয়া থাকবে।',
        'কয়েকজনের ভাড়া একবারে লিখতে “একসাথে আদায়” চাপুন।',
      ],
    ),
    (
      LucideIcons.gauge,
      'মিটারের বিল',
      [
        'মিটারের চার্জ থাকলে ভাড়াটিয়ার পাতায় “রিডিং বাকি” দেখাবে, তাতে চাপুন।',
        'আগের আর এখনকার রিডিং লিখুন। বিল হিসাব হয়ে ভাড়ার সাথে যোগ হবে।',
      ],
    ),
    (
      LucideIcons.trendingUp,
      'ভাড়া বাড়ানো',
      [
        'ভাড়াটিয়ার পাতায় “ভাড়া বদলান” চাপুন।',
        'কোন মাস থেকে কত, লিখুন। আগের মাসের হিসাব বদলাবে না।',
      ],
    ),
    (
      LucideIcons.logOut,
      'ভাড়াটিয়া চলে গেলে',
      [
        'ভাড়াটিয়ার পাতার নিচে “চলে গেছেন” চাপুন। ফ্ল্যাট খালি হবে, হিসাব থেকে যাবে।',
        'মুছে ফেললে পুরো হিসাবও মুছে যায়, তাই ভুলে যোগ করলেই কেবল মুছুন।',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) => SubPage(
    title: 'কীভাবে ব্যবহার করবেন',
    children: [
      for (final (icon, title, steps) in _jobs)
        _Job(icon, title, NumberedSteps(steps)),
      const _Job(LucideIcons.receiptText, 'চার্জ টেমপ্লেট', TemplateHelp()),
      if (isDesktop)
        const _Job(LucideIcons.keyboard, 'কিবোর্ড ও মাউস', _Keys()),
    ],
  );
}

class _Job extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget body;

  const _Job(this.icon, this.title, this.body);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 36),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconTile(icon),
            const SizedBox(width: 12),
            Expanded(child: Txt.b(title, size: AppText.section)),
          ],
        ),
        const SizedBox(height: 14),
        body,
      ],
    ),
  );
}

class _Keys extends StatelessWidget {
  const _Keys();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      // A browser keeps these for itself.
      if (!kIsWeb) ...[
        Fact('Ctrl + 1, 2, 3, 4', 'ভাড়াটিয়া, ভবন, রিপোর্ট, সেটিং'),
        Fact('Ctrl + N', 'নতুন ভাড়াটিয়া'),
        Fact('F5', 'সার্ভারের সাথে মিলিয়ে নিন'),
      ],
      Fact('Ctrl + F', 'ভাড়াটিয়া খুঁজুন'),
      Fact('Enter', 'ফর্মের মূল বাটন'),
      Fact('Esc', 'বন্ধ করুন বা ফিরুন'),
      Fact('ভাড়াটিয়ার নামে ডান ক্লিক', 'আদায়, এডিট, মুছে ফেলা'),
    ],
  );
}
