import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../pb/state/providers.dart' show sessionProvider;
import 'login_page.dart' show GoogleButton;
import 'state/auth_providers.dart' show AfterLogin, afterLoginProvider;

/// Sudah masuk. Kalau belum (tamu), lembar ajakan masuk tampil dan hasilnya
/// false, jadi pemanggil berhenti. Dipakai di setiap tindakan yang butuh akun:
/// gabung PB, bayar, menghubungi toko, mendaftar lomba, dan sejenisnya.
///
/// [destination] dibuka otomatis setelah tamu itu berhasil masuk, dan
/// [savePb] langsung disimpan. [title] mengganti "Masuk untuk [reason]",
/// dengan [leading] di kirinya.
Future<bool> requireLogin(
  BuildContext context,
  String reason, {
  String? destination,
  String? savePb,
  String? title,
  Widget? leading,
}) async {
  final container = ProviderScope.containerOf(context);
  if (container.read(sessionProvider) != null) return true;
  final after = destination == null
      ? null
      : AfterLogin(destination, savePb: savePb);
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _LoginSheet(
      title: title ?? 'Masuk untuk $reason',
      message: savePb != null
          ? 'Masuk dulu, nanti langsung tersimpan.'
          : after != null
          ? 'Masuk dulu, nanti langsung terbuka.'
          : 'Kamu butuh akun untuk ini.',
      leading: leading,
      onEmail: () {
        container.read(afterLoginProvider.notifier).set(after);
        context.push('/masuk/email');
      },
      onGoogle: () => container.read(afterLoginProvider.notifier).set(after),
    ),
  );
  return false;
}

class _LoginSheet extends StatelessWidget {
  const _LoginSheet({
    required this.title,
    required this.message,
    required this.onEmail,
    required this.onGoogle,
    this.leading,
  });

  final String title;
  final String message;
  final VoidCallback onEmail;
  final VoidCallback onGoogle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbSheetTitle(title, subtitle: message, leading: leading),
          const SizedBox(height: 12),
          GoogleButton(
            before: () {
              onGoogle();
              Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () {
              Navigator.of(context).pop();
              onEmail();
            },
            icon: const Icon(Icons.mail_outline_rounded, size: 20),
            label: const YbFitLabel('Masuk dengan email'),
          ),
          const SizedBox(height: 4),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(44, 48),
              foregroundColor: YbColors.muted,
              textStyle: YbText.body(size: 14, weight: FontWeight.w600),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Nanti saja'),
          ),
        ],
      ),
    ),
  );
}
