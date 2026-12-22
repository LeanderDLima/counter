import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'seats.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

/// A paper backup: every card's name and barcode (and PINs), ready to print
/// and keep in a drawer. Made on the phone.
Future<void> printBackup(BuildContext context, Store store) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('PRINTABLE BACKUP', style: pixel(13)),
      content: Text(
          'A PDF with every card\'s barcode, name, balance and PIN. Anyone holding the paper can use '
          'those PINs, so keep it somewhere safe. Vault cards are left out.',
          style: ui(14, color: Pal.muted, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Make PDF')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    final bytes = await working(context, '> PRINTING…', () => _build(store));
    final now = DateTime.now();
    final uri = await FilePicker.saveFile(
      fileName: 'COUNTER-printout-${now.year}-${two(now.month)}-${two(now.day)}.pdf',
      bytes: bytes,
    );
    if (uri != null && context.mounted) {
      say(context, '> PRINTED TO PDF. OPEN IT TO PRINT FOR REAL.');
    }
  } catch (_) {
    if (context.mounted) {
      say(context, '> COULDN\'T MAKE THE PDF. TRY AGAIN.');
    }
  }
}

Future<Uint8List> _build(Store store) async {
  final cards = store.all.where((c) => c.data['vault'] != true && c.code.isNotEmpty).toList()
    ..sort((a, b) => a.type.compareTo(b.type));
  final doc = pw.Document(title: 'COUNTER printout', author: 'COUNTER');
  final now = DateTime.now();
  pw.Widget cell(CardItem c) {
    final pin = c.s('pin');
    final lines = <String>[
      typeOf(c.type).label + (c.type == 'ticket' ? ' · ${ticketKindOf(c).label}' : ''),
      plainMoney(summaryOf(c)),
      if (pin.isNotEmpty) 'PIN $pin',
      if (c.note.isNotEmpty) c.note,
    ];
    pw.Widget draw(TicketCode x) {
      final square = isSquare(x.format);
      try {
        return pw.Column(children: [
          pw.BarcodeWidget(
            barcode: barcodeFor(x.format),
            data: x.code,
            width: square ? 90 : 200,
            height: square ? 90 : 50,
            drawText: !square,
            textStyle: const pw.TextStyle(fontSize: 8),
          ),
          if (square) ...[
            pw.SizedBox(height: 4),
            pw.Text(x.code, style: const pw.TextStyle(fontSize: 7)),
          ],
        ]);
      } catch (_) {
        return pw.Text(x.code, style: const pw.TextStyle(fontSize: 12));
      }
    }

    // a group ticket prints everyone's code
    final code = pw.Wrap(spacing: 14, runSpacing: 10, children: [for (final x in codesOf(c)) draw(x)]);
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey600, width: 0.8),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(children: [
          pw.Container(width: 10, height: 10, color: PdfColor.fromInt(c.color)),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: pw.Text(c.name, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          ),
        ]),
        pw.SizedBox(height: 4),
        for (final l in lines) pw.Text(l, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey800)),
        pw.SizedBox(height: 8),
        pw.Center(child: code),
      ]),
    );
  }

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    header: (ctx) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Row(children: [
        pw.Text('COUNTER', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.Spacer(),
        pw.Text('Printed ${dateLabel(now)} ${now.year} · ${cards.length} cards · keep this private',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ]),
    ),
    build: (ctx) => [
      pw.GridView(
        crossAxisCount: 2,
        childAspectRatio: 1.35,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        children: [for (final c in cards) cell(c)],
      ),
    ],
  ));
  return doc.save();
}
