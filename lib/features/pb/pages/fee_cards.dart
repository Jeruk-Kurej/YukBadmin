import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart'
    show formatRupiah, formatRupiahShort, joinWords;
import '../data/pb_models.dart';

/// Isi iuran per sesi dalam kalimat pendek, satu per hal. Kosong kalau belum
/// diisi pengurus.
extension FeeNotes on Pb {
  List<String> get feeNotes {
    final covered = [
      for (final item in FeeItem.values)
        if (feeCovers.contains(item)) item.label.toLowerCase(),
      if (coachFee == 0) 'pelatih',
    ];
    return [
      if (covered.isNotEmpty) 'Termasuk ${joinWords(covered)}.',
      if (coachFee case final fee? when fee > 0)
        'Ada pelatih, tambah ${formatRupiah(fee)} per orang.',
    ];
  }
}

/// Iuran per sesi yang besar di bagian atas halaman PB, lalu iuran bulanannya.
class PbFeeLine extends StatelessWidget {
  const PbFeeLine({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    final full = formatRupiahShort(pb.feePerSession);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          semanticsLabel: '$full per sesi',
          TextSpan(
            text: full.replaceFirst('Rp', ''),
            style: YbText.score(size: 32),
            children: [
              TextSpan(
                text: ' per sesi',
                style: YbText.body(color: YbColors.muted),
              ),
            ],
          ),
        ),
        if (_monthly(pb) case final fee?)
          Text(
            'Member tetap ${formatRupiah(fee)} per bulan',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
      ],
    );
  }
}

int? _monthly(Pb pb) =>
    pb.memberTypes.contains(MemberType.tetap) ? pb.monthlyFee : null;

/// Iuran lengkap: nominal per bulan dan per sesi, lalu yang sudah termasuk.
class PbFees extends StatelessWidget {
  const PbFees({super.key, required this.pb});

  final Pb pb;

  @override
  Widget build(BuildContext context) {
    final monthly = _monthly(pb);
    final types = pb.memberTypes;
    final session = types.length > 1 && monthly != null
        ? 'per sesi, insidental'
        : 'per sesi';
    Widget price(int amount, String unit) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(formatRupiah(amount), style: YbText.score(size: 30)),
          Text(unit, style: YbText.body(size: 13, color: YbColors.muted)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 28,
          runSpacing: 10,
          children: [
            if (monthly != null) price(monthly, 'per bulan, member tetap'),
            price(pb.feePerSession, session),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          [...pb.feeNotes, 'Bayarnya di luar app.'].join(' '),
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
  }
}
