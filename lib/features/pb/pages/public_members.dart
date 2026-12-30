import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show initialsOf;
import '../../location/data/place_name.dart';
import '../data/pb_models.dart';

/// Profil member yang memilih tampil ke sesama member (P8c). Jenis member
/// dan kontak tidak pernah ada di sini.
class PublicMember {
  const PublicMember({
    required this.name,
    this.level,
    this.area,
    this.weekdays = const [],
    this.avatarUrl,
  });

  final String name;

  /// Foto profil (alamat web). Null: inisial yang tampil.
  final String? avatarUrl;
  final Level? level;
  final String? area;
  final List<int> weekdays;

  String get summary => [
    if (level != null) 'Level ${level!.label}',
    ?area,
    if (weekdays.isNotEmpty) weekdays.map((d) => dayShort[d] ?? '').join(', '),
  ].join(' · ');
}

PublicMember publicMemberFromRow(Map<String, dynamic> r) => PublicMember(
  name: r['name'] as String,
  level: r['level'] == null ? null : Level.values.byName(r['level'] as String),
  area: switch (r['area']) {
    final String area => cityName(area),
    _ => null,
  },
  weekdays: [for (final d in (r['weekdays'] as List? ?? const [])) d as int],
  // Server yang belum diperbarui tidak mengirim kolom ini.
  avatarUrl: r['avatar_url'] as String?,
);

/// Member publik sebuah PB. Di mode lokal belum ada profil pemain lain di HP
/// ini, jadi daftarnya kosong dan hanya jumlah yang tampil.
final publicMembersProvider = FutureProvider.family<List<PublicMember>, String>(
  (ref, pbId) async {
    final client = ref.watch(supabaseClientProvider);
    if (client == null) return const [];
    final rows = await client.rpc('pb_public_members', params: {'p_pb': pbId});
    return [
      for (final r in rows as List)
        publicMemberFromRow(r as Map<String, dynamic>),
    ];
  },
);

/// Bagian "Member" di Detail PB (P8c): papan jumlah member, lalu profil yang
/// dibuka pemiliknya.
class PublicMembersSection extends ConsumerWidget {
  const PublicMembersSection({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(publicMembersProvider(pb.id)).value ?? const [];
    final hidden = (pb.memberCount - list.length).clamp(0, 1 << 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CountBoard(
          pb: pb,
          note: list.isEmpty
              ? 'Profil member hanya tampil kalau pemiliknya memilih menampilkannya.'
              : hidden > 0
              ? '$hidden member lain memilih tidak menampilkan profilnya.'
              : null,
        ),
        if (list.isNotEmpty) ...[
          const SizedBox(height: 12),
          YbPagedGroup<PublicMember>(
            items: list,
            itemBuilder: (m) => YbListRow(
              leading: YbAvatar(
                initialsOf(m.name),
                size: 40,
                photoPath: m.avatarUrl,
              ),
              title: m.name,
              subtitle: m.summary.isEmpty ? 'Member' : m.summary,
              onTap: () => showPublicMemberSheet(context, m),
            ),
          ),
        ],
      ],
    );
  }
}

/// Papan jumlah member dan sisa tempat, dengan keterangan kecil di bawahnya.
class _CountBoard extends StatelessWidget {
  const _CountBoard({required this.pb, this.note});

  final Pb pb;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final left = pb.quota - pb.memberCount;
    // Sama dengan label di foto PB: yang tutup tidak menjanjikan tempat.
    final full = pb.isFull;
    return YbCard(
      look: YbCardLook.board,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wrap: di layar sempit sisa tempat turun ke baris berikutnya.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text.rich(
                TextSpan(
                  text: '${pb.memberCount}',
                  style: YbText.score(size: 34, color: YbColors.onNight),
                  children: [
                    TextSpan(
                      text: ' member',
                      style: YbText.body(
                        size: 16,
                        weight: FontWeight.w600,
                        color: YbColors.onNight,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                full ? 'Slot penuh' : '$left tempat lagi',
                style: YbText.body(
                  size: 16,
                  weight: FontWeight.w700,
                  color: full ? YbColors.onNight : YbColors.accent,
                ),
              ),
            ],
          ),
          if (note != null) ...[
            Divider(
              height: 21,
              color: YbColors.onNight.withValues(alpha: 0.24),
            ),
            Text(
              note!,
              style: YbText.body(
                size: 13,
                color: YbColors.onNight.withValues(alpha: 0.84),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Profil pemain (P8d).
Future<void> showPublicMemberSheet(BuildContext context, PublicMember m) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        // Bisa digulir supaya tidak meluber di layar kecil atau teks besar.
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                YbAvatar(
                  initialsOf(m.name),
                  size: 72,
                  photoPath: m.avatarUrl,
                  zoomable: m.avatarUrl != null,
                ),
                const SizedBox(height: 12),
                Text(
                  m.name,
                  style: YbText.display(size: 22),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                YbGroup(
                  children: [
                    YbListRow(
                      icon: Icons.bar_chart_rounded,
                      title: 'Level',
                      subtitle: m.level?.label ?? 'Belum diisi',
                    ),
                    YbListRow(
                      icon: Icons.place_outlined,
                      title: 'Lokasi',
                      subtitle: m.area ?? 'Belum diisi',
                    ),
                    YbListRow(
                      icon: Icons.event_outlined,
                      title: 'Hari main',
                      subtitle: m.weekdays.isEmpty
                          ? 'Belum diisi'
                          : m.weekdays.map((d) => dayNames[d]).join(', '),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Kontak tidak ditampilkan. Ajak main lewat pengurus PB.',
                  style: YbText.body(size: 13, color: YbColors.muted),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
