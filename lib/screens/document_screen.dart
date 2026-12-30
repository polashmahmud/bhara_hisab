import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../data/store.dart';
import '../models.dart';
import '../platform.dart';
import '../theme.dart';
import '../widgets/parts.dart';

/// A tenant's picture or PDF, fetched the first time.
Future<void> openDocument(BuildContext context, Document d) {
  if (!isDesktop) return openPage(context, DocumentScreen(d));
  final files = context.read<Store>().files;
  return openPage(
    context,
    FileScreen(
      title: d.name,
      fileName: _fileName(d.name, d.isPdf ? 'pdf' : 'jpg'),
      pdf: d.isPdf,
      load: () async => (await files.get(d.fileId)).readAsBytes(),
    ),
  );
}

/// Makes a PDF. A phone opens its share sheet, naming the file [shareName];
/// a window shows it under [title], to print or save.
Future<void> openPdf(
  BuildContext context,
  String title,
  String shareName,
  Future<Uint8List> Function() make,
) async {
  if (isDesktop) {
    return openPage(
      context,
      FileScreen(
        title: title,
        fileName: _fileName(title, 'pdf'),
        pdf: true,
        load: make,
      ),
    );
  }
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Printing.sharePdf(bytes: await make(), filename: shareName);
  } catch (e) {
    debugPrint('pdf: $e');
    showToast(messenger, 'PDF তৈরি করা যায়নি');
  }
}

/// Without what Windows does not allow in a name.
String _fileName(String title, String ending) {
  final name = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').trim();
  return '${name.isEmpty ? 'file' : name}.$ending';
}

/// A picture or PDF in a window, with print and save.
class FileScreen extends StatefulWidget {
  final String title;
  final String fileName;
  final bool pdf;
  final Future<Uint8List> Function() load;

  const FileScreen({
    super.key,
    required this.title,
    required this.fileName,
    required this.pdf,
    required this.load,
  });

  @override
  State<FileScreen> createState() => _FileScreenState();
}

class _FileScreenState extends State<FileScreen> {
  late Future<Uint8List> _bytes = widget.load();

  Future<void> _save(Uint8List bytes) async {
    final messenger = ScaffoldMessenger.of(context);
    final ending = widget.pdf ? 'pdf' : 'jpg';
    try {
      final to = await FilePicker.saveFile(
        fileName: widget.fileName,
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: [ending],
      );
      if (to == null) return;
      showToast(
        messenger,
        'সেভ হয়েছে',
        action: ('খুলুন', () => launchUrl(to)),
      );
    } on FileSystemException catch (e) {
      debugPrint('save: $e');
      showToast(messenger, 'সেভ করা যায়নি। অন্য জায়গায় চেষ্টা করুন।');
    }
  }

  Future<void> _print(Uint8List bytes) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Printing.layoutPdf(
        name: widget.title,
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      debugPrint('print: $e');
      showToast(messenger, 'প্রিন্ট করা যায়নি');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, snap) {
      final bytes = snap.data;
      return Scaffold(
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 18, 20, 12),
              child: Row(
                children: [
                  IconTap(
                    LucideIcons.arrowLeft,
                    label: 'ফিরুন',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Txt.b(
                      widget.title,
                      size: AppText.display,
                      maxLines: 1,
                    ),
                  ),
                  if (bytes != null) ...[
                    if (widget.pdf) ...[
                      AppButton(
                        'প্রিন্ট',
                        icon: LucideIcons.printer,
                        kind: ButtonKind.soft,
                        small: true,
                        onTap: () => _print(bytes),
                      ),
                      const SizedBox(width: 8),
                    ],
                    AppButton(
                      'সেভ করুন',
                      key: const ValueKey('file_save'),
                      icon: LucideIcons.download,
                      small: true,
                      onTap: () => _save(bytes),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(child: _body(snap)),
          ],
        ),
      );
    },
  );

  Widget _body(AsyncSnapshot<Uint8List> snap) => switch (snap) {
    AsyncSnapshot(data: final bytes?) =>
      widget.pdf
          ? PdfPreview(
              build: (_) => bytes,
              useActions: false,
              maxPageWidth: 760,
              scrollViewDecoration: const BoxDecoration(color: AppColors.soft),
            )
          : InteractiveViewer(
              maxScale: 6,
              child: Center(child: Image.memory(bytes)),
            ),
    AsyncSnapshot(error: final e?) => Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Txt(
            e is ApiException ? e.message : 'ফাইলটি খোলা যায়নি।',
            align: TextAlign.center,
            color: AppColors.ink2,
          ),
          const SizedBox(height: 16),
          AppButton(
            'আবার চেষ্টা করুন',
            kind: ButtonKind.soft,
            small: true,
            onTap: () => setState(() => _bytes = widget.load()),
          ),
        ],
      ),
    ),
    _ => const Center(child: CircularProgressIndicator(color: AppColors.green)),
  };
}

/// A tenant's picture or PDF on a phone.
class DocumentScreen extends StatefulWidget {
  final Document doc;

  const DocumentScreen(this.doc, {super.key});

  @override
  State<DocumentScreen> createState() => _DocumentScreenState();
}

class _DocumentScreenState extends State<DocumentScreen> {
  late Future<File> _file = _load();

  Future<File> _load() => context.read<Store>().files.get(widget.doc.fileId);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Row(
            children: [
              IconTap(
                LucideIcons.arrowLeft,
                label: 'ফিরুন',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Txt.b(
                  widget.doc.name,
                  size: AppText.bodyLg,
                  maxLines: 1,
                  align: TextAlign.center,
                ),
              ),
              const SizedBox(width: 44),
            ],
          ),
          Expanded(
            child: FutureBuilder<File>(
              future: _file,
              builder: (context, snap) => switch (snap) {
                AsyncSnapshot(data: final file?) =>
                  widget.doc.isPdf
                      ? PdfPreview(
                          build: (_) => file.readAsBytes(),
                          canChangePageFormat: false,
                          canChangeOrientation: false,
                          canDebug: false,
                          pdfFileName: '${widget.doc.id}.pdf',
                        )
                      : InteractiveViewer(
                          maxScale: 6,
                          child: Center(child: Image.file(file)),
                        ),
                AsyncSnapshot(error: final e?) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Txt(
                          e is ApiException ? e.message : 'ফাইলটি খোলা যায়নি।',
                          align: TextAlign.center,
                          color: AppColors.ink2,
                        ),
                        const SizedBox(height: 16),
                        AppButton(
                          'আবার চেষ্টা করুন',
                          kind: ButtonKind.soft,
                          onTap: () => setState(() => _file = _load()),
                        ),
                      ],
                    ),
                  ),
                ),
                _ => const Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                ),
              },
            ),
          ),
        ],
      ),
    ),
  );
}
