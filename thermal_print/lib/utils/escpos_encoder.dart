import 'dart:typed_data';

// ESC/POS command byte values
const int _esc = 0x1B;
const int _gs = 0x1D;
const int _lf = 0x0A;

/// Generates ESC/POS command sequences for thermal printers.
class EscPosEncoder {
  // -- Printer control --

  static List<int> init() => [_esc, 0x40];

  static List<int> feed([int lines = 1]) => List.filled(lines, _lf);

  static List<int> cut({bool partial = true}) => [_gs, 0x56, partial ? 0x01 : 0x00];

  // -- Text formatting --

  static List<int> align(int a) => [_esc, 0x61, a & 0x03];
  // 0 = left, 1 = center, 2 = right

  static List<int> bold(bool on) => [_esc, 0x45, on ? 0x01 : 0x00];

  static List<int> underline(bool on) => [_esc, 0x2D, on ? 0x01 : 0x00];

  /// Sets character size. widthMul and heightMul: 1–8.
  static List<int> charSize(int widthMul, int heightMul) {
    final n = (((widthMul - 1) & 0x07) << 4) | ((heightMul - 1) & 0x07);
    return [_gs, 0x21, n];
  }

  /// Encodes a string to CP437-compatible bytes (replaces unmappable chars with '?').
  static List<int> text(String s) {
    final result = <int>[];
    for (final ch in s.runes) {
      if (ch < 0x80) {
        result.add(ch);
      } else {
        result.add(0x3F); // '?'
      }
    }
    return result;
  }

  static List<int> textLine(String s) => [...text(s), _lf];

  static List<int> separator(int widthDots, {String char = '-'}) {
    final cols = widthDots == 384 ? 32 : 48;
    return textLine(char * cols);
  }

  // -- Bitmap printing (GS v 0) --

  /// Converts a raw RGBA pixel buffer to ESC/POS raster image command.
  /// [rgbaPixels] - RGBA bytes (4 bytes per pixel), width × height.
  /// [srcWidth]   - source image width in pixels.
  /// [srcHeight]  - source image height in pixels.
  /// [paperDots]  - printable width in dots (384 for 58mm, 576 for 80mm).
  static List<int> rasterImage(
    Uint8List rgbaPixels,
    int srcWidth,
    int srcHeight,
    int paperDots,
  ) {
    // Determine scale to fit width
    final scale = paperDots / srcWidth;
    final dstWidth = paperDots;
    final dstHeight = (srcHeight * scale).round();

    // Scale RGBA pixels using nearest-neighbour
    final scaled = _scaleNearest(rgbaPixels, srcWidth, srcHeight, dstWidth, dstHeight);

    // Convert to grayscale + Floyd-Steinberg dithering → 1-bit
    final bits = _ditherTo1Bit(scaled, dstWidth, dstHeight);

    // Build GS v 0 command
    final widthBytes = (dstWidth + 7) ~/ 8;
    final cmd = <int>[];
    cmd.addAll([_gs, 0x76, 0x30, 0x00]); // GS v 0, normal density
    cmd.add(widthBytes & 0xFF); // xL
    cmd.add((widthBytes >> 8) & 0xFF); // xH
    cmd.add(dstHeight & 0xFF); // yL
    cmd.add((dstHeight >> 8) & 0xFF); // yH

    // Pack 1-bit rows (MSB first)
    for (int y = 0; y < dstHeight; y++) {
      for (int xb = 0; xb < widthBytes; xb++) {
        int byte = 0;
        for (int bit = 0; bit < 8; bit++) {
          final x = xb * 8 + bit;
          if (x < dstWidth && bits[y * dstWidth + x]) {
            byte |= (0x80 >> bit);
          }
        }
        cmd.add(byte);
      }
    }
    return cmd;
  }

  // -- Helpers --

  static Uint8List _scaleNearest(
    Uint8List src,
    int sw,
    int sh,
    int dw,
    int dh,
  ) {
    final dst = Uint8List(dw * dh * 4);
    final xRatio = sw / dw;
    final yRatio = sh / dh;
    for (int y = 0; y < dh; y++) {
      final srcY = (y * yRatio).floor().clamp(0, sh - 1);
      for (int x = 0; x < dw; x++) {
        final srcX = (x * xRatio).floor().clamp(0, sw - 1);
        final si = (srcY * sw + srcX) * 4;
        final di = (y * dw + x) * 4;
        dst[di] = src[si];
        dst[di + 1] = src[si + 1];
        dst[di + 2] = src[si + 2];
        dst[di + 3] = src[si + 3];
      }
    }
    return dst;
  }

  // Returns a List of bool where true = black dot.
  static List<bool> _ditherTo1Bit(Uint8List rgba, int width, int height) {
    // Convert RGBA → grayscale float
    final gray = List<double>.generate(width * height, (i) {
      final r = rgba[i * 4].toDouble();
      final g = rgba[i * 4 + 1].toDouble();
      final b = rgba[i * 4 + 2].toDouble();
      final a = rgba[i * 4 + 3] / 255.0;
      // Blend with white background based on alpha
      final luminance = 0.299 * r + 0.587 * g + 0.114 * b;
      return luminance * a + 255.0 * (1.0 - a);
    });

    // Floyd-Steinberg dithering
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final idx = y * width + x;
        final old = gray[idx].clamp(0.0, 255.0);
        final newVal = old < 128.0 ? 0.0 : 255.0;
        gray[idx] = newVal;
        final err = old - newVal;

        if (x + 1 < width) gray[idx + 1] += err * 7 / 16;
        if (y + 1 < height) {
          if (x > 0) gray[(y + 1) * width + x - 1] += err * 3 / 16;
          gray[(y + 1) * width + x] += err * 5 / 16;
          if (x + 1 < width) gray[(y + 1) * width + x + 1] += err * 1 / 16;
        }
      }
    }

    return List<bool>.generate(width * height, (i) => gray[i] < 128.0);
  }

  // -- Test page --

  static List<int> testPage(int paperDots) {
    final cols = paperDots == 384 ? 32 : 48;
    final cmd = <int>[];
    cmd.addAll(init());
    cmd.addAll(align(1)); // center
    cmd.addAll(bold(true));
    cmd.addAll(charSize(2, 2));
    cmd.addAll(textLine('TEST PAGE'));
    cmd.addAll(charSize(1, 1));
    cmd.addAll(bold(false));
    cmd.addAll(textLine('Thermal Print App'));
    cmd.addAll(align(0)); // left
    cmd.addAll(textLine('-' * cols));
    cmd.addAll(textLine('Paper: ${paperDots == 384 ? "58mm" : "80mm"}'));
    cmd.addAll(textLine('Cols: $cols'));
    cmd.addAll(textLine('Dots: $paperDots'));
    cmd.addAll(textLine('-' * cols));
    cmd.addAll(textLine('Connection OK'));
    cmd.addAll(feed(3));
    cmd.addAll(cut());
    return cmd;
  }
}
