import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/photo.dart'
    show photoDocumentsDir, resolvePhotoPath, storagePrefix;
import 'supabase_config.dart';

/// Foto yang masih berupa berkas di perangkat (belum terunggah).
bool isLocalPhoto(String? path) =>
    path != null &&
    path.isNotEmpty &&
    !path.startsWith('http') &&
    !path.startsWith(storagePrefix);

/// Mengunggah foto ke bucket publik Supabase Storage dan mengembalikan
/// alamat web-nya, supaya foto terlihat di HP lain.
abstract interface class PhotoUploader {
  /// [folder] adalah folder pertama di bucket (id PB, id toko, atau id
  /// akun); policy Storage memeriksa folder itu.
  Future<String> upload({
    required String bucket,
    required String folder,
    required String localPath,
  });
}

class SupabasePhotoUploader implements PhotoUploader {
  const SupabasePhotoUploader(this.client);
  final SupabaseClient client;

  @override
  Future<String> upload({
    required String bucket,
    required String folder,
    required String localPath,
  }) async {
    final file = File(resolvePhotoPath(localPath, photoDocumentsDir));
    final ext = p.extension(localPath).toLowerCase();
    final contentType = switch (ext) {
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final path =
        '$folder/${DateTime.now().microsecondsSinceEpoch}${ext.isEmpty ? '.jpg' : ext}';
    await client.storage
        .from(bucket)
        .upload(path, file, fileOptions: FileOptions(contentType: contentType));
    return client.storage.from(bucket).getPublicUrl(path);
  }
}

/// Null di mode lokal: foto tetap di perangkat.
final photoUploaderProvider = Provider<PhotoUploader?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabasePhotoUploader(client);
});
