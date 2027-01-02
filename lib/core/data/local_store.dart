import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cache lokal di perangkat, supaya data tidak hilang saat app ditutup.
/// Sementara menggantikan backend; nanti data utama pindah ke Supabase dan
/// cache ini cukup untuk preferensi kecil.
abstract interface class LocalStore {
  String? read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

/// Penyimpanan di memori. Dipakai di tes dan sebagai bawaan provider.
class MemoryLocalStore implements LocalStore {
  MemoryLocalStore([Map<String, String>? initial]) : _data = {...?initial};

  final Map<String, String> _data;

  @override
  String? read(String key) => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> remove(String key) async => _data.remove(key);
}

/// Penyimpanan di perangkat lewat shared_preferences.
class PrefsLocalStore implements LocalStore {
  PrefsLocalStore(this._prefs);

  final SharedPreferencesWithCache _prefs;

  static Future<PrefsLocalStore> open() async => PrefsLocalStore(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    ),
  );

  @override
  String? read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// Diganti dengan [PrefsLocalStore] di `main.dart`.
final localStoreProvider = Provider<LocalStore>((ref) => MemoryLocalStore());

/// Kunci cache. Naikkan versi kalau bentuk data berubah tidak kompatibel.
abstract final class CacheKeys {
  static const session = 'v1.session';
  static const preferences = 'v1.preferences';
  static const saved = 'v1.saved';
  static const manage = 'v1.manage';
  static const manageStash = 'v1.manageStash';
  static const managedPbs = 'v1.managedPbs';
  static const guideSeen = 'v1.guideSeen';
  static const ownShop = 'v1.ownShop';
  static const shopCustomers = 'v1.shopCustomers';
  static const themeMode = 'v1.themeMode';
  static const look = 'v1.look';
  static const membership = 'v1.membership';
  static const pbList = 'v1.pbList';
  static const playerTourSeen = 'v1.playerTourSeen';
  static const profilePublic = 'v1.profilePublic';
  static const shareInterest = 'v1.shareInterest';
  static const pbPlusLimitSince = 'v1.pbPlusLimitSince';
  static const pbPlusHintsClosed = 'v1.pbPlusHintsClosed';
  static const contacted = 'v1.contacted';
  static const accounts = 'v1.accounts';
  static const articles = 'v1.articles';
  static const competitions = 'v1.competitions';
  static const hiddenShops = 'v1.hiddenShops';
  static const payments = 'v1.payments';
  static const pendingPayments = 'v1.pendingPayments';
  static const avatar = 'v1.avatar';
  static const introSeen = 'v1.introSeen';
  static const seenPromotions = 'v1.seenPromotions';
  static const shownAlerts = 'v1.shownAlerts';
  static const manageQueue = 'v1.manageQueue';
  static const pushAccount = 'v1.pushAccount';
  static const pushAddress = 'v1.pushAddress';
  static const trialReminderDismissed = 'v1.trialReminderDismissed';
  static const joinStatus = 'v1.joinStatus';
  static const accountId = 'v1.accountId';
  static const moderations = 'v1.moderations';
  static const location = 'v1.location';
  static const recentLocations = 'v1.recentLocations';
  static const adminSeen = 'v1.adminSeen';

  /// Yang disimpan per akun (lihat `accountCacheKey`). Semuanya dibuang saat
  /// akunnya dihapus.
  static const perAccount = [
    preferences,
    saved,
    contacted,
    joinStatus,
    membership,
    seenPromotions,
    shownAlerts,
    avatar,
    profilePublic,
    shareInterest,
    look,
    playerTourSeen,
    guideSeen,
    manage,
    manageStash,
    manageQueue,
    managedPbs,
    pbPlusLimitSince,
    pbPlusHintsClosed,
    ownShop,
    shopCustomers,
    trialReminderDismissed,
    pendingPayments,
    accountId,
    location,
    recentLocations,
  ];
}

/// Membaca nilai JSON dari cache. Data rusak atau versi lama diabaikan
/// (kembali ke [fallback]) supaya app tetap bisa dibuka.
T readCached<T>(
  LocalStore store,
  String key,
  T Function(Object? json) decode,
  T fallback,
) {
  final raw = store.read(key);
  if (raw == null) return fallback;
  try {
    return decode(jsonDecode(raw));
  } catch (error) {
    debugPrint('Cache $key tidak terbaca, diabaikan: $error');
    return fallback;
  }
}

/// Menulis nilai ke cache sebagai JSON. Null berarti hapus. Isi yang sama
/// tidak ditulis ulang: menulis ke penyimpanan HP lama itu lambat.
void writeCached(LocalStore store, String key, Object? json) {
  if (json == null) {
    store.remove(key);
    return;
  }
  writeCachedText(store, key, jsonEncode(json));
}

/// [writeCached] untuk isi yang sudah berupa teks JSON.
void writeCachedText(LocalStore store, String key, String text) {
  if (text != store.read(key)) store.write(key, text);
}

/// Angka terbesar di akhir id seperti "m-12", supaya id baru tidak bentrok
/// dengan id yang dipulihkan dari cache.
int maxIdSeq(Iterable<String> ids) {
  var max = 0;
  for (final id in ids) {
    final n = int.tryParse(id.split('-').last) ?? 0;
    if (n > max) max = n;
  }
  return max;
}
