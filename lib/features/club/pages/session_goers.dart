import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/half_sheet.dart' show YbSheetTitle;
import '../../../core/widgets/people.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/pages/manage_widgets.dart' show BottomActionBar;
import '../../pb/pages/public_members.dart';
import '../../account/state/avatar.dart' show avatarProvider;
import '../../pb/state/providers.dart' show sessionProvider;
import '../state/goers_providers.dart';

/// "sisa 8 tempat", "penuh", atau null kalau sesinya tanpa kuota.
String? seatsLeft(SessionEvent e) {
  final quota = e.quota;
  if (quota == null) return null;
  final left = quota - e.goingCount;
  return left <= 0 ? 'penuh' : 'sisa $left tempat';
}

/// Wajah bertumpuk yang ikut [event]. Kosong kalau tidak ada yang profilnya
/// terbuka.
class SessionFaces extends ConsumerWidget {
  const SessionFaces({
    super.key,
    required this.event,
    required this.mine,
    required this.size,
    required this.onNight,
  });

  final SessionEvent event;
  final Rsvp? mine;
  final double size;
  final bool onNight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final faces = _facesOf(ref, event, mine);
    if (faces.isEmpty) return const SizedBox.shrink();
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: YbFaces(
        initials: [for (final f in faces) f.$1],
        photos: [for (final f in faces) f.$2],
        total: event.goingCount,
        size: size,
        ring: onNight ? YbColors.night : YbColors.surface,
        onNight: onNight,
      ),
    );
  }
}

List<PublicMember> _goersOf(WidgetRef ref, SessionEvent event) {
  final going = event.goingCount;
  if (going == 0) return const [];
  return ref
          .watch(sessionGoersProvider((eventId: event.id, going: going)))
          .value ??
      const [];
}

/// Inisial dan foto yang ikut, aku paling depan.
List<(String, String?)> _facesOf(
  WidgetRef ref,
  SessionEvent event,
  Rsvp? mine,
) {
  final me = ref.watch(sessionProvider);
  return [
    if (mine == Rsvp.ikut && me != null)
      (me.initials, ref.watch(avatarProvider)),
    for (final g in _goersOf(ref, event)) (initialsOf(g.name), g.avatarUrl),
  ];
}

/// Siapa yang ikut sesi ini: wajah bertumpuk, lalu kalimatnya. Ditekan untuk
/// melihat daftarnya.
class SessionGoers extends ConsumerWidget {
  const SessionGoers({
    super.key,
    required this.event,
    required this.mine,
    this.onNight = true,
    this.size = 44,
    this.showSeats = true,
    this.footer,
  });

  final SessionEvent event;
  final Rsvp? mine;
  final bool onNight;
  final double size;

  /// "sisa 8 tempat" di belakang kalimatnya. Dimatikan kalau jumlahnya sudah
  /// tertulis di dekatnya.
  final bool showSeats;

  /// Tombol jawaban di bawah daftar orangnya.
  final Widget Function(BuildContext sheet)? footer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final going = event.goingCount;
    final joined = mine == Rsvp.ikut;
    final goers = _goersOf(ref, event);
    final ink = onNight ? YbColors.onNight : YbColors.ink;
    final soft = onNight ? YbBrand.nightMuted : YbColors.muted;
    final faces = _facesOf(ref, event, mine);
    final line = goersLine(
      [for (final g in goers) g.name.split(' ').first],
      going: going,
      mine: joined,
    );
    final seats = showSeats ? seatsLeft(event) : null;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (faces.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SessionFaces(
                    event: event,
                    mine: mine,
                    size: size,
                    onNight: onNight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: onNight ? YbColors.accent : YbColors.muted,
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: line,
                  style: YbText.body(
                    size: 14,
                    weight: FontWeight.w700,
                    color: ink,
                  ),
                  children: [
                    if (seats != null)
                      TextSpan(
                        text: ' · $seats',
                        style: YbText.body(size: 14, color: soft),
                      ),
                  ],
                ),
              ),
            ),
            if (faces.isEmpty && going > 0)
              Icon(Icons.chevron_right_rounded, size: 22, color: soft),
          ],
        ),
      ],
    );
    if (going == 0) return body;
    return Semantics(
      button: true,
      hint: 'Lihat siapa yang ikut',
      child: InkWell(
        onTap: () =>
            showGoersSheet(context, event: event, mine: mine, footer: footer),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: ybMinTap),
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Lembar "8 orang ikut": yang profilnya terbuka satu per satu, sisanya hanya
/// jumlah. [choices]: [footer] berisi lebih dari satu tombol, jadi tidak ada
/// yang ditonjolkan.
Future<void> showGoersSheet(
  BuildContext context, {
  required SessionEvent event,
  required Rsvp? mine,
  Widget Function(BuildContext sheet)? footer,
  bool choices = false,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (sheet) =>
      _GoersSheet(event: event, mine: mine, footer: footer, choices: choices),
);

class _GoersSheet extends ConsumerWidget {
  const _GoersSheet({
    required this.event,
    required this.mine,
    this.footer,
    required this.choices,
  });

  final SessionEvent event;
  final Rsvp? mine;
  final Widget Function(BuildContext sheet)? footer;
  final bool choices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final going = event.goingCount;
    final joined = mine == Rsvp.ikut;
    final async = ref.watch(
      sessionGoersProvider((eventId: event.id, going: going)),
    );
    final goers = async.value ?? const <PublicMember>[];
    final me = ref.watch(sessionProvider);
    final hidden = going - goers.length - (joined ? 1 : 0);
    final seats = seatsLeft(event);
    final d = event.start;
    final foot = footer?.call(context);
    return SafeArea(
      top: false,
      // Bar tombolnya sudah memberi ruang untuk area bawah HP.
      bottom: foot == null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
            child: YbSheetTitle(
              going == 0 ? 'Belum ada yang ikut' : '$going orang ikut',
              subtitle:
                  '${formatFullDate(d)}, '
                  '${event.timeRange.split('–').first}.'
                  '${seats == null ? '' : ' ${seats[0].toUpperCase()}${seats.substring(1)}.'}',
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              children: [
                if (joined && me != null)
                  _Person(
                    initials: me.initials,
                    photo: ref.watch(avatarProvider),
                    name: 'Kamu',
                  ),
                for (final g in goers)
                  _Person(
                    initials: initialsOf(g.name),
                    photo: g.avatarUrl,
                    name: g.name,
                    note: g.level == null ? null : 'Level ${g.level!.label}',
                    onTap: () => showPublicMemberSheet(context, g),
                  ),
                if (async.isLoading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: YbLoading(radius: 10)),
                  )
                else if (hidden > 0)
                  _Person(
                    name: joined || goers.isNotEmpty
                        ? '$hidden orang lainnya'
                        : '$hidden orang',
                    note: 'Memilih tidak menampilkan profilnya',
                  ),
              ],
            ),
          ),
          if (foot != null)
            BottomActionBar(
              form: choices || mine != null,
              children: [Expanded(child: foot)],
            ),
        ],
      ),
    );
  }
}

class _Person extends StatelessWidget {
  const _Person({
    this.initials,
    this.photo,
    required this.name,
    this.note,
    this.onTap,
  });

  /// Null: kelompok orang yang tidak disebut namanya.
  final String? initials;
  final String? photo;
  final String name;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: YbColors.line)),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 44,
            child: initials == null
                ? Icon(Icons.group_outlined, color: YbColors.primary)
                : YbAvatar(initials!, size: 44, photoPath: photo),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: YbText.body(weight: FontWeight.w600)),
                if (note != null)
                  Text(
                    note!,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Dua tombol jawaban di atas biru malam. Setelah dijawab, yang tampil
/// jawabannya dan tombol Ubah.
class SessionAnswerButtons extends StatelessWidget {
  const SessionAnswerButtons({
    super.key,
    required this.event,
    required this.memberId,
    required this.mine,
    required this.onJoin,
    required this.onDecline,
    required this.onCancel,
    this.sending = false,
    this.onNight = true,
    this.joinOnly = false,
  });

  final SessionEvent event;
  final String memberId;
  final Rsvp? mine;
  final VoidCallback onJoin;
  final VoidCallback onDecline;

  /// Mengubah jawaban yang sudah "ikut".
  final VoidCallback onCancel;
  final bool sending;
  final bool onNight;

  /// Di lembar daftar yang ikut: selama belum dijawab cukup tombol ikut.
  final bool joinOnly;

  @override
  Widget build(BuildContext context) {
    final quiet = onNight
        ? YbButtons.onNight
        : FilledButton.styleFrom(
            backgroundColor: YbColors.quiet,
            foregroundColor: YbColors.ink,
          );
    final pad = const ButtonStyle(
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
    );
    Widget fit(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, softWrap: false));
    final answered = mine;
    final join = event.isFull ? 'Masuk daftar tunggu' : 'Ikut main';
    if (answered == null && joinOnly) {
      return FilledButton(
        onPressed: sending ? null : onJoin,
        child: sending ? const YbLoading(radius: 10) : fit(join),
      );
    }
    if (answered == null) {
      return Row(
        children: [
          Expanded(
            flex: 17,
            child: FilledButton(
              style: pad,
              onPressed: sending ? null : onJoin,
              child: sending ? const YbLoading(radius: 10) : fit(join),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 10,
            child: FilledButton(
              style: pad.merge(quiet),
              onPressed: sending ? null : onDecline,
              child: fit('Tidak bisa'),
            ),
          ),
        ],
      );
    }
    final (text, icon) = switch (answered) {
      Rsvp.ikut => ('Kamu ikut', Icons.check_rounded),
      Rsvp.tidak => ('Kamu tidak ikut', null),
      Rsvp.tunggu => (
        'Daftar tunggu ke-${event.waitPosition(memberId) ?? 1}',
        Icons.hourglass_empty_rounded,
      ),
    };
    final color = answered == Rsvp.tidak
        ? (onNight ? YbColors.onNight : YbColors.ink)
        : (onNight ? YbColors.accent : YbColors.success);
    return Row(
      children: [
        Expanded(
          flex: 17,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(YbRadius.button),
              border: Border.all(
                color: onNight ? YbBrand.nightRaised : YbColors.edge,
                width: 1.5,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20, color: color),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    text,
                    style: YbText.body(
                      size: 15,
                      weight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 10,
          child: FilledButton(
            style: pad.merge(quiet),
            onPressed: sending
                ? null
                : answered == Rsvp.tidak
                ? onJoin
                : onCancel,
            child: sending
                ? const YbLoading(radius: 10)
                : Semantics(
                    label: 'Ubah jawaban',
                    excludeSemantics: true,
                    child: fit('Ubah'),
                  ),
          ),
        ),
      ],
    );
  }
}
