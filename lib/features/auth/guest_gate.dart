import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../pb/state/providers.dart' show sessionProvider;
import 'state/auth_providers.dart' show afterLoginProvider;

/// Sudah masuk. Kalau belum (tamu), lembar ajakan masuk tampil dan hasilnya
/// false, jadi pemanggil berhenti. Dipakai di setiap tindakan yang butuh akun:
/// gabung PB, bayar, menghubungi toko, mendaftar lomba, dan sejenisnya.
///
/// [destination] dibuka otomatis setelah tamu itu berhasil masuk.
Future<bool> requireLogin(
  BuildContext context,
  String reason, {
  String? destination,
}) async {
  final signedIn =
      ProviderScope.containerOf(context).read(sessionProvider) != null;
  if (signedIn) return true;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) =>
        _LoginSheet(reason: reason, outer: context, destination: destination),
  );
  return false;
}

class _LoginSheet extends StatelessWidget {
  const _LoginSheet({
    required this.reason,
    required this.outer,
    this.destination,
  });

  final String reason;
  final BuildContext outer;
  final String? destination;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Masuk untuk $reason', style: YbText.display(size: 22)),
            const SizedBox(height: 8),
            Text(
              'Fitur ini hanya tersedia bagi pengguna yang memiliki akun.',
              style: YbText.body(color: YbColors.muted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () {
                ProviderScope.containerOf(context)
                    .read(afterLoginProvider.notifier)
                    .set(destination);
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
