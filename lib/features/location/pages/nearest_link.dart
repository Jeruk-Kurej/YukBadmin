import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/yb_widgets.dart';
import '../data/player_location.dart';

/// Tempat asal urutan sebuah daftar, misalnya "Terdekat dari Universitas
/// Ciputra". Ditekan untuk menggantinya.
class NearestLink extends StatelessWidget {
  const NearestLink(this.from, {super.key});

  final PlayerLocation from;

  @override
  Widget build(BuildContext context) => YbTextLink(
    icon: Icons.place_outlined,
    lead: 'Terdekat dari',
    // Titik tanpa alamat tidak punya nama yang enak dibaca.
    label: from.area.isEmpty ? 'lokasimu' : from.name,
    onPressed: () => context.push('/lokasi'),
  );
}
