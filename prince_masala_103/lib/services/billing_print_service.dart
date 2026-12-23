import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'dart:ui' as ui;
import '../models/sale.dart';

class BillingPrintService {
  static Future<bool> printBill(Sale sale) async {
    final customerName = sale.customer;
    final items = sale.items;
    final total = sale.total;
    final date = sale.date;
    // Shape complex scripts with Flutter before embedding them in the PDF.
    final labels = <String, pw.Widget>{};
    for (final name in items.map((item) => item.gujaratiName).toSet()) {
      labels[name] = await renderLabel(name, 210, 10);
    }
    final customer = RegExp(r'[\u0A80-\u0AFF]').hasMatch(customerName)
        ? await renderLabel('Customer: $customerName', 340, 12, left: true)
        : pw.Text('Customer: $customerName', style: pw.TextStyle(
            fontSize: 12, fontWeight: pw.FontWeight.bold));
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(maxPages: 100,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return <pw.Widget>[
              pw.Center(
                child: pw.Text(
                  'PRINCE MASALA',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),

              pw.SizedBox(height: 5),

              pw.Center(
                child: pw.Text(
                  'Spices & Dryfruits',
                  style: const pw.TextStyle(fontSize: 12),
                ),
              ),

              pw.SizedBox(height: 20),

              pw.Divider(),
              pw.Text('Bill: ${sale.number}', style: const pw.TextStyle(fontSize: 10)),

              pw.SizedBox(height: 12),

              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  customer,
                  pw.Text(
                    'Date: ${date.day}/'
                    '${date.month}/'
                    '${date.year}',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),

              pw.SizedBox(height: 20),

              pw.Table(
                border: pw.TableBorder.all(),
                columnWidths: {
                  0: const pw.FixedColumnWidth(35),
                  1: const pw.FlexColumnWidth(4),
                  2: const pw.FlexColumnWidth(1.2),
                  3: const pw.FlexColumnWidth(1.5),
                  4: const pw.FlexColumnWidth(1.8),
                },
                children: [
                  pw.TableRow(repeat: true,
                    children: [
                      _headerCell('No.'),
                      _headerCell('Item'),
                      _headerCell('Qty'),
                      _headerCell('Rate'),
                      _headerCell('Amount'),
                    ],
                  ),

                  ...items.asMap().entries.map((entry) {
                    final index = entry.key;
                    final item = entry.value;

                    return pw.TableRow(
                      children: [
                        _cell('${index + 1}'),

                        pw.Padding(
                          padding: const pw.EdgeInsets.all(6),
                          child: pw.Center(child: labels[item.gujaratiName]!),
                        ),

                        _cell('${item.quantity}'),

                        _cell('Rs. ${item.price.toStringAsFixed(2)}'),

                        _cell('Rs. ${item.amount.toStringAsFixed(2)}'),
                      ],
                    );
                  }),
                ],
              ),

              pw.SizedBox(height: 20),

              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  width: 230,
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(border: pw.Border.all()),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'TOTAL',
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),

                      pw.Text(
                        'Rs. ${total.toStringAsFixed(2)}',
                        style: pw.TextStyle(
                          fontSize: 14,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              pw.SizedBox(height: 24),

              pw.Center(
                child: pw.Text(
                  'Thank You',
                  style: const pw.TextStyle(fontSize: 11),
                ),
              ),
            ];
        },
      ),
    );

    final bytes = await pdf.save();
    return Printing.layoutPdf(
      name: 'Prince Masala ${sale.number}',
      onLayout: (format) async {
        return bytes;
      },
    );
  }

  static Future<pw.Widget> renderLabel(String text, double width, double size,
      {bool left = false}) async {
    const scale = 5.0; // 360 dpi at the original PDF size.
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textDirection: ui.TextDirection.ltr,
      textAlign: left ? ui.TextAlign.left : ui.TextAlign.center,
      fontFamily: 'NotoSansGujarati',
      fontSize: size * scale,
    ));
    builder.pushStyle(ui.TextStyle(color: const ui.Color(0xff000000)));
    builder.addText(text);
    final paragraph = builder.build();
    try {
      final pixels = (width * scale).floor();
      paragraph.layout(ui.ParagraphConstraints(width: pixels - 2 * scale));
      final height = (paragraph.height + 2 * scale).ceil();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
      canvas.drawParagraph(paragraph, const ui.Offset(scale, scale));
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(pixels, height);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) throw StateError('Unable to render bill label');
          return pw.Image(pw.MemoryImage(data.buffer.asUint8List(
              data.offsetInBytes, data.lengthInBytes)),
              width: width, height: height / scale);
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      paragraph.dispose();
    }
  }

  static pw.Widget _headerCell(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(7),
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  static pw.Widget _cell(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(fontSize: 10),
      ),
    );
  }
}
