import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../platform.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../services/contact.dart';
import '../util/rent_text.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// The bill or receipt for a month, ready to edit and send.
Future<void> openMessageSheet(
  BuildContext context,
  String tenantId,
  String month,
) async {
  final s = context.read<Store>();
  final b = s.book(tenantId);
  if (b == null) return;
  final text = rentMessage(
    b,
    month,
    building: s.property(b.tenant.propertyId)?.name,
  );
  await showAppSheet<void>(context, (_) => _MessageForm(b.tenant, text));
}

class _MessageForm extends StatefulWidget {
  final Tenant tenant;
  final String text;

  const _MessageForm(this.tenant, this.text);

  @override
  State<_MessageForm> createState() => _MessageFormState();
}

class _MessageFormState extends State<_MessageForm> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final phone = widget.tenant.phone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHead(
          'মেসেজ পাঠান',
          phone.isEmpty
              ? '${widget.tenant.name}-এর মোবাইল নম্বর লেখা নেই। কপি করে পাঠান।'
              : '${widget.tenant.name} · ${bn(phone)}',
        ),
        SoftBox(
          child: TextField(
            controller: _text,
            maxLines: null,
            style: const TextStyle(fontSize: AppText.body, height: 1.5),
            decoration: bareInput(null)
                .copyWith(contentPadding: const EdgeInsets.all(16)),
          ),
        ),
        const SizedBox(height: 16),
        if (phone.isNotEmpty) ...[
          AppButton(
            'হোয়াটসঅ্যাপে পাঠান',
            icon: LucideIcons.messageCircle,
            onTap: () => sendWhatsApp(context, phone, _text.text),
          ),
          const SizedBox(height: 8),
          if (!isDesktop) ...[
            AppButton(
              'এসএমএসে পাঠান',
              icon: LucideIcons.send,
              kind: ButtonKind.soft,
              onTap: () => sendSms(context, phone, _text.text),
            ),
            const SizedBox(height: 8),
          ],
        ],
        AppButton(
          'কপি করুন',
          icon: LucideIcons.copy,
          kind: ButtonKind.soft,
          onTap: () => copyText(context, _text.text, 'কপি হয়েছে'),
        ),
      ],
    );
  }
}
