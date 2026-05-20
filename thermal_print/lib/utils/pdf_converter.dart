import 'dart:typed_data';
import 'package:printing/printing.dart';
import '../models/print_settings.dart';
import 'escpos_encoder.dart';

/// Converts a PDF (bytes) to ESC/POS print data.
class PdfConverter {
  // Converts pdfBytes to ESC/POS commands using the given settings.
  static Future<List<int>> toEscPos(
    Uint8List pdfBytes,
    PrintSettings settings,
  ) async {
    final paperDots = settings.paperWidth.dots;

    // Dots per mm for a 203-DPI printer (203/25.4 ≈ 8 dots/mm)
    const dotsPerMm = 8.0;
    final marginTopDots = (settings.marginTopMm * dotsPerMm).round();
    final marginBottomDots = (settings.marginBottomMm * dotsPerMm).round();

    // DPI to produce an image exactly [paperDots] wide from an A4 PDF:
    // A4 = 210mm wide.  But receipts are portrait, so use paperWidth directly.
    // We rasterize at 203 DPI and the page image comes out at the printer's
    // native resolution; we then scale it to [paperDots] inside rasterImage().
    const dpi = 203.0;

    final cmd = <int>[];
    cmd.addAll(EscPosEncoder.init());

    for (int copy = 0; copy < settings.copies; copy++) {
      // Top margin
      if (marginTopDots > 0) {
        cmd.addAll(EscPosEncoder.feed((marginTopDots / 24).ceil()));
      }

      int pageIndex = 0;
      await for (final page in Printing.raster(pdfBytes, dpi: dpi)) {
        pageIndex++;

        // Page separator (skip before first page)
        if (pageIndex > 1) {
          cmd.addAll(EscPosEncoder.feed(1));
        }

        // page.pixels is RGBA, width × height
        final imgCmd = EscPosEncoder.rasterImage(
          page.pixels,
          page.width,
          page.height,
          paperDots,
        );
        cmd.addAll(imgCmd);
      }

      // Bottom margin + cut
      if (marginBottomDots > 0) {
        cmd.addAll(EscPosEncoder.feed((marginBottomDots / 24).ceil()));
      } else {
        cmd.addAll(EscPosEncoder.feed(2));
      }

      if (settings.autoCut) {
        cmd.addAll(EscPosEncoder.cut());
      }
    }

    return cmd;
  }

  /// Converts plain text to ESC/POS print data.
  static List<int> textToEscPos(String text, PrintSettings settings) {
    final cmd = <int>[];
    cmd.addAll(EscPosEncoder.init());

    final mul = settings.fontScale.value.round().clamp(1, 4);

    for (int copy = 0; copy < settings.copies; copy++) {
      cmd.addAll(EscPosEncoder.align(0));
      cmd.addAll(EscPosEncoder.charSize(mul, mul));

      for (final line in text.split('\n')) {
        cmd.addAll(EscPosEncoder.textLine(line));
      }

      cmd.addAll(EscPosEncoder.charSize(1, 1));
      cmd.addAll(EscPosEncoder.feed(2));

      if (settings.autoCut) {
        cmd.addAll(EscPosEncoder.cut());
      }
    }
    return cmd;
  }
}
