import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart';
import '../../../core/widgets/fit_text.dart' show YbOneLine, ybStacked;
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../data/club_models.dart' show SessionDue;
import '../data/payment_info.dart';

/// Warna kartu tagihan di halaman PB dan Beranda. Sama di mode terang dan
/// gelap, dan searah dengan nota di ikon app: kuning lalu merah.
extension DueStageLook on DueStage {
  Color get fill => switch (this) {
    DueStage.onTime => YbColors.accent,
    DueStage.late => YbBrand.dueLate,
    DueStage.veryLate => YbBrand.dueVeryLate,
  };

  Color get dots => switch (this) {
    DueStage.onTime => YbBrand.limeDot,
    DueStage.late => YbBrand.dueLateDot,
    DueStage.veryLate => YbBrand.dueVeryLateDot,
  };

  Color get ink =>
      this == DueStage.veryLate ? YbColors.onNight : YbColors.onAccent;
}

/// Nota iuran yang belum dibayar: totalnya di kepala, lalu untuk sesi mana, ke
/// mana mentransfer, dan tombol kirim bukti. Kepalanya limau, lalu berubah
/// warna setelah lewat batas bayar ([DueStageLook]). Kalau iurannya lebih dari
/// satu, yang dibayar bisa dipilih dan satu bukti cukup untuk semuanya. Yang
/// sudah dibayar sebagian hanya ditagih sisanya.
class BillSlip extends StatefulWidget {
  const BillSlip({
    super.key,
    required this.dues,
    required this.memberId,
    required this.system,
    required this.ways,
    required this.now,
    required this.pickProof,
    required this.onSend,
    required this.onSent,
    this.fee = 0,
    this.title,
    this.sendLabel,
    this.managerName,
    this.onAsk,
  });

  /// Iuran yang belum dibayar, dari yang paling lama. Tidak pernah kosong.
  final List<SessionDue> dues;
  final String memberId;
  final DuesSystem system;

  /// Iuran per sesi PB ini tanpa pelatihnya, untuk merinci nominalnya.
  final int fee;
  final List<PaymentWay> ways;
  final DateTime now;

  /// Memilih foto bukti. Null kalau dibatalkan.
  final Future<String?> Function() pickProof;

  /// Hasilnya false kalau buktinya gagal terkirim.
  final Future<bool> Function(List<String> eventIds, String path) onSend;
  final VoidCallback onSent;

  /// Pengganti judul dan tombol bawaan, misalnya untuk bayar sebelum ikut.
  final String? title;
  final String? sendLabel;

  /// Bertanya ke pengurus, untuk PB yang belum menulis cara transfernya.
  final String? managerName;
  final VoidCallback? onAsk;

  @override
  State<BillSlip> createState() => _BillSlipState();
}

class _BillSlipState extends State<BillSlip> {
  /// Sesi yang tidak ikut dibayar kali ini.
  final _skipped = <String>{};
  bool _sending = false;

  List<SessionDue> get _picked => widget.dues.length == 1
      ? widget.dues
      : [
          for (final d in widget.dues)
            if (!_skipped.contains(d.$1.id)) d,
        ];

  PayDeadline _deadline(SessionDue d) => widget.system.deadlineOf(d.$1, d.$2);

  /// Rincian nominal [d]: (nama, rupiah). Kosong kalau tidak ada yang perlu
  /// dirinci, atau pengurus sudah mengganti nominalnya sendiri.
  List<(String, int)> _parts(SessionDue d) {
    final (event, due) = d;
    final sys = widget.system;
    final usage = event.usage[widget.memberId] ?? const Usage();
    final coach = event.coachFee ?? 0;
    final perPerson = sys.timing == DuesTiming.perOrang;
    final counted =
        due.amount == event.feeFor(perPerson ? sys.billFor(usage) : widget.fee);
    return [
      for (final (count, name, price) in [
        (usage.matches, 'match', sys.matchPrice),
        (usage.shuttles, 'shuttlecock', sys.shuttlePrice),
      ])
        if (count > 0) ('$count $name × ${formatRupiah(price)}', count * price),
      if (counted && coach > 0) ...[
        if (!perPerson) ('Iuran sesi', due.amount - coach),
        ('Pelatih', coach),
      ],
    ];
  }

  Future<bool> _send() async {
    final ids = [for (final (e, _) in _picked) e.id];
    final path = await widget.pickProof();
    if (path == null) return false;
    if (mounted) setState(() => _sending = true);
    final sent = await widget.onSend(ids, path);
    if (mounted) setState(() => _sending = false);
    return sent;
  }

  @override
  Widget build(BuildContext context) {
    final dues = widget.dues;
    final picked = _picked;
    final several = dues.length > 1;
    final amount = picked.fold(0, (sum, d) => sum + d.$2.amount);
    final received = picked.fold(0, (sum, d) => sum + d.$2.received);
    final total = picked.fold(0, (sum, d) => sum + d.$2.remaining);
    final short = picked.isNotEmpty && picked.every((d) => d.$2.isShort);
    final again =
        picked.isNotEmpty &&
        picked.every((d) => d.$2.proof?.status == ProofStatus.ditolak);
    final ask = widget.ways.isEmpty ? widget.onAsk : null;
    final owed = picked.isEmpty ? dues : picked;
    final late = longestLate(owed.map(_deadline), widget.now);

    return DecoratedBox(
      decoration: YbDepth.pop(YbColors.surface),
      child: Padding(
        // Tepi 1,5 digambar di dalam kotak.
        padding: const EdgeInsets.all(1.5),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(YbRadius.lg - 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Head(
                stage: DueStage.of(late),
                title: widget.title != null
                    ? widget.title!
                    : late != null
                    ? lateTitle(late, several: owed.length > 1)
                    : short
                    ? 'Kurang bayar'
                    : 'Iuran belum dibayar',
                total: total,
                note: !several
                    ? 'Batas bayar ${_deadline(dues.single).label}'
                    : picked.length == dues.length
                    ? '${dues.length} sesi'
                    : picked.isEmpty
                    ? 'Pilih sesi yang mau dibayar'
                    : '${picked.length} dari ${dues.length} sesi',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, (e, due)) in dues.indexed) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _DueLine(
                        event: e,
                        due: due,
                        deadline: _deadline((e, due)),
                        parts: _parts((e, due)),
                        now: widget.now,
                        showAmount: several,
                        picked: several ? !_skipped.contains(e.id) : null,
                        onPick: (on) => setState(
                          () => on ? _skipped.remove(e.id) : _skipped.add(e.id),
                        ),
                      ),
                    ],
                    if (received > 0) ...[
                      Divider(height: 29, color: YbColors.line),
                      _SumRow('Jumlah iuran', amount),
                      _SumRow('Sudah masuk', received),
                      _SumRow(
                        short ? 'Kurang' : 'Harus dibayar',
                        total,
                        last: true,
                      ),
                    ],
                    Divider(height: 29, color: YbColors.line),
                    if (widget.ways.isEmpty)
                      Text(
                        'Cara transfernya belum ditulis pengurus.',
                        style: YbText.body(color: YbColors.muted),
                      )
                    else
                      _PayTo(widget.ways),
                    const SizedBox(height: 16),
                    if (ask != null) ...[
                      FilledButton(
                        onPressed: ask,
                        child: Text('Tanya ${widget.managerName}'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    YbSubmitButton(
                      spinner: _sending,
                      outlined: ask != null,
                      style: ask == null
                          ? null
                          : OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                      onSubmit: picked.isEmpty ? null : _send,
                      onDone: widget.onSent,
                      child: Text(
                        widget.sendLabel != null
                            ? widget.sendLabel!
                            : again
                            ? 'Kirim bukti baru'
                            : short
                            ? 'Kirim bukti sisanya'
                            : 'Kirim bukti transfer',
                      ),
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

/// Kepala nota: jumlah yang harus dibayar, terbaca dari jauh, dan batas
/// bayarnya. Susunannya sama di semua warna, jadi tingginya juga sama.
class _Head extends StatelessWidget {
  const _Head({
    required this.stage,
    required this.title,
    required this.total,
    required this.note,
  });

  final DueStage stage;
  final String title;
  final int total;
  final String note;

  @override
  Widget build(BuildContext context) {
    final digits = formatRupiah(total).substring(2);
    final ink = stage.ink;
    return ColoredBox(
      color: stage.fill,
      child: CustomPaint(
        painter: _HeadDots(stage.dots),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: YbText.body(weight: FontWeight.w700, color: ink),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('Rp', style: YbText.score(size: 30, color: ink)),
                      const SizedBox(width: 3),
                      YbRollingText(
                        digits,
                        style: YbText.score(size: 56, color: ink),
                      ),
                    ],
                  ),
                ),
                YbOneLine(note, style: YbText.body(size: 14, color: ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Satu baris hitungan iuran yang sudah dibayar sebagian. Yang masih kurang
/// ditebalkan.
class _SumRow extends StatelessWidget {
  const _SumRow(this.label, this.amount, {this.last = false});

  final String label;
  final int amount;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final style = last
        ? YbText.body(weight: FontWeight.w700)
        : YbText.body(size: 14, color: YbColors.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Text(formatRupiah(amount), style: style),
        ],
      ),
    );
  }
}

/// Titik cetak di pojok kanan kepala nota, sedikit lebih tua dari latarnya.
class _HeadDots extends CustomPainter {
  const _HeadDots(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final from = size.width * 0.62;
    canvas.save();
    canvas.clipPath(
      Path()
        ..moveTo(size.width * 0.74, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, size.height)
        ..lineTo(from, size.height)
        ..close(),
    );
    canvas.translate(from, 0);
    paintPrintDots(
      canvas,
      Size(size.width - from, size.height),
      from: 0,
      color: color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeadDots old) => old.color != color;
}

/// Satu iuran di nota: sesinya, batas bayarnya kalau iurannya beberapa, dan
/// rincian kalau dihitung per orang.
class _DueLine extends StatelessWidget {
  const _DueLine({
    required this.event,
    required this.due,
    required this.deadline,
    required this.parts,
    required this.now,
    required this.showAmount,
    required this.picked,
    required this.onPick,
  });

  final SessionEvent event;
  final Due due;
  final PayDeadline deadline;

  /// Rincian nominalnya: (nama, rupiah).
  final List<(String, int)> parts;
  final DateTime now;

  /// False kalau nominal dan batas bayarnya sudah tertulis di kepala nota.
  final bool showAmount;

  /// Kotak centang di kiri. Null kalau tidak ada yang perlu dipilih.
  final bool? picked;
  final ValueChanged<bool> onPick;

  @override
  Widget build(BuildContext context) {
    final small = YbText.body(size: 14, color: YbColors.muted);
    final late = deadline.lateDays(now);

    final line = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmountLine(event.title, amount: showAmount ? due.amount : null),
        YbOneLine(
          '${formatFullDate(event.start)}, ${event.timeRange}',
          style: small,
        ),
        if (showAmount) ...[
          YbOneLine(
            // Tanggal dan jam mulainya sudah tertulis di atasnya.
            deadline.start == null
                ? 'Batas bayar ${deadline.label}'
                : 'Batas bayar sebelum sesi mulai',
            style: small,
          ),
          if (late != null)
            YbStatusText(
              lateTitle(late),
              tone: DueStage.of(late) == DueStage.veryLate
                  ? YbTagTone.error
                  : YbTagTone.warning,
              size: 14,
            ),
        ],
        // Kalau hanya satu, hitungannya sudah ada di bawah.
        if (showAmount && due.received > 0)
          Text('Sudah masuk ${formatRupiah(due.received)}', style: small),
        if (parts.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final (name, amount) in parts)
            Row(
              children: [
                Expanded(child: Text(name, style: small)),
                const SizedBox(width: 12),
                Text(
                  formatRupiah(amount),
                  style: YbText.body(size: 14, weight: FontWeight.w600),
                ),
              ],
            ),
        ],
        if (due.proof case PaymentProof(
          status: ProofStatus.ditolak,
          :final reason,
        )) ...[
          const SizedBox(height: 8),
          const YbStatusText(
            'Bukti perlu diganti',
            tone: YbTagTone.error,
            size: 14,
          ),
          if (reason != null) Text('Alasan pengurus: $reason', style: small),
        ],
      ],
    );
    final picked = this.picked;
    if (picked == null) return line;
    return MergeSemantics(
      child: InkWell(
        onTap: () => onPick(!picked),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              height: 26,
              child: Checkbox(
                value: picked,
                onChanged: (v) => onPick(v ?? false),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: line),
          ],
        ),
      ),
    );
  }
}

/// Nama sesi di kiri dan nominalnya di kanan. Nominal tidak pernah terpotong:
/// di layar sempit hurufnya mengecil.
class AmountLine extends StatelessWidget {
  const AmountLine(this.title, {super.key, required this.amount});

  final String title;
  final int? amount;

  @override
  Widget build(BuildContext context) {
    final name = Text(
      title,
      style: YbText.body(size: 16, weight: FontWeight.w600),
    );
    final money = switch (amount) {
      null => null,
      final amount => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(formatRupiah(amount), style: YbText.score(size: 22)),
      ),
    };
    if (ybStacked(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [name, ?money],
      );
    }
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: name),
          if (money != null) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
              child: money,
            ),
          ],
        ],
      ),
    );
  }
}

/// Ke mana mentransfer. Nomor rekeningnya besar, karena itu yang disalin.
class _PayTo extends StatelessWidget {
  const _PayTo(this.ways);

  final List<PaymentWay> ways;

  @override
  Widget build(BuildContext context) {
    final small = YbText.body(size: 14, color: YbColors.muted);
    final cash = ways.where((w) => w.cash).toList();
    final transfers = ways.where((w) => !w.cash).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, way) in transfers.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(way.title, style: small),
                    if (way.number case final number?) ...[
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(number, style: YbText.score(size: 28)),
                      ),
                      if (way.holder case final holder?)
                        Text('a.n. $holder', style: small),
                    ] else
                      Text(
                        way.detail,
                        style: YbText.body(weight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
              if (way.copy case final copy?) ...[
                const SizedBox(width: 12),
                CopyButton(copy),
              ],
            ],
          ),
        ],
        for (final way in cash)
          Padding(
            padding: EdgeInsets.only(top: transfers.isEmpty ? 0 : 10),
            child: Text(
              '${transfers.isEmpty ? 'Bayar' : 'Atau bayar'} tunai, '
              '${way.detail[0].toLowerCase()}${way.detail.substring(1)}.',
              style: YbText.body(),
            ),
          ),
      ],
    );
  }
}

/// Menyalin nomor rekening.
class CopyButton extends StatelessWidget {
  const CopyButton(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () async {
      final messenger = ScaffoldMessenger.of(context);
      await Clipboard.setData(ClipboardData(text: text));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Disalin: $text')));
    },
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    icon: const Icon(Icons.copy_rounded, size: 18),
    label: const Text('Salin'),
  );
}

/// Lembar setelah bukti transfer dikirim. [joined]: buktinya sekaligus membuat
/// member tercatat ikut.
Future<void> showProofSent(
  BuildContext context,
  String pbName, {
  bool joined = false,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbComicCard(
            child: SizedBox(height: 172, child: YbSmashScene()),
          ),
          const SizedBox(height: 24),
          Semantics(
            liveRegion: true,
            header: true,
            child: Text('Bukti terkirim', style: YbText.display(size: 24)),
          ),
          const SizedBox(height: 8),
          Text(
            joined
                ? 'Kamu sudah tercatat ikut. Pengurus $pbName akan '
                      'mengecek buktinya.'
                : 'Pengurus $pbName akan mengeceknya. Statusnya jadi '
                      'lunas setelah disetujui.',
            style: YbText.body(color: YbColors.muted),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Oke'),
          ),
        ],
      ),
    ),
  ),
);
