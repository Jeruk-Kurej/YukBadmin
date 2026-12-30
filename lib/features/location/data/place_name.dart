/// Nama kota dari data lama. PB pertama di app mencatat kotanya per wilayah,
/// misalnya "Surabaya Timur".
String cityName(String area) => area.replaceFirst(
  RegExp(r'^Surabaya (Pusat|Utara|Timur|Selatan|Barat)$'),
  'Surabaya',
);

/// "Mulyorejo, Surabaya". Satu nama saja kalau kecamatan dan kotanya sama
/// (Lumajang) atau salah satunya tidak diketahui. Paling panjang 60 huruf,
/// batas kolomnya di server.
String placeLabel(String district, String city) {
  final text = [
    if (district.isNotEmpty && district != city) district,
    if (city.isNotEmpty) city,
  ].join(', ');
  if (text.length <= _maxLength) return text;
  final short = city.isEmpty ? district : city;
  return short.length <= _maxLength ? short : short.substring(0, _maxLength);
}

const _maxLength = 60;
