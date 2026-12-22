import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Gagal dimuat dan belum ada data lama yang bisa ditampilkan. Selama Riverpod
/// masih mencoba ulang sendiri, statusnya "memuat"; itu pun dihitung gagal
/// supaya pengguna tidak menunggu tanpa kabar.
bool loadFailed(AsyncValue<Object?> value) =>
    value.hasError && !value.hasValue && (!value.isLoading || value.retrying);

extension YbLoadState<T> on AsyncValue<T> {
  /// Dipakai sebelum `when` dan `whenData`: galat pertama langsung tampil, tidak
  /// menunggu percobaan ulang otomatis selesai (sekitar setengah menit).
  /// `whenData` sendiri membuang galat yang sedang dicoba ulang.
  AsyncValue<T> get orFailed =>
      loadFailed(this) ? AsyncError(error!, stackTrace!) : this;
}
