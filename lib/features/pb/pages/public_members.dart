import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/fit_text.dart' show ybCompact, ybWithText;
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/people.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show initialsOf;
import '../../location/data/place_name.dart';
import '../data/pb_models.dart';
import 'level_guide.dart' show levelMeanings;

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

/// "Andi, Citra, dan 24 member lain". [names] hanya yang membuka profilnya,
/// [count] jumlah semua membernya.
String membersLine(List<String> names, int count) {
  if (names.isEmpty) return '$count member';
  final shown = names.take(2).toList();
  final rest = count - shown.length;
  return joinWords([...shown, if (rest > 0) '$rest member lain']);
}

/// Sisa tempat di PB ini, untuk ditulis di belakang jumlah membernya.
String pbSeats(Pb pb) =>
    pb.isFull ? 'slot penuh' : 'sisa ${pb.quota - pb.memberCount} tempat';

String _first(PublicMember m) => m.name.split(' ').first;

/// Pita di bawah foto PB: wajah membernya, lalu siapa saja dan sisa tempatnya.
/// Ditekan untuk melihat daftarnya.
class PbMembersBand extends ConsumerWidget {
  const PbMembersBand({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(publicMembersProvider(pb.id)).value ?? const [];
    return Material(
      color: YbColors.surface,
      child: InkWell(
        onTap: list.isEmpty ? null : () => showPublicMembersSheet(context, pb),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (list.isNotEmpty) ...[
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: YbFaces(
                            initials: [
                              for (final m in list) initialsOf(m.name),
                            ],
                            photos: [for (final m in list) m.avatarUrl],
                            total: math.max(pb.memberCount, list.length),
                            size: 42,
                            ring: YbColors.surface,
                          ),
                        ),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: YbColors.muted,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              Text.rich(
                TextSpan(
                  text: membersLine([
                    for (final m in list) _first(m),
                  ], pb.memberCount),
                  style: YbText.body(size: 14, weight: FontWeight.w700),
                  children: [
                    TextSpan(
                      text: ' · ${pbSeats(pb)}',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bagian "Member" di halaman PB (P8c): wajah, nama, dan level yang membuka
/// profilnya, paling banyak dua baris.
class PublicMembersGrid extends ConsumerWidget {
  const PublicMembersGrid({super.key, required this.pb});

  final Pb pb;

  static const _max = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(publicMembersProvider(pb.id)).value ?? const [];
    if (list.isEmpty) {
      return Text(
        'Profil member tampil kalau pemiliknya memilih menampilkannya.',
        style: YbText.body(size: 13, color: YbColors.muted),
      );
    }
    final total = math.max(pb.memberCount, list.length);
    final all = total > _max || list.length < total;
    final shown = list.take(all ? _max - 1 : _max).toList();
    final columns = ybCompact(context) ? 3 : 4;
    final cells = [
      for (final m in shown)
        _Face(
          circle: YbAvatar(
            initialsOf(m.name),
            size: 58,
            photoPath: m.avatarUrl,
          ),
          name: _first(m),
          level: m.level == null ? null : 'Level ${m.level!.label}',
          onTap: () => showPublicMemberSheet(context, m),
        ),
      if (all)
        _Face(
          circle: Container(
            width: 58,
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: YbColors.quiet,
              shape: BoxShape.circle,
            ),
            child: Text(
              '+${total - shown.length}',
              textScaler: TextScaler.noScaling,
              style: YbText.score(size: 24),
            ),
          ),
          name: 'Lihat semua',
          link: true,
          onTap: () => showPublicMembersSheet(context, pb),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          for (var i = 0; i < cells.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = i; c < i + columns; c++)
                    Expanded(
                      child: c < cells.length ? cells[c] : const SizedBox(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Face extends StatelessWidget {
  const _Face({
    required this.circle,
    required this.name,
    this.level,
    this.link = false,
    required this.onTap,
  });

  final Widget circle;
  final String name;
  final String? level;
  final bool link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: [name, ?level].join(', '),
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(YbRadius.md),
      child: Column(
        children: [
          circle,
          const SizedBox(height: 7),
          Text(
            name,
            maxLines: link ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: YbText.body(
              size: 14,
              weight: FontWeight.w600,
              color: link ? YbColors.primary : YbColors.ink,
            ),
          ),
          if (level case final level?)
            Text(level, style: YbText.body(size: 13, color: YbColors.muted)),
        ],
      ),
    ),
  );
}

/// Semua member yang membuka profilnya, lalu jumlah yang tidak.
Future<void> showPublicMembersSheet(BuildContext context, Pb pb) =>
    showYbHalfSheet<void>(
      context,
      builder: (context, controller) => Consumer(
        builder: (context, ref, _) {
          final list =
              ref.watch(publicMembersProvider(pb.id)).value ?? const [];
          final hidden = pb.memberCount - list.length;
          return ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              YbSheetTitle('Member', subtitle: '${pb.memberCount} orang'),
              const SizedBox(height: 8),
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
              if (hidden > 0) ...[
                const SizedBox(height: 12),
                Text(
                  '$hidden member lain memilih tidak menampilkan profilnya.',
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
              ],
            ],
          );
        },
      ),
    );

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
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbSheetTitle(m.name),
              const SizedBox(height: 6),
              Row(
                children: [
                  YbAvatar(
                    initialsOf(m.name),
                    size: 72,
                    photoPath: m.avatarUrl,
                    zoomable: m.avatarUrl != null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: switch (m.level) {
                      final level? => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Level ${level.label}',
                            style: YbText.score(size: 36),
                          ),
                          Text(
                            levelMeanings[level]!.$1,
                            style: YbText.body(color: YbColors.muted),
                          ),
                        ],
                      ),
                      null => Text(
                        'Level belum diisi',
                        style: YbText.body(color: YbColors.muted),
                      ),
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Fact('Lokasi', m.area),
              Divider(height: 1, color: YbColors.line),
              _Fact(
                'Hari main',
                m.weekdays.isEmpty
                    ? null
                    : m.weekdays.map((d) => dayNames[d]).join(', '),
              ),
              const SizedBox(height: 14),
              Text(
                'Mau ajak main? Hubungi pengurus PB.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
          ),
        ),
      ),
    );

/// Satu keterangan: namanya di kiri, isinya di kanan.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: ybWithText(context, 104),
            child: Text(label, style: YbText.body(color: YbColors.muted)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              value ?? 'Belum diisi',
              style: value == null
                  ? YbText.body(color: YbColors.muted)
                  : YbText.body(weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );
}
