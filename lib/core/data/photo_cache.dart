import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' show Codec, ImmutableBuffer;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;

/// Simpanan foto yang sedang dipakai, diisi sekali di `main`. Null berarti
/// foto selalu diunduh.
PhotoCache? photoCache;

/// Menyimpan foto publik dari server di HP, supaya cukup diunduh sekali.
///
/// Tiap foto yang diunggah punya alamat sendiri, jadi isi satu alamat tidak
/// pernah berganti. Foto di bucket privat (bukti transfer) tidak lewat sini.
class PhotoCache {
  PhotoCache(this.dir, {this.download = _download, this.now = DateTime.now});

  final Directory dir;
  final Future<Uint8List> Function(Uri url) download;
  final DateTime Function() now;

  /// Sesudah ini diunduh ulang, supaya foto yang sudah dihapus pemiliknya
  /// tidak tinggal selamanya di HP orang lain.
  static const maxAge = Duration(days: 30);

  static const maxBytes = 50 * 1024 * 1024;

  final _loading = <String, Future<Uint8List>>{};

  File _fileOf(String url) =>
      File(p.join(dir.path, '${sha1.convert(utf8.encode(url))}'));

  /// Isi foto [url], dari HP atau diunduh dulu. [again] mengunduh ulang walau
  /// berkasnya ada, untuk berkas yang ternyata rusak.
  Future<Uint8List> load(String url, {bool again = false}) =>
      // Foto yang sama sering diminta beberapa baris sekaligus.
      _loading[url] ??= _load(url, again).whenComplete(() {
        _loading.remove(url);
      });

  Future<Uint8List> _load(String url, bool again) async {
    final file = _fileOf(url);
    final saved = again ? null : await _read(file);
    if (saved != null && saved.fresh) return saved.bytes;
    final Uint8List bytes;
    try {
      bytes = await download(Uri.parse(url));
    } on Object {
      // Tanpa internet, foto lama masih lebih baik daripada kosong.
      if (saved != null) return saved.bytes;
      rethrow;
    }
    await _save(file, bytes);
    return bytes;
  }

  Future<({Uint8List bytes, bool fresh})?> _read(File file) async {
    try {
      final at = await file.lastModified();
      return (
        bytes: await file.readAsBytes(),
        fresh: now().difference(at) < maxAge,
      );
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _save(File file, Uint8List bytes) async {
    try {
      await dir.create(recursive: true);
      // Ditulis di berkas lain dulu, supaya app yang mati di tengah jalan
      // tidak meninggalkan foto separuh.
      final part = File('${file.path}.baru');
      await part.writeAsBytes(bytes);
      await part.rename(file.path);
    } on FileSystemException catch (error) {
      // HP penuh: fotonya tetap tampil, hanya tidak tersimpan.
      debugPrint('Foto tidak tersimpan: $error');
    }
  }

  /// Membuang foto yang sudah lama, lalu yang terlama sampai semuanya muat di
  /// [maxBytes].
  Future<void> trim() async {
    try {
      if (!await dir.exists()) return;
      final files = <({File file, FileStat stat})>[
        await for (final x in dir.list())
          if (x is File) (file: x, stat: await x.stat()),
      ]..sort((a, b) => b.stat.modified.compareTo(a.stat.modified));
      var total = 0;
      for (final (:file, :stat) in files) {
        total += stat.size;
        if (total > maxBytes || now().difference(stat.modified) >= maxAge) {
          await file.delete();
        }
      }
    } on FileSystemException catch (error) {
      debugPrint('Simpanan foto tidak bisa dirapikan: $error');
    }
  }

  static final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 30);

  static Future<Uint8List> _download(Uri url) async {
    final response = await (await _client.getUrl(url)).close();
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('Foto dijawab ${response.statusCode}', uri: url);
    }
    final bytes = BytesBuilder(copy: false);
    // Sambungan yang macet tidak boleh menahan foto ini selamanya.
    await for (final part in response.timeout(const Duration(seconds: 30))) {
      bytes.add(part);
    }
    return bytes.takeBytes();
  }
}

/// Foto dari server lewat [PhotoCache].
@immutable
class SavedPhoto extends ImageProvider<SavedPhoto> {
  const SavedPhoto(this.url, this.cache);

  final String url;
  final PhotoCache cache;

  @override
  Future<SavedPhoto> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(SavedPhoto key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _codec(decode),
        scale: 1,
        debugLabel: url,
      );

  Future<Codec> _codec(ImageDecoderCallback decode) async {
    Future<Codec> read(Uint8List bytes) async =>
        decode(await ImmutableBuffer.fromUint8List(bytes));
    try {
      final bytes = await cache.load(url);
      try {
        return await read(bytes);
      } on Object {
        // Berkas di HP rusak.
        return await read(await cache.load(url, again: true));
      }
    } on Object {
      // Yang gagal tidak diingat, supaya dicoba lagi saat tampil lagi.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is SavedPhoto && other.url == url && identical(other.cache, cache);

  @override
  int get hashCode => Object.hash(url, cache);

  @override
  String toString() => 'SavedPhoto("$url")';
}
