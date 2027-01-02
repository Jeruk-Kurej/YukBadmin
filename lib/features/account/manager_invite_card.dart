import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/fit_text.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/ask_server.dart' show RequestFailure;
import '../manage/data/manager_invite.dart' show ManagerInvite;
import '../manage/state/manage_providers.dart' show manageProvider;
import '../manage/state/manager_invites.dart' show managerNewsProvider;
import '../pb/pages/pb_avatar.dart';
import '../pb/state/providers.dart' show pbListProvider;

/// Ajakan jadi pengurus yang belum dijawab, di Beranda dan Akun. Yang diajak
/// sering mengira sudah jadi pengurus, lalu mencarinya di tempat ganti mode;
/// di Notifikasi saja ajakannya tidak ketemu.
class ManagerInviteCards extends ConsumerWidget {
  const ManagerInviteCards({super.key, required this.padding});

  /// Jarak di sekeliling tiap kartu.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invites = ref.watch(managerNewsProvider).invites;
    // Kartunya datang setelah halamannya tampil, dan hilang begitu dijawab.
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final invite in invites)
            Padding(
              key: ValueKey(invite.pbId),
              padding: padding,
              child: _InviteCard(invite),
            ),
        ],
      ),
    );
  }
}

/// Satu ajakan. Warnanya sama dengan ajakan "Punya PB sendiri?" di Akun: PB
/// selalu biru malam beraksen limau.
class _InviteCard extends ConsumerWidget {
  const _InviteCard(this.invite);

  final ManagerInvite invite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:pbId, :pbName, :from, at: _) = invite;
    final pb = ref
        .watch(pbListProvider)
        .value
        ?.where((p) => p.id == pbId)
        .firstOrNull;
    return Container(
      margin: const EdgeInsets.only(right: 3, bottom: 5),
      decoration: YbDepth.pop(YbColors.night).copyWith(
        boxShadow: [
          BoxShadow(color: YbColors.accent, offset: const Offset(3, 5)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: YbNetPattern(
              color: YbColors.accent.withValues(alpha: 0.35),
              fadeInFrom: 0.45,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(
                      child: PbAvatar(
                        name: pbName,
                        pb: pb,
                        back: YbBrand.nightRaised,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: YbFitText(
                              'Jadi pengurus $pbName?',
                              style: YbText.display(
                                size: 17,
                                color: YbColors.onNight,
                              ),
                              minSize: 16,
                              maxLines: 4,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Ajakan dari ${from.isEmpty ? 'pemilik PB' : from}',
                            style: YbText.body(
                              size: 13,
                              color: YbColors.onNight.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ManagerInviteAnswer(invite, back: YbColors.night),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Menjawab ajakan jadi pengurus. Tombolnya sama dengan jawaban ajakan main.
class ManagerInviteAnswer extends ConsumerStatefulWidget {
  const ManagerInviteAnswer(
    this.invite, {
    super.key,
    this.back = Colors.transparent,
    this.onNight = true,
  });

  final ManagerInvite invite;

  /// False di kartu terang, misalnya di Notifikasi.
  final bool onNight;

  /// Lihat [NightLineButton.back].
  final Color back;

  @override
  ConsumerState<ManagerInviteAnswer> createState() =>
      _ManagerInviteAnswerState();
}

class _ManagerInviteAnswerState extends ConsumerState<ManagerInviteAnswer> {
  /// Jawaban yang sedang dikirim.
  bool? _sending;

  Future<void> _answer(bool accept) async {
    // Setelah terjawab ajakan ini hilang, jadi semuanya diambil sebelum
    // menunggu.
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final manage = ref.read(manageProvider.notifier);
    final (:pbId, :pbName, from: _, at: _) = widget.invite;
    HapticFeedback.lightImpact();
    setState(() => _sending = accept);
    var text = accept
        ? 'Kamu sekarang pengurus $pbName.'
        : 'Kamu menolak ajakan $pbName.';
    String? opened;
    try {
      opened = await ref
          .read(managerNewsProvider.notifier)
          .answer(pbId, accept: accept);
    } on RequestFailure catch (error) {
      text = error.message;
    }
    if (mounted) setState(() => _sending = null);

    void say(String text, {SnackBarAction? action}) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
    say(
      text,
      action: opened == null
          ? null
          : SnackBarAction(
              label: 'Buka',
              onPressed: () async {
                final error = await manage.switchPb(opened!);
                error == null ? router.go('/kelola/beranda') : say(error);
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      for (final (accept, label) in [(true, 'Terima'), (false, 'Tolak')])
        Expanded(
          child: widget.onNight
              ? NightLineButton(
                  label: label,
                  chosen: _sending == accept,
                  back: widget.back,
                  onPressed: _sending == null ? () => _answer(accept) : null,
                )
              : FilledButton(
                  style: accept
                      ? null
                      : FilledButton.styleFrom(
                          backgroundColor: YbColors.quiet,
                          foregroundColor: YbColors.ink,
                        ),
                  onPressed: _sending == null ? () => _answer(accept) : null,
                  child: _sending == accept
                      ? const YbLoading(radius: 10)
                      : Text(label),
                ),
        ),
    ],
  );
}

/// Tombol bergaris di atas dasar gelap. [chosen]: baru saja ditekan.
class NightLineButton extends StatelessWidget {
  const NightLineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.chosen = false,
    this.back = Colors.transparent,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool chosen;

  /// Dasarnya selama belum ditekan, untuk menutup pola di belakangnya.
  final Color back;

  @override
  Widget build(BuildContext context) {
    final ink = chosen ? YbColors.onAccent : YbColors.onNight;
    final fill = chosen ? YbColors.accent : back;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        backgroundColor: fill,
        disabledBackgroundColor: fill,
        foregroundColor: ink,
        disabledForegroundColor: chosen ? ink : ink.withValues(alpha: 0.6),
        side: BorderSide(
          color: chosen
              ? YbColors.accent
              : YbColors.onNight.withValues(alpha: 0.6),
          width: 1.5,
        ),
      ),
      onPressed: onPressed,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, softWrap: false),
      ),
    );
  }
}
