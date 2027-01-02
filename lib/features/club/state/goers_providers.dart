import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/supabase_config.dart';
import '../../pb/pages/public_members.dart'
    show PublicMember, publicMemberFromRow;

/// Satu sesi dan jumlah yang ikut. Jumlahnya bagian dari kunci, supaya
/// daftarnya diambil ulang setelah ada yang menjawab.
typedef GoersKey = ({String eventId, int going});

/// Yang ikut satu sesi dan memilih profilnya terlihat, selain diri sendiri.
/// Kosong di mode lokal, atau kalau servernya belum punya fungsinya: hanya
/// jumlahnya yang tampil.
final sessionGoersProvider = FutureProvider.autoDispose
    .family<List<PublicMember>, GoersKey>((ref, key) async {
      final client = ref.watch(supabaseClientProvider);
      if (client == null || key.going == 0) return const [];
      try {
        final rows = await client.rpc<List<dynamic>>(
          'event_public_goers',
          params: {'p_event': key.eventId},
        );
        return [
          for (final r in rows) publicMemberFromRow(r as Map<String, dynamic>),
        ];
      } on Object {
        return const [];
      }
    });

/// "Kamu, Andi, dan 7 lainnya ikut". [names] tidak memuat diri sendiri.
String goersLine(List<String> names, {required int going, required bool mine}) {
  if (going == 0) return 'Belum ada yang ikut';
  final known = [if (mine) 'Kamu', ...names];
  if (known.isEmpty) return '$going orang ikut';
  if (going == 1) return mine ? 'Baru kamu yang ikut' : '${known.first} ikut';
  final shown = known.take(2).toList();
  final rest = going - shown.length;
  if (rest <= 0) return '${shown.join(' dan ')} ikut';
  return shown.length == 1
      ? '${shown.first} dan $rest lainnya ikut'
      : '${shown.join(', ')}, dan $rest lainnya ikut';
}
