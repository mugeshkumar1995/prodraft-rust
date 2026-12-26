import 'dart:typed_data';

/// Pixel dimensions of an encoded image.
class SlideImageSize {
  final int width;
  final int height;

  const SlideImageSize(this.width, this.height);

  double get aspectRatio => height == 0 ? 1 : width / height;
}

/// Reads image dimensions straight out of PNG/JPEG/GIF headers.
///
/// The PowerPoint exporter needs an image's aspect ratio to crop it to a
/// slide box without distorting it, and it runs off the UI thread with no
/// Flutter binding available -- so decoding the whole bitmap (via
/// `instantiateImageCodec`) is both unavailable and far more work than
/// reading the handful of header bytes that carry the size.
///
/// Returns null for formats or truncated files it can't read, which callers
/// treat as "stretch to fit" rather than an error.
SlideImageSize? readImageSize(Uint8List bytes) {
  return _readPng(bytes) ?? _readGif(bytes) ?? _readJpeg(bytes);
}

SlideImageSize? _readPng(Uint8List bytes) {
  // 8-byte signature, then an IHDR chunk whose width/height are the first
  // two big-endian uint32s of its payload (offsets 16 and 20).
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  if (bytes.length < 24) return null;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) return null;
  }
  final data = ByteData.sublistView(bytes);
  return SlideImageSize(data.getUint32(16), data.getUint32(20));
}

SlideImageSize? _readGif(Uint8List bytes) {
  if (bytes.length < 10) return null;
  if (bytes[0] != 0x47 || bytes[1] != 0x49 || bytes[2] != 0x46) return null;
  final data = ByteData.sublistView(bytes);
  return SlideImageSize(
    data.getUint16(6, Endian.little),
    data.getUint16(8, Endian.little),
  );
}

SlideImageSize? _readJpeg(Uint8List bytes) {
  if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;

  // Walk the marker segments until one of the SOF (start of frame) markers,
  // whose payload holds height then width as big-endian uint16s.
  var offset = 2;
  while (offset + 3 < bytes.length) {
    if (bytes[offset] != 0xFF) {
      offset++;
      continue;
    }
    final marker = bytes[offset + 1];
    // Standalone markers carry no length field.
    if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      offset += 2;
      continue;
    }
    if (marker == 0xD9 || marker == 0xDA) return null;

    if (offset + 5 >= bytes.length) return null;
    final data = ByteData.sublistView(bytes);
    final segmentLength = data.getUint16(offset + 2);
    // SOF0..SOF15, excluding the non-frame markers DHT (C4), JPG (C8), DAC (CC).
    final isFrame = marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isFrame) {
      if (offset + 9 >= bytes.length) return null;
      return SlideImageSize(
        data.getUint16(offset + 7),
        data.getUint16(offset + 5),
      );
    }
    if (segmentLength < 2) return null;
    offset += 2 + segmentLength;
  }
  return null;
}
