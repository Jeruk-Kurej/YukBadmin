import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../pb/state/providers.dart' show sessionProvider;

/// Sudah masuk. Kalau belum (tamu), lembar "Masuk dulu" tampil dan hasilnya
/// false, jadi pemanggil berhenti. Dipakai di setiap tindakan yang butuh akun:
/// gabung PB, bayar, menghubungi toko, mendaftar lomba, dan sejenisnya.
Future<bool> requireLogin(BuildContext context, String reason) async {
  final signedIn =
      ProviderScope.containerOf(context).read(sessionProvider) != null;
  if (signedIn) return true;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => _LoginSheet(reason: reason, outer: context),
  );
  return false;
}

class _LoginSheet extends StatelessWidget {
  const _LoginSheet({required this.reason, required this.outer});

  final String reason;
  final BuildContext outer;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Masuk dulu untuk $reason', style: YbText.display(size: 22)),
            const SizedBox(height: 8),
            Text(
              'Kamu bisa melihat-lihat tanpa akun. Untuk yang satu ini, masuk '
              'atau buat akun dulu.',
              style: YbText.body(color: YbColors.muted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                outer.push('/masuk');
              },
              child: const Text('Masuk atau buat akun'),
            ),
            const SizedBox(height: 6),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(44, 48)),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Nanti saja'),
            ),
          ],
        ),
      ),
    );
  }
}
