import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Port of the web `utils/imageGuards.js` + `helpers.compressImageToCanvas`.

const int maxImageEdgePx = 1280;
const int maxImageBytes = 700000;
const int maxSatImageEdgePx = 900;
const int maxSatImageBytes = 400000;
const int maxMapImageEdgePx = 1024;
const int maxMapImageBytes = 500000;
const int maxTotalImageBytes = 12000000;

/// `dataUrlBytes`: decoded byte size of a base64 data URL.
int dataUrlBytes(String? dataUrl) {
  if (dataUrl == null) return 0;
  final i = dataUrl.indexOf(',');
  final b64 = i >= 0 ? dataUrl.substring(i + 1) : dataUrl;
  final padding = b64.endsWith('==') ? 2 : (b64.endsWith('=') ? 1 : 0);
  return (b64.length * 3 / 4).floor() - padding;
}

String toDataUrl(Uint8List bytes, {String mime = 'image/jpeg'}) =>
    'data:$mime;base64,${base64Encode(bytes)}';

Uint8List? dataUrlToBytes(String? dataUrl) {
  if (dataUrl == null || !dataUrl.startsWith('data:')) return null;
  final i = dataUrl.indexOf(',');
  if (i < 0) return null;
  try {
    return base64Decode(dataUrl.substring(i + 1));
  } catch (_) {
    return null;
  }
}

/// `capDataUrl`: returns a JPEG data URL whose longest edge is ≤ [maxEdge]
/// and size ≤ [maxBytes], trying quality 72/60/50/42 then a 0.75 rescale.
/// Returns the input when already within limits, or null if it can't fit.
String? capDataUrl(String? dataUrl, {int maxEdge = maxImageEdgePx, int maxBytes = maxImageBytes}) {
  if (dataUrl == null || !dataUrl.startsWith('data:image')) return null;
  final bytes = dataUrlToBytes(dataUrl);
  if (bytes == null) return null;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
  if (longest <= maxEdge && bytes.length <= maxBytes) return dataUrl;
  final out = capBytes(bytes, maxEdge: maxEdge, maxBytes: maxBytes, decoded: decoded);
  return out == null ? null : toDataUrl(out);
}

/// Byte-level variant of [capDataUrl] (JPEG output).
Uint8List? capBytes(Uint8List bytes, {int maxEdge = maxImageEdgePx, int maxBytes = maxImageBytes, img.Image? decoded}) {
  final src = decoded ?? img.decodeImage(bytes);
  if (src == null) return null;
  final longest = src.width > src.height ? src.width : src.height;
  var scale = longest > maxEdge ? maxEdge / longest : 1.0;
  const qualities = [72, 60, 50, 42];
  img.Image resized(double s) {
    final flat = img.Image(width: src.width, height: src.height)..clear(img.ColorRgb8(255, 255, 255));
    img.compositeImage(flat, src);
    if (s >= 1) return flat;
    return img.copyResize(flat, width: (src.width * s).round().clamp(1, 100000));
  }

  var frame = resized(scale);
  for (final q in qualities) {
    final jpg = Uint8List.fromList(img.encodeJpg(frame, quality: q));
    if (jpg.length <= maxBytes) return jpg;
  }
  scale *= 0.75;
  frame = resized(scale);
  final last = Uint8List.fromList(img.encodeJpg(frame, quality: 42));
  return last.length <= maxBytes ? last : null;
}

/// `compressImageToCanvas(file, maxSizeMB=1)`: unchanged when ≤ [maxSizeMB],
/// otherwise longest side ≤ 1600 px, JPEG quality 0.8.
Uint8List compressImage(Uint8List bytes, {double maxSizeMB = 1, int maxEdge = 1600, int quality = 80}) {
  if (bytes.length <= maxSizeMB * 1024 * 1024) return bytes;
  final src = img.decodeImage(bytes);
  if (src == null) return bytes;
  final longest = src.width > src.height ? src.width : src.height;
  final resized = longest > maxEdge
      ? img.copyResize(src,
          width: src.width >= src.height ? maxEdge : null,
          height: src.height > src.width ? maxEdge : null)
      : src;
  return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
}

/// PaymentCheckout receipt shrink: files ≥ 900 KB are re-encoded so the
/// longest edge is ≤ 1800 px.
Uint8List shrinkReceipt(Uint8List bytes) {
  if (bytes.length < 900 * 1024) return bytes;
  final src = img.decodeImage(bytes);
  if (src == null) return bytes;
  final longest = src.width > src.height ? src.width : src.height;
  final resized = longest > 1800
      ? img.copyResize(src,
          width: src.width >= src.height ? 1800 : null,
          height: src.height > src.width ? 1800 : null)
      : src;
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}

/// Image MIME from the first bytes (used for multipart uploads).
String sniffImageMime(Uint8List bytes, {String fallback = 'image/jpeg'}) {
  if (bytes.length >= 4) {
    if (bytes[0] == 0x89 && bytes[1] == 0x50) return 'image/png';
    if (bytes[0] == 0xFF && bytes[1] == 0xD8) return 'image/jpeg';
    if (bytes[0] == 0x47 && bytes[1] == 0x49) return 'image/gif';
    if (bytes.length >= 12 && bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
      return 'image/webp';
    }
    if (bytes[0] == 0x25 && bytes[1] == 0x50 && bytes[2] == 0x44 && bytes[3] == 0x46) return 'application/pdf';
  }
  return fallback;
}
