import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/motion.dart';

void main() {
  Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

  testWidgets('tombol simpan: sekali saja, centang, lalu lanjut', (
    tester,
  ) async {
    var submits = 0;
    var done = 0;
    final haptics = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      host(
        YbSubmitButton(
          onSubmit: () {
            submits++;
            return true;
          },
          onDone: () => done++,
          child: const Text('Simpan'),
        ),
      ),
    );
    await tester.tap(find.byType(YbSubmitButton));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byType(YbSubmitButton));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(done, 0);
    await tester.pumpAndSettle();
    expect(submits, 1);
    expect(done, 1);
    // Sekali getar, saat centang muncul.
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    expect(find.text('Simpan'), findsOneWidget);
  });

  testWidgets('tombol simpan: gagal tetap seperti semula', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      host(
        YbSubmitButton(
          onSubmit: () => false,
          onDone: () => done++,
          child: const Text('Simpan'),
        ),
      ),
    );
    await tester.tap(find.byType(YbSubmitButton));
    await tester.pumpAndSettle();
    expect(find.text('Simpan'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(done, 0);
  });

  testWidgets('item mengecil dulu, baru datanya dihapus', (tester) async {
    var removed = false;
    await tester.pumpWidget(
      host(
        YbCollapse(
          builder: (context, remove) => TextButton(
            onPressed: () => remove(() => removed = true),
            child: const Text('Hapus'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Hapus'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(removed, isFalse);
    await tester.pumpAndSettle();
    expect(removed, isTrue);
  });

  testWidgets('angka berganti dan yang lama hilang', (tester) async {
    await tester.pumpWidget(host(const YbRollingText('Rp20.000')));
    await tester.pumpWidget(host(const YbRollingText('Rp40.000')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Rp20.000'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Rp20.000'), findsNothing);
    expect(find.text('Rp40.000'), findsOneWidget);
  });

  // Tinggi baris angka besar hampir sama dengan hurufnya, jadi ekor "g" dan
  // "p" sedikit keluar dari kotak teksnya.
  testWidgets('ekor huruf angka bergulir tidak terpotong', (tester) async {
    final font = File('assets/fonts/BarlowCondensed-Bold.ttf');
    await tester.runAsync(
      () =>
          (FontLoader(YbFonts.skor)..addFont(
                Future.value(ByteData.sublistView(font.readAsBytesSync())),
              ))
              .load(),
    );
    Future<Uint8List> pixels(Widget text) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        host(
          Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: Padding(padding: const EdgeInsets.all(20), child: text),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final box = key.currentContext!.findRenderObject()!;
      final data = await tester.runAsync(() async {
        final image = await (box as RenderRepaintBoundary).toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!.buffer.asUint8List();
      });
      return data!;
    }

    for (final text in ['10 orang', 'Rp575.000']) {
      final style = YbText.score(size: 44);
      expect(
        listEquals(
          await pixels(YbRollingText(text, style: style)),
          await pixels(Text(text, style: style)),
        ),
        isTrue,
        reason: '"$text" tergambar beda dari teks biasa',
      );
    }
  });
}
