import 'package:flutter/material.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../location/data/place_name.dart';
import 'location_field.dart';

/// "Tempat main" di Daftarkan PB dan Profil PB. Satu kolom untuk nama GOR dan
/// lokasinya: cari sekali, namanya terisi sendiri. Kolom nama baru muncul
/// kalau hasilnya tidak punya nama (misalnya pin tanpa nama) atau pengguna
/// ingin mengubahnya.
class VenueField extends StatefulWidget {
  const VenueField({
    super.key,
    required this.name,
    required this.location,
    required this.onChanged,
    this.onNameChanged,
    this.markerPath,
    this.searchError = 'Cari tempat mainnya atau tempel link Google Maps, lalu pilih hasilnya.',
    this.accept,
  });

  /// Pesan kalau belum ada tempat yang dipilih.
  final String searchError;

  /// Syarat tambahan untuk hasil pencarian; mengembalikan pesan galat, atau
  /// null kalau boleh dipakai. Bawaannya: kecamatannya harus diketahui.
  final String? Function(PbLocation)? accept;

  final TextEditingController name;
  final PbLocation? location;
  final ValueChanged<PbLocation?> onChanged;

  /// Nama diketik atau terisi dari hasil pencarian.
  final VoidCallback? onNameChanged;
  final String? markerPath;

  @override
  State<VenueField> createState() => _VenueFieldState();
}

class _VenueFieldState extends State<VenueField> {
  // PB lama tanpa titik di peta tetap dianggap sudah punya tempat.
  late var _searching = widget.location == null;
  late var _naming = !_searching && widget.name.text.trim().isEmpty;
  String? _error;

  void _picked(PbLocation? place) {
    if (place == null) return;
    // Kecamatan dan kotanya tertulis di kartu PB.
    final problem = widget.accept != null
        ? widget.accept!(place)
        : place.district.isEmpty
        ? 'Kecamatannya belum ketemu. Coba tambahkan nama jalan atau kecamatannya.'
        : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    _error = null;
    widget.name.text = place.name;
    widget.onNameChanged?.call();
    widget.onChanged(place);
    setState(() {
      _searching = false;
      _naming = place.name.isEmpty;
    });
  }

  @override
  Widget build(BuildContext context) => FormField<PbLocation>(
    autovalidateMode: AutovalidateMode.onUserInteraction,
    initialValue: widget.location,
    validator: (_) =>
        !_searching && widget.location != null ? null : widget.searchError,
    builder: (field) => _searching
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LocationField(
                value: null,
                errorText: _error ?? field.errorText,
                onChanged: (v) {
                  _picked(v);
                  if (!_searching) field.didChange(v);
                },
              ),
              if (widget.location != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      setState(() => _searching = false);
                      field.didChange(widget.location);
                    },
                    child: const Text('Batal ganti lokasi'),
                  ),
                ),
            ],
          )
        : _chosen(field),
  );

  Widget _chosen(FormFieldState<PbLocation> field) {
    final place = widget.location;
    final address = place == null ? '' : placeLabel(place.district, place.area);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_naming) ...[
          Semantics(
            label: 'Nama tempat',
            child: TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              key: const ValueKey('nama-tempat'),
              controller: widget.name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onChanged: (_) => widget.onNameChanged?.call(),
              decoration: InputDecoration(
                hintText: 'Misal: GOR Merdeka',
                prefixIcon: Icon(Icons.place_outlined, color: YbColors.ink),
              ),
              validator: (v) => (v ?? '').trim().isEmpty
                  ? 'Isi nama tempatnya, misalnya GOR Merdeka.'
                  : null,
            ),
          ),
          const SizedBox(height: 10),
        ],
        // Bentuknya sama dengan kolom isian. Ditekan untuk mencari tempat lain.
        Semantics(
          button: true,
          hint: 'Ganti lokasi',
          child: Material(
            color: YbColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(YbRadius.md),
              side: BorderSide(color: YbColors.control),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _searching = true),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.place_outlined,
                        size: 20,
                        color: YbColors.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          [
                            if (!_naming) widget.name.text,
                            if (address.isNotEmpty) address,
                          ].join(', '),
                          style: YbText.body(size: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!_naming || !(place?.hasPoint ?? false))
          Wrap(
            spacing: 20,
            children: [
              for (final (show, label, act) in [
                (!_naming, 'Ubah nama', () => _naming = true),
                (
                  true,
                  // PB lama bisa belum punya titik di peta.
                  place?.hasPoint ?? false ? 'Ganti lokasi' : 'Cari di peta',
                  () => _searching = true,
                ),
              ])
                if (show)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size(44, ybMinTap),
                    ),
                    onPressed: () => setState(act),
                    child: Text(label),
                  ),
            ],
          ),
        if (place?.hasPoint ?? false)
          LocationField(
            value: place,
            pinOnly: true,
            markerPath: widget.markerPath,
            onChanged: (v) {
              widget.onChanged(v);
              field.didChange(v);
            },
          ),
      ],
    );
  }
}
