import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' show Distance, Haversine, LatLng;

import '../../pb/data/pb_models.dart';

/// Tempat asal pemain saat mencari PB dan toko. Titiknya hanya disimpan di HP;
/// yang dikirim ke server paling banyak [area], lewat halaman Preferensi.
class PlayerLocation {
  const PlayerLocation({
    required this.latitude,
    required this.longitude,
    required this.name,
    required this.area,
  });

  final double latitude;
  final double longitude;

  /// Nama tempat yang dipilih, misalnya "Universitas Ciputra".
  final String name;

  /// Kecamatan dan kotanya, misalnya "Mulyorejo, Surabaya". Kosong kalau
  /// alamatnya tidak ketemu, misalnya saat tidak ada internet.
  final String area;

  LatLng get point => LatLng(latitude, longitude);

  /// Yang ditulis di layar.
  String get label => area.isEmpty ? name : area;

  /// Jarak ke sebuah titik seperti yang tertulis di layar ([formatKm]). Null
  /// kalau PB atau tokonya belum punya titik di peta.
  double? kmTo(double? toLatitude, double? toLongitude) =>
      toLatitude == null || toLongitude == null
      ? null
      : shownKm(distanceKm(latitude, longitude, toLatitude, toLongitude));

  double? kmToPb(Pb pb) => kmTo(pb.latitude, pb.longitude);

  static PlayerLocation? fromJson(Object? json) {
    if (json == null) return null;
    final m = json as Map<String, Object?>;
    return PlayerLocation(
      latitude: (m['latitude']! as num).toDouble(),
      longitude: (m['longitude']! as num).toDouble(),
      name: m['name']! as String,
      area: m['area']! as String,
    );
  }

  Map<String, Object?> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'name': name,
    'area': area,
  };

  @override
  bool operator ==(Object other) =>
      other is PlayerLocation &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.name == name &&
      other.area == area;

  @override
  int get hashCode => Object.hash(latitude, longitude, name, area);
}

/// Yang terlihat di peta selama belum ada titik yang diketahui.
final indonesiaBounds = LatLngBounds(
  const LatLng(-11, 95),
  const LatLng(6, 141),
);

/// Seluruh Indonesia muat di layar HP.
const minMapZoom = 3.0;

/// Jarak garis lurus dua titik di permukaan bumi. Jarak lewat jalan bisa
/// lebih jauh.
double distanceKm(double lat1, double lon1, double lat2, double lon2) =>
    _straight(LatLng(lat1, lon1), LatLng(lat2, lon2)) / 1000;

const _straight = Distance(roundResult: false, calculator: Haversine());

/// Jarak yang dibulatkan untuk ditulis. Urutan dan filter memakai angka yang
/// sama, supaya cocok dengan yang dibaca pemain: di bawah 1 km dianggap sama
/// dekatnya.
double shownKm(double km) {
  if (km < 1) return 0;
  final tenths = (km * 10).round() / 10;
  return tenths < 10 ? tenths : km.roundToDouble();
}

/// "1,1 km", "12 km", atau "< 1 km".
String formatKm(double km) {
  final shown = shownKm(km);
  return shown == 0 ? '< 1 km' : '${_number.format(shown)} km';
}

final _number = NumberFormat('#,##0.#', 'id');

/// Pilihan filter jarak. Yang belum ada PB-nya tidak ditawarkan.
List<int> kmChoices(List<Pb> pbs, PlayerLocation from) {
  final distances = [
    for (final pb in pbs)
      if (pb.isOpen) ?from.kmToPb(pb),
  ];
  return [
    for (final km in const [5, 10, 25])
      if (distances.any((d) => d <= km)) km,
  ];
}
