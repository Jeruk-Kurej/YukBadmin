import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// Kenapa lokasi HP tidak didapat, dan tombol untuk membereskannya.
enum LocationProblem {
  denied('Izin lokasinya belum diberikan. Tekan lagi untuk mengizinkan.'),

  /// Hanya bisa diizinkan lagi lewat pengaturan HP.
  blocked('Izin lokasinya dimatikan di pengaturan HP.', 'Buka pengaturan'),
  off('Lokasi HP-mu sedang mati.', 'Nyalakan lokasi'),
  notFound('Lokasimu belum ketemu. Coba lagi, atau pilih di peta.');

  const LocationProblem(this.message, [this.action]);

  final String message;
  final String? action;
}

class LocationException implements Exception {
  const LocationException(this.problem);

  final LocationProblem problem;

  @override
  String toString() => 'LocationException(${problem.name})';
}

/// Lokasi HP. Layar hanya mengenal antarmuka ini; tes memakai tiruan.
abstract interface class DeviceLocation {
  /// Titik HP sekarang: lintang, lalu bujur. Izinnya baru ditanyakan di sini,
  /// jadi panggil hanya setelah pemain menekan tombolnya. Kalau gagal,
  /// melempar [LocationException].
  Future<(double, double)> now();

  /// Membuka pengaturan HP untuk membereskan [problem].
  Future<void> openSettings(LocationProblem problem);
}

final deviceLocationProvider = Provider<DeviceLocation>(
  (ref) => const GeolocatorLocation(),
);

class GeolocatorLocation implements DeviceLocation {
  const GeolocatorLocation();

  static bool get _android => defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<(double, double)> now() async {
    try {
      // Kalau statusnya tidak terbaca, titiknya tetap dicoba.
      final on = await Geolocator.isLocationServiceEnabled().onError(
        (_, _) => true,
      );
      // Selama lokasinya mati, iOS tidak menjawab permintaan izin. Android
      // menawarkan menyalakannya sendiri saat titiknya diminta.
      if (!on && !_android) throw const LocationException(LocationProblem.off);
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw const LocationException(LocationProblem.denied);
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationException(LocationProblem.blocked);
      }
      final here = await _position(on: on);
      if (here == null) {
        throw const LocationException(LocationProblem.notFound);
      }
      return (here.latitude, here.longitude);
    } on LocationServiceDisabledException {
      throw const LocationException(LocationProblem.off);
    } on LocationException {
      rethrow;
    } on Object {
      throw const LocationException(LocationProblem.notFound);
    }
  }

  /// Titik sekarang, atau titik terakhir HP kalau belum ketemu juga. [on]:
  /// lokasi HP-nya sudah menyala.
  Future<Position?> _position({required bool on}) async {
    try {
      // Kalau masih mati, pemain butuh waktu membaca tawaran menyalakannya.
      return await _find(Duration(seconds: on ? 15 : 60));
    } on TimeoutException {
      return Geolocator.getLastKnownPosition();
    }
  }

  Future<Position> _find(Duration limit) async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          // Di Android, "high" berarti GPS ikut dipakai, dan titik pertama
          // yang ketemu langsung diterima. iPhone menunggu sampai seteliti
          // yang diminta, jadi cukup sekitar 100 meter.
          accuracy: _android ? LocationAccuracy.high : LocationAccuracy.medium,
          timeLimit: limit,
        ),
      );
    } on LocationServiceDisabledException {
      // Bisa jadi yang ditolak hanya "Akurasi Lokasi" dari Google. Selama
      // lokasinya menyala, GPS-nya tetap bisa dipakai.
      if (!await Geolocator.isLocationServiceEnabled()) rethrow;
      return Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          forceLocationManager: true,
          timeLimit: const Duration(seconds: 30),
        ),
      );
    }
  }

  @override
  Future<void> openSettings(LocationProblem problem) =>
      problem == LocationProblem.off
      ? Geolocator.openLocationSettings()
      : Geolocator.openAppSettings();
}
