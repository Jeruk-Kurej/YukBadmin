import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../club/state/club_providers.dart' show membershipProvider;
import '../../manage/state/manage_providers.dart' show manageProvider;
import '../data/join_request.dart';
import 'join_request_providers.dart';

/// Hubungan akun ini dengan satu PB, supaya kartu di Cari PB bisa
/// membedakan PB yang diurus, diikuti, atau sedang ditunggu jawabannya.
enum PbRelation {
  pengurus('Kamu pengurus', Icons.verified_user_outlined),
  member('Kamu member', Icons.check_circle_rounded),
  menunggu('Menunggu diterima', Icons.hourglass_top_rounded);

  const PbRelation(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Hubungan akun ini dengan PB [pbId], atau null kalau belum ada.
final pbRelationProvider = Provider.family<PbRelation?, String>((ref, pbId) {
  if (ref.watch(manageProvider.select((s) => s.pb?.id)) == pbId) {
    return PbRelation.pengurus;
  }
  final member = ref.watch(
    membershipProvider.select((list) => list.any((m) => m.pbId == pbId)),
  );
  if (member) return PbRelation.member;
  ref.watch(joinRequestsProvider);
  final mine = ref.read(joinRequestsProvider.notifier).mineFor(pbId);
  return switch (mine?.status) {
    JoinRequestStatus.diterima => PbRelation.member,
    JoinRequestStatus.menunggu => PbRelation.menunggu,
    _ => null,
  };
});
