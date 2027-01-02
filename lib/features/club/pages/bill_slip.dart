import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/dashed.dart';
import '../../../core/widgets/fit_text.dart' show ybWordWidth;
import '../../../core/widgets/money.dart';
import '../../../core/widgets/photo.dart' show showPhotoViewer;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../data/club_models.dart';
import '../data/payment_info.dart';
import 'proof_sheet.dart';

/// Warna pita tagihan di halaman PB dan Beranda. Sama di mode terang dan
/// gelap: kuning muda, kuning, lalu merah.
extension DueStageLook on DueStage {
  Color get fill => switch (this) {
    DueStage.onTime => YbPalette.light.warningSoft,
    DueStage.late => YbBrand.dueLate,
    DueStage.veryLate => YbBrand.dueVeryLate,
  };

  Color get ink =>
      this == DueStage.veryLate ? YbColors.onNight : YbColors.onAccent;
}

/// Rincian nominal satu iuran: (nama, rupiah). Kosong kalau tidak ada yang
/// perlu dirinci, atau pengurus sudah mengganti nominalnya sendiri. [fee]:
/// iuran per sesi PB ini tanpa pelatihnya.
List<(String, int)> dueParts(
  SessionDue d, {
  required String memberId,
  required DuesSystem system,
  required int fee,
}) {
  final (event, due) = d;
  final usage = event.usage[memberId] ?? const Usage();
  final coach = event.coachFee ?? 0;
  final perPerson = system.timing == DuesTiming.perOrang;
  final counted =
      due.amount == event.feeFor(perPerson ? system.billFor(usage) : fee);
  return [
    for (final (count, name, price) in [
      (usage.matches, 'match', system.matchPrice),
      (usage.shuttles, 'shuttlecock', system.shuttlePrice),
    ])
      if (count > 0) ('$count $name × ${formatRupiah(price)}', count * price),
    if (counted && coach > 0) ...[
      if (!perPerson) ('Iuran sesi', due.amount - coach),
      ('Pelatih', coach),
    ],
  ];
}

/// Iuran yang belum dibayar, selebar layar: nominalnya di pita kuning, lalu ke
/// mana mentransfer dan tombol kirim bukti. Pitanya jadi merah setelah telat
/// seminggu ([DueStageLook]). Kalau iurannya lebih dari satu, yang dibayar
/// bisa dipilih dan satu bukti cukup untuk semuanya. Yang sudah dibayar
/// sebagian hanya ditagih sisanya.
class BillSlip extends StatefulWidget {
  const BillSlip({
    super.key,
    required this.dues,
    required this.memberId,
    required this.system,
    required this.ways,
    required this.now,
    required this.onSend,
    this.fee = 0,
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

  /// Hasilnya false kalau buktinya gagal terkirim.
  final Future<bool> Function(List<String> eventIds, String path) onSend;

  /// Bertanya ke pengurus, untuk PB yang belum menulis cara transfernya.
  final String? managerName;
  final VoidCallback? onAsk;

  @override
  State<BillSlip> createState() => _BillSlipState();
}

class _BillSlipState extends State<BillSlip> {
  /// Sesi yang tidak ikut dibayar kali ini.
  final _skipped = <String>{};

  List<SessionDue> get _picked => widget.dues.length == 1
      ? widget.dues
      : [
          for (final d in widget.dues)
            if (!_skipped.contains(d.$1.id)) d,
        ];

  PayDeadline _deadline(SessionDue d) => widget.system.deadlineOf(d.$1, d.$2);

  List<(String, int)> _parts(SessionDue d) => dueParts(
    d,
    memberId: widget.memberId,
    system: widget.system,
    fee: widget.fee,
  );

  void _send(List<SessionDue> picked, int total) => showProofSheet(
    context,
    amount: total,
    note: picked.length == 1
        ? '${picked.single.$1.title}, ${formatFullDate(picked.single.$1.start)}'
        : '${picked.length} sesi',
    ways: widget.ways,
    onSend: (path) => widget.onSend([for (final (e, _) in picked) e.id], path),
  );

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
    final stage = DueStage.of(late);
    final deadline = _deadline(dues.first);
    final event = dues.first.$1;
    final transfers = widget.ways.where((w) => !w.cash).toList();
    final cash = widget.ways.where((w) => w.cash).toList();
    final send = Text(
      again
          ? 'Kirim bukti baru'
          : short
          ? 'Kirim bukti sisanya'
          : 'Kirim bukti transfer',
    );
    final onSend = picked.isEmpty ? null : () => _send(picked, total);
    final detail = several
        ? null
        : _DueDetail(due: dues.single.$2, parts: _parts(dues.single));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoneyBand(
          color: stage.fill,
          ink: stage.ink,
          title: late != null
              ? owed.length == 1 && late > 0
                    ? 'Iuran ${lateText(late)}'
                    : lateTitle(late, several: owed.length > 1)
              : short
              ? 'Kurang bayar'
              : 'Iuran belum dibayar',
          side: !several
              ? 'Batas ${formatFullDate(deadline.day)}'
              : picked.length == dues.length
              ? '${dues.length} sesi'
              : picked.isEmpty
              ? 'Pilih sesi yang mau dibayar'
              : '${picked.length} dari ${dues.length} sesi',
          amount: total,
          note: several
              ? null
              : calendarDays(event.start, deadline.day) == 0
              ? '${event.title}, ${event.timeRange}'
              : '${event.title}, ${formatFullDate(event.start)}',
        ),
        ColoredBox(
          color: YbColors.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (several) ...[
                  for (final (i, (e, due)) in dues.indexed) ...[
                    if (i > 0) Divider(height: 21, color: YbColors.line),
                    _DueLine(
                      event: e,
                      due: due,
                      deadline: _deadline((e, due)),
                      parts: _parts((e, due)),
                      now: widget.now,
                      picked: !_skipped.contains(e.id),
                      onPick: (on) => setState(
                        () => on ? _skipped.remove(e.id) : _skipped.add(e.id),
                      ),
                    ),
                  ],
                  Divider(height: 29, color: YbColors.line),
                ] else if (!detail!.isEmpty) ...[
                  detail,
                  Divider(height: 29, color: YbColors.line),
                ],
                if (received > 0) ...[
                  MoneyRow('Jumlah iuran', amount),
                  MoneyRow('Sudah masuk', received),
                  MoneyRow(
                    short ? 'Kurang' : 'Harus dibayar',
                    total,
                    last: true,
                  ),
                  Divider(height: 29, color: YbColors.line),
                ],
                if (widget.ways.isEmpty)
                  Text(
                    'Cara transfernya belum ditulis pengurus.',
                    style: YbText.body(color: YbColors.muted),
                  ),
                for (final (i, way) in transfers.indexed) ...[
                  if (i > 0) const SizedBox(height: 10),
                  PayAccount(way),
                ],
                const SizedBox(height: 14),
                if (ask != null) ...[
                  FilledButton(
                    style: YbButtons.blue,
                    onPressed: ask,
                    child: Text('Tanya ${widget.managerName}'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: onSend,
                    child: send,
                  ),
                ] else
                  FilledButton(
                    style: YbButtons.blue,
                    onPressed: onSend,
                    child: send,
                  ),
                for (final way in cash)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${transfers.isEmpty ? 'Bayar' : 'Atau bayar'} tunai '
                      '${way.detail[0].toLowerCase()}${way.detail.substring(1)}.',
                      textAlign: TextAlign.center,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Iuran yang belum dibayar seperti di [BillSlip], hanya untuk dilihat: pita
/// uangnya, sesi-sesinya kalau lebih dari satu, lalu nomor rekeningnya.
class BillGlance extends StatelessWidget {
  const BillGlance({
    super.key,
    required this.dues,
    required this.system,
    required this.ways,
    required this.now,
  });

  /// Tidak pernah kosong, dari yang paling lama.
  final List<SessionDue> dues;
  final DuesSystem system;
  final List<PaymentWay> ways;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final several = dues.length > 1;
    final late = longestLate([
      for (final (e, due) in dues) system.deadlineOf(e, due),
    ], now);
    final stage = DueStage.of(late);
    final (event, due) = dues.first;
    final deadline = system.deadlineOf(event, due);
    final transfers = ways.where((w) => !w.cash).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoneyBand(
          color: stage == DueStage.onTime ? YbBrand.dueLate : stage.fill,
          ink: stage.ink,
          title: late == null
              ? 'Iuran belum dibayar'
              : lateTitle(late, several: several),
          side: several
              ? '${dues.length} sesi'
              : 'Batas ${formatFullDate(deadline.day)}',
          amount: dues.fold(0, (sum, d) => sum + d.$2.remaining),
          note: several
              ? null
              : '${event.title}, ${formatFullDate(event.start)}',
        ),
        if (several || transfers.isNotEmpty)
          ColoredBox(
            color: YbColors.surface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (several)
                    for (final (e, due) in dues)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AmountLine(e.title, amount: due.remaining),
                            Text(
                              formatFullDate(e.start),
                              style: YbText.label(),
                            ),
                          ],
                        ),
                      ),
                  for (final (i, way) in transfers.indexed) ...[
                    if (i > 0) const SizedBox(height: 10),
                    PayAccount(way, copyable: false),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Bukti yang sudah dikirim dan menunggu dicek pengurus: pita biru, fotonya,
/// dan tombol untuk menggantinya selama belum dicek.
class ProofSlip extends StatelessWidget {
  const ProofSlip({
    super.key,
    required this.dues,
    required this.ways,
    required this.now,
    required this.onSend,
  });

  /// Iuran yang dibayar dengan satu bukti ini (lihat [proofGroups]).
  final List<SessionDue> dues;
  final List<PaymentWay> ways;
  final DateTime now;
  final Future<bool> Function(List<String> eventIds, String path) onSend;

  @override
  Widget build(BuildContext context) {
    final (event, due) = dues.first;
    final total = dues.fold(0, (sum, d) => sum + d.$2.remaining);
    final received = dues.fold(0, (sum, d) => sum + d.$2.received);
    final transfers = ways.where((w) => !w.cash).toList();
    final note = dues.length == 1
        ? '${event.title}, ${formatFullDate(event.start)}'
        : '${dues.length} sesi';
    final muted = YbText.body(color: YbColors.muted);
    Widget row(String label, Widget value) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Text(label, style: muted),
          const SizedBox(width: 16),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoneyBand(
          color: YbPalette.light.primarySoft,
          ink: YbColors.onAccent,
          icon: Icons.schedule_rounded,
          titleColor: YbPalette.light.primary,
          title: 'Menunggu dicek',
          side: switch (due.proof) {
            final proof? => proofSentText(proof.sentAt, now),
            null => null,
          },
          amount: total,
          note: note,
        ),
        ColoredBox(
          color: YbColors.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dues.length > 1)
                  for (final (e, d) in dues)
                    MoneyRow(
                      '${e.title}, ${formatFullDate(e.start)}',
                      d.remaining,
                    ),
                // Rekeningnya beberapa: tidak diketahui yang mana yang
                // dipakai.
                if (transfers.length == 1)
                  row(
                    'Ke',
                    Text(
                      transfers.single.account,
                      textAlign: TextAlign.right,
                      style: YbText.body(weight: FontWeight.w600),
                    ),
                  ),
                row(
                  'Bukti',
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () => showPhotoViewer(context, due.proofPaths),
                    child: const Text('Lihat foto'),
                  ),
                ),
                const SizedBox(height: 4),
                const YbDashedLine(),
                const SizedBox(height: 10),
                Text(
                  due.cancelledAt != null
                      ? 'Kamu batal ikut. Kalau buktinya disetujui, uangnya '
                            'mengikuti aturan pembatalan.'
                      : received > 0
                      ? '${formatRupiah(received)} sudah masuk. Kamu dikabari '
                            'setelah bukti sisanya dicek pengurus.'
                      : 'Kamu dikabari setelah dicek pengurus.',
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
                const SizedBox(height: 14),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: () => showProofSheet(
                    context,
                    title: 'Ganti bukti transfer',
                    amount: total,
                    note: note,
                    ways: ways,
                    hint: 'Foto lama diganti dengan yang ini.',
                    onSend: (path) =>
                        onSend([for (final (e, _) in dues) e.id], path),
                  ),
                  child: const Text('Ganti bukti'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Pita selebar layar dengan nominal yang terbaca dari jauh.
class MoneyBand extends StatelessWidget {
  const MoneyBand({
    super.key,
    required this.color,
    required this.ink,
    required this.title,
    required this.amount,
    this.icon,
    this.titleColor,
    this.side,
    this.note,
  });

  final Color color;
  final Color ink;
  final String title;
  final Color? titleColor;
  final IconData? icon;

  /// Keterangan di kanan judul, misalnya batas bayarnya. Turun ke bawah judul
  /// kalau tidak muat.
  final String? side;
  final int amount;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final head = titleColor ?? ink;
    return ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 19, color: head),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: YbText.body(
                              weight: FontWeight.w600,
                              color: head,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (side case final side?)
                    Text(side, style: YbText.body(size: 13, color: ink)),
                ],
              ),
              const SizedBox(height: 6),
              YbBigMoney(amount, size: 62, color: ink),
              if (note case final note?)
                Text(note, style: YbText.body(color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu baris hitungan: namanya di kiri, rupiahnya di kanan. Yang terakhir
/// ditebalkan.
class MoneyRow extends StatelessWidget {
  const MoneyRow(this.label, this.amount, {super.key, this.last = false});

  final String label;
  final int amount;
  final bool last;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: last
                ? YbText.body(weight: FontWeight.w700)
                : YbText.body(size: 14, color: YbColors.muted),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          formatRupiah(amount),
          style: YbText.body(
            size: last ? 15 : 14,
            weight: last ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// Yang perlu diketahui tentang satu iuran selain nominalnya: rinciannya, dan
/// alasan kalau buktinya ditolak.
class _DueDetail extends StatelessWidget {
  const _DueDetail({required this.due, required this.parts});

  final Due due;
  final List<(String, int)> parts;

  bool get _rejected => due.proof?.status == ProofStatus.ditolak;
  bool get isEmpty => parts.isEmpty && !_rejected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (name, amount) in parts) MoneyRow(name, amount),
      if (_rejected) ...[
        if (parts.isNotEmpty) const SizedBox(height: 8),
        const YbStatusText(
          'Bukti perlu diganti',
          tone: YbTagTone.error,
          size: 14,
        ),
        if (due.proof?.reason case final reason?)
          Text(
            'Alasan pengurus: $reason',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
      ],
    ],
  );
}

/// Satu iuran di antara beberapa: kotak pilihnya, sesinya, dan batas bayarnya.
class _DueLine extends StatelessWidget {
  const _DueLine({
    required this.event,
    required this.due,
    required this.deadline,
    required this.parts,
    required this.now,
    required this.picked,
    required this.onPick,
  });

  final SessionEvent event;
  final Due due;
  final PayDeadline deadline;
  final List<(String, int)> parts;
  final DateTime now;
  final bool picked;
  final ValueChanged<bool> onPick;

  @override
  Widget build(BuildContext context) {
    final small = YbText.body(size: 13, color: YbColors.muted);
    final late = deadline.lateDays(now);
    final detail = _DueDetail(due: due, parts: parts);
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AmountLine(event.title, amount: due.amount),
                  Text(
                    '${formatFullDate(event.start)}, ${event.timeRange}',
                    style: small,
                  ),
                  if (deadline.start == null)
                    Text('Batas ${deadline.label}', style: small),
                  if (late != null)
                    Text(
                      lateTitle(late),
                      style: YbText.body(
                        size: 13,
                        weight: FontWeight.w600,
                        color: DueStage.of(late) == DueStage.veryLate
                            ? YbColors.error
                            : YbColors.warning,
                      ),
                    ),
                  if (due.received > 0)
                    Text(
                      'Sudah masuk ${formatRupiah(due.received)}',
                      style: small,
                    ),
                  if (!detail.isEmpty) ...[const SizedBox(height: 8), detail],
                ],
              ),
            ),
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
  final int amount;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final name = Text(title, style: YbText.display(size: 16));
      final money = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(formatRupiah(amount), style: YbText.score(size: 22)),
      );
      final word = ybWordWidth(context, [title], YbText.display(size: 16));
      // Huruf besar: nominalnya turun ke bawah nama, supaya nama tidak patah.
      if (word > box.maxWidth * 0.5 - 12) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [name, money],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: name),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
            child: money,
          ),
        ],
      );
    },
  );
}

/// Ke mana mentransfer. Nomor rekeningnya besar, karena itu yang disalin.
class PayAccount extends StatelessWidget {
  const PayAccount(this.way, {super.key, this.copyable = true});

  final PaymentWay way;

  /// Tombol Salin di kanannya.
  final bool copyable;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              way.number == null ? way.title : 'Transfer ${way.account}',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
            if (way.number case final number?)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(number, style: YbText.score(size: 27)),
              )
            else
              Text(way.detail, style: YbText.body(weight: FontWeight.w600)),
          ],
        ),
      ),
      if (way.copy case final copy? when copyable) ...[
        const SizedBox(width: 12),
        CopyButton(copy, link: true),
      ],
    ],
  );
}

/// Menyalin nomor rekening. Setelah ditekan tulisannya berganti, karena pesan
/// di tepi bawah layar tertutup kalau tombolnya ada di lembar. [link]: tulisan
/// biru tanpa kotak.
class CopyButton extends StatefulWidget {
  const CopyButton(this.text, {super.key, this.link = false});

  final String text;
  final bool link;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    Future<void> copy() async {
      final messenger = ScaffoldMessenger.of(context);
      await Clipboard.setData(ClipboardData(text: widget.text));
      if (mounted) setState(() => _copied = true);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Disalin: ${widget.text}')));
    }

    final icon = Icon(
      _copied ? Icons.check_rounded : Icons.content_copy_rounded,
      size: 18,
    );
    final label = Text(_copied ? 'Tersalin' : 'Salin');
    return widget.link
        ? TextButton.icon(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
            ),
            onPressed: copy,
            icon: icon,
            label: label,
          )
        : OutlinedButton.icon(
            style: YbButtons.small,
            onPressed: copy,
            icon: icon,
            label: label,
          );
  }
}
