import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/supabase_config.dart';
import '../../pb/state/providers.dart';

/// Email admin untuk mode lokal, dari `ADMIN_EMAILS` di `env/dev.json`
/// (dipisah koma). Tidak ditulis di repo. Dengan Supabase, admin ditentukan
/// tabel `admins` di server, bukan daftar ini.
final adminEmailsProvider = Provider<Set<String>>((ref) {
  const raw = String.fromEnvironment('ADMIN_EMAILS');
  return {
    for (final e in raw.split(','))
      if (e.trim().isNotEmpty) e.trim().toLowerCase(),
  };
});

/// Apakah pengguna yang masuk adalah admin YukBadmin.
final isAdminProvider = FutureProvider<bool>((ref) async {
  final email = ref.watch(sessionProvider.select((s) => s?.email));
  if (email == null) return false;
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return ref.watch(adminEmailsProvider).contains(email.toLowerCase());
  }
  try {
    return await client.rpc<bool>('is_admin');
  } on Exception {
    return false;
  }
});
