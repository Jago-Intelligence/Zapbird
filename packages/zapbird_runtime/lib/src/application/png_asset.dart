import 'dart:typed_data';

int pngPixelCount(Uint8List bytes) {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 33 ||
      List.generate(8, (i) => bytes[i] == signature[i]).contains(false)) {
    throw FormatException('Only PNG images are supported for now.');
  }
  final data = ByteData.sublistView(bytes);
  if (data.getUint32(8) != 13 ||
      String.fromCharCodes(bytes.sublist(12, 16)) != 'IHDR') {
    throw FormatException('The PNG header is invalid.');
  }
  final width = data.getUint32(16), height = data.getUint32(20);
  if (width < 1 || height < 1 || width > 2048 || height > 2048) {
    throw FormatException('PNG images must be at most 2048 by 2048 pixels.');
  }
  var offset = 8;
  var ended = false;
  while (offset + 12 <= bytes.length) {
    final length = data.getUint32(offset);
    if (length > bytes.length - offset - 12)
      throw FormatException('The PNG is incomplete.');
    final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
    if (type == 'acTL')
      throw FormatException('Animated PNG images are not supported.');
    offset += length + 12;
    if (type == 'IEND') {
      ended = true;
      break;
    }
  }
  if (!ended || offset != bytes.length)
    throw FormatException('The PNG is incomplete.');
  return width * height;
}
