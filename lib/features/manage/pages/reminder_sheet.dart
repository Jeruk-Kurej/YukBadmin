import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/date_picker.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/time_wheel.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_shell.dart' show formatSessionDate;
import 'manage_widgets.dart';

/// Pilihan pengulangan pengingat otomatis: jarak harinya dan tulisannya.
const reminderRepeats = <(int?, String)>[
  (null, 'Sekali'),
  (1, 'Tiap hari'),
  (3, 'Tiap 3 hari'),
  (7, 'Tiap minggu'),
];

/// "lagi jam 13.53" kalau masih hari ini, selain itu "lagi besok 13.53":
/// jedanya sehari, jadi tidak pernah lebih jauh dari besok.
String remindAgainLabel(DateTime at, DateTime now) {
  // Dibulatkan ke atas supaya tombolnya sudah hidup pada menit yang tertulis.
  final whole = DateTime(at.year, at.month, at.day, at.hour, at.minute);
  final shown = whole.isBefore(at)
      ? whole.add(const Duration(minutes: 1))
      : whole;
  final today = DateUtils.isSameDay(shown, now);
  return 'lagi ${today ? 'jam' : 'besok'} ${SessionEvent.hmOf(shown)}';
}

/// Sesudah sekian hari dari akhir sesi, server mengirim pengingat yang
/// berulang paling sering seminggu sekali (run_due_reminders).
const weeklyReminderAfterDays = 30;

/// "Otomatis besok 15.45, tiap hari". Null kalau tidak diatur. [ended]: akhir
/// sesinya, karena tagihan yang sudah lama diingatkan seminggu sekali.
String? autoReminderLabel(Due due, DateTime now, {DateTime? ended}) {
  final at = due.remindNextAt;
  if (at == null) return null;
  // Server mengirimnya beberapa saat setelah waktunya lewat.
  if (!at.isAfter(now)) return 'Otomatis sebentar lagi';
  final day = switch (formatSessionDate(at, now)) {
    'Hari ini' => 'hari ini',
    'Besok' => 'besok',
    final other => other,
  };
  final weekly =
      ended != null && now.difference(ended).inDays >= weeklyReminderAfterDays;
  final repeat = switch (due.remindEveryDays) {
    null => 'sekali',
    < 7 when weekly => 'tiap minggu',
    1 => 'tiap hari',
    7 => 'tiap minggu',
    final days => 'tiap $days hari',
  };
  return 'Otomatis $day ${SessionEvent.hmOf(at)}, $repeat';
}

/// Bawaan saat pengingat otomatis dinyalakan: besok di jam yang sama,
/// dibulatkan ke atas ke kelipatan 5 menit seperti roda jam.
DateTime defaultReminderTime(DateTime now) => DateTime(
  now.year,
  now.month,
  now.day + 1,
  now.hour,
  (now.minute / 5).ceil() * 5,
);

/// Untuk layar yang memuat keadaan pengingat: selama ada jeda atau jadwal,
/// tulisan "2 jam lalu" dan "besok 15.45" diperbarui tiap menit, dan tombolnya
/// hidup lagi begitu jedanya habis.
mixin ReminderClock<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  Timer? _clock;

  /// Dipanggil tiap kali layar digambar, jadi timernya selalu satu.
  void keepReminderFresh(SessionEvent event, DateTime now) {
    _clock?.cancel();
    final changes = [
      ?event.nextRemindAt(now),
      for (final d in event.dues.values)
        if (d.remindNextAt case final at? when at.isAfter(now)) at,
    ];
    if (changes.isEmpty) return;
    var wait = const Duration(minutes: 1);
    for (final at in changes) {
      final left = at.difference(now);
      if (left < wait) wait = left;
    }
    _clock = Timer(wait, () {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }
}

/// Lembar "Ingatkan": kirim sekarang atau atur pengingat otomatis. Untuk satu
/// [memberId], atau semua yang belum bayar kalau null.
Future<void> showReminderSheet(
  BuildContext context, {
  required String eventId,
  String? memberId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _ReminderSheet(eventId: eventId, memberId: memberId),
);

/// Pilihan pengingat otomatis yang tampil di lembar.
typedef _Plan = ({bool on, DateTime at, int? everyDays});

class _ReminderSheet extends ConsumerStatefulWidget {
  const _ReminderSheet({required this.eventId, required this.memberId});

  final String eventId;
  final String? memberId;

  @override
  ConsumerState<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends ConsumerState<_ReminderSheet>
    with ReminderClock {
  /// Null selama belum ada yang diubah, jadi jadwal yang digeser server tetap
  /// terbaca di lembar yang sedang terbuka.
  _Plan? _draft;
  String? _sendError;
  String? _planError;

  /// Selama dikirim tombolnya tetap tampak aktif, walau jedanya sudah mulai.
  var _sending = false;
  var _saving = false;

  bool get _all => widget.memberId == null;

  void _edit(_Plan plan) => setState(() {
    _draft = plan;
    _planError = null;
  });

  Future<void> _pickDate(_Plan plan) async {
    final now = ref.read(nowProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final day = await pickYbDate(
      context,
      title: 'Tanggal pengingat',
      initial: plan.at.isBefore(today) ? today : plan.at,
      first: today,
      last: DateTime(now.year + 1, now.month, now.day),
    );
    if (day == null || !mounted) return;
    _edit((
      on: true,
      at: DateTime(day.year, day.month, day.day, plan.at.hour, plan.at.minute),
      everyDays: plan.everyDays,
    ));
  }

  Future<void> _pickTime(_Plan plan) async {
    final at = plan.at;
    final minutes = await showYbTimeWheel(
      context,
      title: 'Jam pengingat',
      initialMinutes: at.hour * 60 + at.minute,
    );
    if (minutes == null || !mounted) return;
    _edit((
      on: true,
      at: DateTime(at.year, at.month, at.day, minutes ~/ 60, minutes % 60),
      everyDays: plan.everyDays,
    ));
  }

  /// Hasil yang gagal ditulis di lembar. Kalau lembarnya sudah ditutup,
  /// lewat pesan singkat di halamannya.
  void _fail(
    ScaffoldMessengerState messenger,
    String text,
    void Function(String text) show,
  ) {
    if (mounted) {
      setState(() => show(text));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(text)));
    }
  }

  void _finish(ScaffoldMessengerState messenger, String text) {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Server menolak, jadi perubahannya tidak akan dikirim ulang.
  bool _refused(ProviderContainer container) =>
      container.read(syncStatusProvider) == SyncStatus.ditolak;

  Future<bool> _send(ScaffoldMessengerState messenger) async {
    final notifier = ref.read(manageProvider.notifier);
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _sending = true;
      _sendError = null;
    });
    if (widget.memberId case final id?) {
      notifier.remind(widget.eventId, id);
    } else {
      notifier.remindAll(widget.eventId);
    }
    final saved = await notifier.saved();
    if (!saved) {
      _sending = false;
      _fail(
        messenger,
        _refused(container)
            ? 'Pengingat belum terkirim karena ditolak server. Coba lagi nanti.'
            : 'Pengingat belum terkirim. Periksa koneksi internetmu; nanti '
                  'dikirim sendiri.',
        (text) => _sendError = text,
      );
    }
    return saved;
  }

  Future<bool> _save(
    ScaffoldMessengerState messenger,
    _Plan plan,
    List<String> memberIds,
  ) async {
    if (plan.on && !plan.at.isAfter(ref.read(nowProvider)())) {
      setState(
        () => _planError =
            'Waktunya sudah lewat. Pilih tanggal atau jam yang akan datang.',
      );
      return false;
    }
    final notifier = ref.read(manageProvider.notifier);
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _saving = true;
      _draft = plan;
      _planError = null;
    });
    notifier.setReminder(
      widget.eventId,
      memberIds,
      at: plan.on ? plan.at : null,
      everyDays: plan.everyDays,
    );
    final saved = await notifier.saved();
    if (!saved) {
      _saving = false;
      final what = plan.on
          ? 'Pengingat otomatis belum tersimpan'
          : 'Pengingat otomatis belum dimatikan';
      _fail(
        messenger,
        _refused(container)
            ? '$what karena ditolak server. Coba lagi nanti.'
            : '$what. Periksa koneksi internetmu; nanti dicoba lagi sendiri.',
        (text) => _planError = text,
      );
    }
    return saved;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final hasServer = ref.watch(supabaseClientProvider) != null;
    final now = ref.watch(nowProvider)();
    final event = state.eventById(widget.eventId);
    if (event != null) keepReminderFresh(event, now);
    final rows = <(Member, Due)>[
      for (final entry in (event?.dues ?? const <String, Due>{}).entries)
        if (widget.memberId == null || widget.memberId == entry.key)
          if (state.memberById(entry.key) case final member?)
            (member, entry.value),
    ];
    final unpaid = [
      for (final r in rows)
        if (r.$2.remindable) r,
    ];

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: event == null || unpaid.isEmpty
            ? const YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.check_circle_outline_rounded,
                title: 'Tidak perlu diingatkan',
                message:
                    'Iurannya sudah lunas, dibatalkan, atau bukti transfernya '
                    'sedang menunggu dicek.',
              )
            : _content(context, event, rows, unpaid, now, hasServer),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    SessionEvent event,
    List<(Member, Due)> rows,
    List<(Member, Due)> unpaid,
    DateTime now,
    bool hasServer,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    // Yang tanpa akun hanya bisa dihubungi lewat WhatsApp.
    final reachable = [
      for (final r in unpaid)
        if (r.$1.account != null) r,
    ];
    final withoutAccount = unpaid.length - reachable.length;
    final waiting = [
      for (final r in reachable)
        if (r.$2.remindedRecently(now)) r.$2.remindAgainAt!,
    ]..sort();
    final ready = reachable.length - waiting.length;
    // Yang buktinya sedang dicek ikut diatur: kalau ditolak, jadwalnya jalan.
    final planned = [
      for (final r in rows)
        if (r.$1.account != null && r.$2.canSchedule) r,
    ];
    final first = rows.firstOrNull?.$1.name.split(' ').first ?? 'member';
    final when = formatSessionDate(event.start, now);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            _all ? 'Ingatkan semua' : 'Ingatkan $first',
            style: YbText.display(size: 22),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _all
              ? '${unpaid.length} orang belum bayar · ${event.title}, $when'
              : '${formatRupiah(rows.first.$2.remaining)} · ${event.title}, $when',
          style: YbText.label(),
        ),
        const SizedBox(height: 16),
        if (reachable.isNotEmpty)
          YbSubmitButton(
            style: FilledButton.styleFrom(
              disabledForegroundColor: YbColors.ink,
            ),
            onSubmit: ready > 0 || _sending ? () => _send(messenger) : null,
            onDone: () => _finish(
              messenger,
              _all
                  ? '$ready pengingat terkirim'
                  : 'Pengingat dikirim ke $first',
            ),
            child: Text(
              ready == 0
                  ? 'Bisa dikirim ${remindAgainLabel(waiting.first, now)}'
                  : _all
                  ? 'Kirim sekarang ($ready)'
                  : 'Kirim sekarang',
              textAlign: TextAlign.center,
            ),
          ),
        if (_sendError != null)
          FieldError(_sendError!)
        else if (_all && ready > 0 && waiting.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            '${waiting.length} orang baru diingatkan, jadi dilewati.',
            textAlign: TextAlign.center,
            style: YbText.label(),
          ),
        ],
        if (_all && withoutAccount > 0) ...[
          const SizedBox(height: 12),
          YbGroup(
            children: [
              YbListRow(
                title: '$withoutAccount orang belum punya akun',
                subtitle: 'Ingatkan lewat WhatsApp',
                onTap: () {
                  final router = GoRouter.of(context);
                  Navigator.of(context).pop();
                  router.push('/sesi/${event.id}/pengingat');
                },
              ),
            ],
          ),
        ],
        // Pengingat otomatis dikirim server, jadi tanpa server tidak ada.
        if (hasServer && planned.isNotEmpty) ...[
          const SizedBox(height: 16),
          Divider(height: 1, color: YbColors.line),
          const SizedBox(height: 8),
          ..._schedule(messenger, planned, now),
        ],
      ],
    );
  }

  List<Widget> _schedule(
    ScaffoldMessengerState messenger,
    List<(Member, Due)> planned,
    DateTime now,
  ) {
    final saved = {
      for (final (_, due) in planned) (due.remindNextAt, due.remindEveryDays),
    };
    final mixed = saved.length > 1;
    // Jadwal yang berbeda-beda: yang paling dekat jadi titik awal.
    final running = [
      for (final (at, days) in saved)
        if (at != null) (on: true, at: at, everyDays: days),
    ]..sort((a, b) => a.at.compareTo(b.at));
    final _Plan current =
        running.where((p) => p.at.isAfter(now)).firstOrNull ??
        running.firstOrNull ??
        (on: false, at: defaultReminderTime(now), everyDays: 1);
    final plan = _draft ?? current;
    final changed =
        mixed || plan.on != current.on || (plan.on && plan != current);

    return [
      YbSwitchTile(
        title: Text(
          'Pengingat otomatis',
          style: YbText.body(size: 16, weight: FontWeight.w600),
        ),
        subtitle: Text(
          _all
              ? 'Untuk ${planned.length} orang yang punya akun. Berhenti '
                    'sendiri begitu lunas.'
              : 'Berhenti sendiri begitu lunas.',
          style: YbText.label(),
        ),
        value: plan.on,
        onChanged: (on) =>
            _edit((on: on, at: plan.at, everyDays: plan.everyDays)),
      ),
      if (mixed) ...[
        const SizedBox(height: 8),
        Text(
          plan.on
              ? 'Jadwal tiap orang sekarang berbeda. Simpan akan menyamakan '
                    'semuanya.'
              : 'Jadwal tiap orang sekarang berbeda. Simpan akan mematikan '
                    'semuanya.',
          style: YbText.body(size: 14, weight: FontWeight.w600),
        ),
      ],
      if (plan.on) ...[
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: LabeledField(
                label: 'Tanggal',
                child: PickerField(
                  key: const Key('tanggal-pengingat'),
                  icon: Icons.calendar_today_outlined,
                  text: formatSessionDate(plan.at, now),
                  onTap: () => _pickDate(plan),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: LabeledField(
                label: 'Jam',
                child: PickerField(
                  key: const Key('jam-pengingat'),
                  icon: Icons.schedule_rounded,
                  text: SessionEvent.hmOf(plan.at),
                  onTap: () => _pickTime(plan),
                ),
              ),
            ),
          ],
        ),
        LabeledField(
          label: 'Ulangi',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (days, label) in reminderRepeats)
                YbChoiceChip(
                  label: label,
                  selected: plan.everyDays == days,
                  onTap: () => _edit((on: true, at: plan.at, everyDays: days)),
                ),
            ],
          ),
        ),
        if (plan.everyDays case final days? when days < 7)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Lewat $weeklyReminderAfterDays hari dari sesinya, dikirim paling '
              'sering seminggu sekali.',
              style: YbText.label(),
            ),
          ),
      ],
      if (_planError != null) FieldError(_planError!),
      // Tidak ada yang bisa disimpan selama mati dan memang belum pernah diatur.
      if (plan.on || changed || _saving) ...[
        const SizedBox(height: 8),
        YbSubmitButton(
          onSubmit: changed || _saving
              ? () =>
                    _save(messenger, plan, [for (final (m, _) in planned) m.id])
              : null,
          onDone: () => _finish(
            messenger,
            plan.on
                ? 'Pengingat otomatis tersimpan'
                : 'Pengingat otomatis dimatikan',
          ),
          child: const Text('Simpan'),
        ),
      ],
    ];
  }
}
