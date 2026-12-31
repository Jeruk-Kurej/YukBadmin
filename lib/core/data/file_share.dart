import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

/// Membuka lembar bagikan HP untuk satu berkas: disimpan, dikirim lewat
/// WhatsApp, atau langsung dibuka di Excel dan Google Sheets. [origin] adalah
/// letak tombolnya, wajib di iPad.
typedef FileSharer = Future<void> Function(
  Uint8List bytes, {
  required String name,
  Rect? origin,
});

const _xlsx =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

final fileSharerProvider = Provider<FileSharer>(
  (_) => (bytes, {required name, origin}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: _xlsx)],
        fileNameOverrides: [name],
        sharePositionOrigin: origin,
      ),
    );
  },
);
