import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';

/// Kanal ke kalender bawaan iOS (`YbDatePickerSheet` di AppDelegate.swift).
const datePickerChannel = 'yukbadmin/pemilih_tanggal';

/// Memilih tanggal. Di iOS memakai kalender asli sistem (`UIDatePicker` gaya
/// inline, Apple HIG "Pickers") dalam lembar bawah, jadi tampilannya selalu
/// mengikuti versi iOS yang dipakai. Di Android memakai pemilih Material.
/// Mengembalikan null kalau dibatalkan.
Future<DateTime?> pickYbDate(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) async {
  // Kalender asli iOS hanya ada di iPhone, juga saat admin memilih gaya iOS
  // di Android.
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS || !ybIos) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: title,
    );
  }
  // Dikirim sebagai tahun, bulan, tanggal supaya zona waktu tidak menggeser hari.
  List<int> parts(DateTime d) => [d.year, d.month, d.day];
  final picked = await const MethodChannel(datePickerChannel)
      .invokeListMethod<int>('pilih', {
        'title': title,
        'initial': parts(initial),
        'first': parts(first),
        'last': parts(last),
        'dark': YbColors.isDark,
        'tint': YbColors.primary.toARGB32(),
      });
  return picked == null ? null : DateTime(picked[0], picked[1], picked[2]);
}
