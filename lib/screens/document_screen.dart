import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../data/api.dart';
import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/parts.dart';

/// Shows a picture or PDF, fetching it the first time.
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
                          kind: ButtonKind.outline,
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
