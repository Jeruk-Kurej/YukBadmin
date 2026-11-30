import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/join_request.dart';
import '../data/pb_models.dart';
import 'join_request_providers.dart';
import 'join_status.dart';
import 'providers.dart';

/// Dari mana status gabung diketahui.
enum JoinSource {
  /// Permintaan gabung di app. Statusnya diubah pengurus, bukan pemain.
  app,

  /// Pemain menghubungi pengurus lewat WhatsApp. App tidak bisa membaca
  /// balasannya, jadi pemain menandai statusnya sendiri.
  whatsapp,
}

/// Tahap gabung yang sama untuk kedua sumber.
enum JoinStage {
  menunggu('Menunggu'),
  dibalas('Sudah dibalas'),
  diterima('Diterima'),
  ditolak('Ditolak'),
  batal('Tidak jadi');

  const JoinStage(this.label);
  final String label;
}

/// Satu PB yang sedang atau sudah dicoba digabungi.
class JoinProgress {
  const JoinProgress({
    required this.pb,
    required this.source,
    required this.stage,
    required this.at,
    this.followUp = false,
  });

  final Pb pb;
  final JoinSource source;
  final JoinStage stage;

  /// Waktu permintaan dikirim atau pengurus dihubungi.
  final DateTime at;

  /// Lewat WhatsApp dan belum dibalas lebih dari dua hari.
  final bool followUp;

  bool get done => stage == JoinStage.diterima;
}

/// Semua upaya gabung akun ini dalam satu daftar, terbaru di atas.
///
/// Permintaan di app adalah jalur utama. Kalau PB yang sama juga pernah
/// dihubungi lewat WhatsApp, status dari app yang dipakai karena datang dari
/// pengurus. Permintaan yang dibatalkan pemain tidak ditampilkan.
final myJoinsProvider = Provider<List<JoinProgress>>((ref) {
  ref.watch(joinRequestsProvider);
  final requests = ref.read(joinRequestsProvider.notifier).mine();
  final contacted = ref.watch(contactedPbProvider);
  final records = ref.watch(joinStatusProvider);
  final pbs = {
    for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
      pb.id: pb,
  };
  final now = ref.watch(nowProvider)();

  final out = <String, JoinProgress>{};
  for (final r in requests) {
    final pb = pbs[r.pbId];
    if (pb == null || r.status == JoinRequestStatus.dibatalkan) continue;
    out[pb.id] = JoinProgress(
      pb: pb,
      source: JoinSource.app,
      stage: switch (r.status) {
        JoinRequestStatus.menunggu => JoinStage.menunggu,
        JoinRequestStatus.diterima => JoinStage.diterima,
        JoinRequestStatus.ditolak => JoinStage.ditolak,
        JoinRequestStatus.dibatalkan => JoinStage.batal,
      },
      at: r.createdAt,
    );
  }
  for (final (pb, at) in contacted) {
    if (out.containsKey(pb.id)) continue;
    final record = joinRecordFor(records, pb.id, at);
    out[pb.id] = JoinProgress(
      pb: pb,
      source: JoinSource.whatsapp,
      stage: switch (record.status) {
        JoinStatus.menunggu => JoinStage.menunggu,
        JoinStatus.dibalas => JoinStage.dibalas,
        JoinStatus.diterima => JoinStage.diterima,
        JoinStatus.batal => JoinStage.batal,
      },
      at: at,
      followUp: record.needsFollowUp(now),
    );
  }
  return out.values.toList()..sort((a, b) => b.at.compareTo(a.at));
});
