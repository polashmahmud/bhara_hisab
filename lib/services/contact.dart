import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../util/fmt.dart';
import '../widgets/parts.dart';

String _digits(String phone) =>
    bnToEn(phone).replaceAll(RegExp(r'[^0-9+]'), '');

/// WhatsApp wants the country code and no plus.
String waNumber(String phone) {
  final p = _digits(phone);
  if (p.startsWith('+')) return p.substring(1);
  if (p.startsWith('880')) return p;
  return '880${p.startsWith('0') ? p.substring(1) : p}';
}

Future<void> call(BuildContext context, String phone) => _open(
  context,
  Uri(scheme: 'tel', path: _digits(phone)),
  'ফোন অ্যাপ খোলা যায়নি',
);

Future<void> sendSms(BuildContext context, String phone, String body) => _open(
  context,
  // Written out: a query map would turn spaces into plus signs.
  Uri.parse('sms:${_digits(phone)}?body=${Uri.encodeComponent(body)}'),
  'মেসেজ অ্যাপ খোলা যায়নি',
);

Future<void> sendWhatsApp(BuildContext context, String phone, String body) =>
    _open(
      context,
      Uri.parse(
        'https://wa.me/${waNumber(phone)}?text=${Uri.encodeComponent(body)}',
      ),
      'হোয়াটসঅ্যাপ খোলা যায়নি',
    );

Future<void> _open(BuildContext context, Uri uri, String failed) async {
  final messenger = ScaffoldMessenger.of(context);
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('launch: $e');
  }
  if (!ok) showToast(messenger, failed);
}
