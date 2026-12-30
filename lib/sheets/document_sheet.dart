import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../data/store.dart';
import '../models.dart';
import '../platform.dart';
import '../screens/tenant_form.dart' show takeImage;
import '../services/pictures.dart';
import '../theme.dart';
import '../util/fmt.dart';
import '../widgets/parts.dart';
import '../widgets/tenant_parts.dart';

/// The server takes no more than this.
const _maxBytes = 10 * 1024 * 1024;

Future<void> openDocumentSheet(BuildContext context, String tenantId) =>
    showAppSheet<void>(context, (_) => _DocumentForm(tenantId));

class _DocumentForm extends StatefulWidget {
  final String tenantId;

  const _DocumentForm(this.tenantId);

  @override
  State<_DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<_DocumentForm> {
  late final _store = context.read<Store>();
  final _name = TextEditingController();
  String _type = documentTypes.first;
  String? _expiry;
  Uint8List? _bytes;
  bool _pdf = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// From the camera or gallery of a phone, or a file on a computer.
  Future<void> _image([ImageSource? source]) async {
    final messenger = ScaffoldMessenger.of(context);
    final bytes = source == null
        ? await pickPicture(messenger)
        : await takeImage(messenger, source);
    if (bytes == null || !mounted) return;
    setState(() {
      _bytes = bytes;
      _pdf = false;
      _error = null;
    });
  }

  Future<void> _pickPdf() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      final file = res.firstOrNull;
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        final ok = bytes.length <= _maxBytes;
        _error = ok ? null : 'PDF ১০ মেগাবাইটের কম হতে হবে';
        if (!ok) return;
        _bytes = bytes;
        _pdf = true;
        if (_name.text.isEmpty) {
          _name.text = file.name.replaceFirst(
            RegExp(r'\.pdf$', caseSensitive: false),
            '',
          );
        }
      });
    } catch (e) {
      debugPrint('pdf: $e');
      if (mounted) setState(() => _error = 'ফাইলটি খোলা যায়নি');
    }
  }

  Future<void> _save() async {
    final bytes = _bytes;
    if (bytes == null) {
      setState(() => _error = 'ছবি বা PDF দিন');
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final id = await _store.addFile(bytes);
    await _store.saveDocument(
      Document(
        id: Store.newId(),
        tenantId: widget.tenantId,
        type: _type,
        name: _name.text.trim().isEmpty ? _type : _name.text.trim(),
        fileId: id,
        mime: _pdf ? 'application/pdf' : 'image/jpeg',
        size: bytes.length,
        expiry: _expiry,
      ),
    );
    nav.pop();
    showToast(messenger, 'নথি রাখা হয়েছে');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHead(
        'নতুন নথি',
        'ছবি বা PDF। শুধু আপনার অ্যাকাউন্ট থেকেই দেখা যাবে।',
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in documentTypes)
            AppChip(t, on: _type == t, onTap: () => setState(() => _type = t)),
        ],
      ),
      const SizedBox(height: 12),
      if (_bytes case final bytes?)
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: _pdf
              ? const SizedBox(
                  height: 96,
                  child: ColoredBox(
                    color: AppColors.posSoft,
                    child: Icon(
                      LucideIcons.fileCheck,
                      size: 40,
                      color: AppColors.green,
                    ),
                  ),
                )
              : Image.memory(bytes, height: 180, fit: BoxFit.cover),
        ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final (i, (icon, text, onTap)) in [
            if (isDesktop) ...[
              (LucideIcons.image, 'ছবি বাছুন', _image),
              (LucideIcons.fileText, 'PDF বাছুন', _pickPdf),
            ] else ...[
              (
                LucideIcons.camera,
                'ক্যামেরা',
                () => _image(ImageSource.camera),
              ),
              (
                LucideIcons.image,
                'গ্যালারি',
                () => _image(ImageSource.gallery),
              ),
              (LucideIcons.fileText, 'PDF', _pickPdf),
            ],
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Tap(
                onTap: onTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.soft,
                    borderRadius: BorderRadius.circular(AppRadius.tile),
                  ),
                  child: Column(
                    children: [
                      Icon(icon, size: AppIcon.s20, color: AppColors.ink2),
                      const SizedBox(height: 4),
                      Txt(text, size: AppText.label, maxLines: 1),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 12),
      RowList(
        rows: [
          FieldRow('নাম', _name, hint: _type),
          DateRow(
            'মেয়াদ শেষ',
            _expiry == null ? 'ঐচ্ছিক' : dmy(_expiry!),
            onClear: _expiry == null
                ? null
                : () => setState(() => _expiry = null),
            onTap: () async {
              final d = await pickDate(
                context,
                _expiry ?? _store.today,
                future: true,
              );
              if (d != null && mounted) setState(() => _expiry = d);
            },
          ),
        ],
      ),
      FormError(_error),
      AppButton('নথি রাখুন', busy: _busy, onTap: _save),
    ],
  );
}
