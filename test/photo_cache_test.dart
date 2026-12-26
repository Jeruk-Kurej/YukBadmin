import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/photo_cache.dart';
import 'package:yukbadmin/core/widgets/photo.dart';

/// Foto dari server cukup diunduh sekali, lalu dibaca dari HP.

const _url = 'https://contoh.id/pb/1-foto.jpg';

Future<Uint8List> _picture(Color color) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  final image = await recorder.endRecording().toImage(8, 6);
  final png = await image.toByteData(format: ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  late Directory dir;
  late List<Uri> downloads;
  late Object? failure;
  late DateTime now;
  late Uint8List Function(Uri url) content;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('simpanan-foto');
    addTearDown(() => dir.deleteSync(recursive: true));
    downloads = [];
    failure = null;
    now = DateTime.now();
    content = (url) => Uint8List.fromList('isi ${url.path}'.codeUnits);
  });

  PhotoCache open() => PhotoCache(
    Directory('${dir.path}/foto'),
    now: () => now,
    download: (url) async {
      downloads.add(url);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (failure != null) throw failure!;
      return content(url);
    },
  );

  test('diunduh sekali, juga sesudah app dibuka lagi', () async {
    final cache = open();
    // Avatar yang sama di beberapa baris daftar.
    final all = await Future.wait([cache.load(_url), cache.load(_url)]);
    expect(String.fromCharCodes(all.first), 'isi /pb/1-foto.jpg');
    expect(all.last, all.first);
    await cache.load(_url);
    expect(await open().load(_url), all.first);
    expect(downloads, hasLength(1));
    await cache.load('https://contoh.id/pb/2-foto.jpg');
    expect(downloads, hasLength(2));
  });

  test('gagal diunduh: tidak ada sisa, lalu bisa dicoba lagi', () async {
    final cache = open();
    failure = const SocketException('putus');
    await expectLater(cache.load(_url), throwsA(isA<SocketException>()));
    failure = null;
    expect(await cache.load(_url), content(Uri.parse(_url)));
    expect(downloads, hasLength(2));
  });

  test('HP penuh: fotonya tetap tampil walau tidak tersimpan', () async {
    // Nama foldernya sudah dipakai berkas, jadi menyimpannya pasti gagal.
    File('${dir.path}/foto').writeAsStringSync('x');
    expect(await open().load(_url), content(Uri.parse(_url)));
  });

  test(
    'sesudah sebulan diunduh ulang, kecuali sedang tanpa internet',
    () async {
      final cache = open();
      final before = await cache.load(_url);
      now = now.add(PhotoCache.maxAge + const Duration(hours: 1));
      failure = const SocketException('putus');
      expect(await cache.load(_url), before);
      expect(downloads, hasLength(2));
      failure = null;
      content = (_) => Uint8List.fromList([7]);
      expect(await cache.load(_url), [7]);
    },
  );

  test('yang terlama dibuang kalau sudah terlalu banyak', () async {
    final cache = open();
    content = (_) => Uint8List(PhotoCache.maxBytes ~/ 4);
    final urls = [for (var i = 0; i < 6; i++) 'https://contoh.id/$i.jpg'];
    final start = now.subtract(const Duration(days: 1));
    for (final (i, url) in urls.indexed) {
      await cache.load(url);
      for (final file in Directory('${dir.path}/foto').listSync()) {
        final f = file as File;
        if (f.lastModifiedSync().isAfter(start.add(const Duration(hours: 9)))) {
          f.setLastModifiedSync(start.add(Duration(hours: i)));
        }
      }
    }
    await cache.trim();
    downloads.clear();
    for (final url in urls) {
      await cache.load(url);
    }
    expect([for (final d in downloads) d.path], ['/0.jpg', '/1.jpg']);
  });

  test('folder yang belum ada tidak membuat pembersihannya gagal', () async {
    await open().trim();
  });

  test('mengunduh dari server sungguhan', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) {
      if (r.uri.path == '/ada.jpg') {
        r.response.add([1, 2, 3]);
      } else {
        r.response.statusCode = 404;
      }
      r.response.close();
    });
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    final base = 'http://${server.address.address}:${server.port}';
    final cache = PhotoCache(Directory('${dir.path}/foto'));
    expect(await cache.load('$base/ada.jpg'), [1, 2, 3]);
    await expectLater(cache.load('$base/hilang.jpg'), throwsException);
  });

  group('di layar', () {
    setUp(() {
      photoCache = open();
      addTearDown(() => photoCache = null);
    });

    Future<void> show(WidgetTester tester, String path) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 100,
            height: 100,
            child: YbPhoto(path: path, fallback: const Text('kosong')),
          ),
        ),
      );
      // Berkas dibaca sungguhan, unduhannya memakai jam tes.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    testWidgets('fotonya tampil dari simpanan', (tester) async {
      final png = (await tester.runAsync(() => _picture(Colors.green)))!;
      content = (_) => png;
      await show(tester, _url);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      // App dibuka lagi: gambar di memori hilang, berkasnya masih ada.
      await tester.pumpWidget(const SizedBox());
      imageCache
        ..clear()
        ..clearLiveImages();
      photoCache = open();
      await show(tester, _url);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(downloads, hasLength(1));
    });

    testWidgets('berkas yang rusak diunduh ulang', (tester) async {
      final png = (await tester.runAsync(() => _picture(Colors.blue)))!;
      content = (_) => downloads.length == 1 ? Uint8List(12) : png;
      await tester.runAsync(() => photoCache!.load(_url));
      await show(tester, _url);
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(downloads, hasLength(2));
    });

    testWidgets('gagal diunduh: gambar pengganti, lalu dicoba lagi', (
      tester,
    ) async {
      final png = (await tester.runAsync(() => _picture(Colors.red)))!;
      failure = const SocketException('putus');
      await show(tester, _url);
      expect(find.text('kosong'), findsOneWidget);
      failure = null;
      content = (_) => png;
      await tester.pumpWidget(const SizedBox());
      await show(tester, _url);
      expect(find.text('kosong'), findsNothing);
    });

    testWidgets('bukti transfer tidak pernah disimpan di HP', (tester) async {
      signedPhotoUrl = (path) async => 'https://contoh.id/rahasia/$path';
      addTearDown(() => signedPhotoUrl = null);
      await show(tester, '${storagePrefix}bukti-transfer/pb/e/bukti.jpg');
      expect(downloads, isEmpty);
      expect(Directory('${dir.path}/foto').existsSync(), isFalse);
    });
  });
}
