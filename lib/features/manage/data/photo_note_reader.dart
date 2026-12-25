import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../pb/data/pb_models.dart';
import 'manage_models.dart';

/// Membaca foto catatan member (buku absen, tulisan tangan, poster) menjadi
/// baris yang diperiksa pengurus sebelum disimpan. Layar impor hanya mengenal
/// antarmuka ini.
abstract interface class PhotoNoteReader {
  /// [pbId] menentukan jatah foto PB mana yang dipakai.
  Future<List<ImportRow>> read(String photoPath, {String? pbId});
}

/// Galat yang pesannya aman ditampilkan ke pengurus.
class PhotoNoteException implements Exception {
  const PhotoNoteException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Mengirim foto ke Edge Function `baca-catatan` di Supabase. Kunci layanan
/// AI disimpan di server, tidak pernah ada di app. Foto tidak disimpan.
class EdgePhotoNoteReader implements PhotoNoteReader {
  const EdgePhotoNoteReader(this.client);

  final SupabaseClient client;

  static const _maxBytes = 5 * 1024 * 1024;

  @override
  Future<List<ImportRow>> read(String photoPath, {String? pbId}) async {
    final bytes = await File(photoPath).readAsBytes();
    if (bytes.length > _maxBytes) {
      throw const PhotoNoteException(
        'Foto terlalu besar. Pilih foto di bawah 5 MB.',
      );
    }
    final FunctionResponse response;
    try {
      response = await client.functions.invoke(
        'baca-catatan',
        body: {
          'image': base64Encode(bytes),
          'mediaType': mediaTypeFor(photoPath),
          'pbId': ?pbId,
        },
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map ? details['error'] : null;
      throw PhotoNoteException(
        message is String ? message : 'Gagal membaca foto. Coba lagi.',
      );
    } on SocketException {
      throw const PhotoNoteException(
        'Tidak ada koneksi internet. Sambungkan dulu, lalu coba lagi.',
      );
    }
    return rowsFromJson(response.data);
  }
}

/// Jenis berkas dari ekstensinya. Kamera dan galeri memberi JPG secara bawaan.
String mediaTypeFor(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  return 'image/jpeg';
}

/// Mengubah jawaban Edge Function menjadi baris impor. Baris tanpa nama
/// dilewati; nilai yang tidak dikenal dibaca sebagai "tidak tertulis".
List<ImportRow> rowsFromJson(Object? data) {
  final map = data is String ? jsonDecode(data) : data;
  if (map is! Map || map['rows'] is! List) {
    throw const PhotoNoteException(
      'Hasil baca foto tidak lengkap. Coba lagi, atau tempel teksnya.',
    );
  }
  return [
    for (final r in map['rows'] as List)
      if (r is Map && (r['name'] as String? ?? '').trim().isNotEmpty)
        ImportRow(
          name: (r['name'] as String).trim(),
          type: r['type'] == 'insidental'
              ? MemberType.insidental
              : MemberType.tetap,
          amount: (r['amount'] as num?)?.toInt(),
          paid: r['paid'] as bool?,
          needsReview: r['needsReview'] == true,
          reason: r['needsReview'] == true
              ? (r['reason'] as String? ?? 'Cek lagi baris ini')
              : null,
          source: r['source'] as String? ?? '',
        ),
  ];
}
