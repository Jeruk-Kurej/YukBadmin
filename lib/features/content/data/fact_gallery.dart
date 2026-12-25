import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/supabase_config.dart';

/// Galeri gambar Tahukah Kamu? di server. Admin tinggal memilih, seperti
/// memilih wallpaper, tanpa harus mengunggah gambar sendiri.
abstract interface class FactGallery {
  /// Nama semua gambarnya. Hanya admin yang boleh melihat daftarnya.
  Future<List<String>> names();

  /// Alamat gambar bernama [name]. Null tanpa server.
  String? url(String name);
}

/// Berkasnya di folder `galeri` pada bucket publik `artikel-media`. Gambar
/// yang ditambahkan ke folder itu langsung muncul di pilihan admin.
class SupabaseFactGallery implements FactGallery {
  const SupabaseFactGallery(this.client);
  final SupabaseClient client;

  static const _folder = 'galeri';

  StorageFileApi get _bucket => client.storage.from('artikel-media');

  @override
  Future<List<String>> names() async => galleryNames([
    for (final f in await _bucket.list(
      path: _folder,
      searchOptions: const SearchOptions(limit: 1000),
    ))
      f.name,
  ]);

  @override
  String url(String name) =>
      _bucket.getPublicUrl('$_folder/${galleryFile(name)}');
}

/// Mode lokal tidak punya server, jadi galerinya kosong.
class _NoGallery implements FactGallery {
  const _NoGallery();

  @override
  Future<List<String>> names() async => const [];

  @override
  String? url(String name) => null;
}

final _image = RegExp(r'\.(webp|png|jpe?g)$', caseSensitive: false);

/// Nama gambar dari isi folder galeri, tanpa berkas lain yang ikut di sana.
/// Akhiran .webp tidak ditulis.
List<String> galleryNames(Iterable<String> files) => [
  for (final f in files)
    if (_image.hasMatch(f))
      f.endsWith('.webp') ? f.substring(0, f.length - 5) : f,
]..sort();

/// Berkas untuk nama dari [galleryNames].
String galleryFile(String name) => _image.hasMatch(name) ? name : '$name.webp';

/// Sebutan gambarnya untuk pembaca layar: "kepala-berat" jadi "Kepala berat".
String galleryLabel(String name) {
  final words = name.replaceFirst(_image, '').replaceAll(RegExp('[-_]+'), ' ');
  return words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);
}

final factGalleryProvider = Provider<FactGallery>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? const _NoGallery() : SupabaseFactGallery(client);
});

/// Dimuat lagi setiap kali galerinya dibuka, supaya gambar baru ikut tampil.
final factGalleryNamesProvider = FutureProvider.autoDispose<List<String>>(
  (ref) => ref.watch(factGalleryProvider).names(),
  retry: (_, _) => null,
);
