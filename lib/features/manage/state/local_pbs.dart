import '../../../core/data/local_store.dart';
import '../../pb/state/providers.dart' show accountKey;
import '../data/manage_codec.dart';
import '../data/manage_models.dart';
import '../data/manage_sync.dart' show ManagedPb;
import 'manage_providers.dart' show copyPb;

/// PB milik satu akun yang tersimpan di HP ini, tanpa harus masuk ke akunnya.
/// Hanya untuk mode tanpa server: semua akun ada di satu HP.
class LocalPbs {
  const LocalPbs(this.store, this.email);

  final LocalStore store;
  final String email;

  /// Id PB lokal hanya beda di dalam satu akun, jadi salinan yang bentrok
  /// diberi akhiran ini.
  static const _twin = '-2';

  String _key(String base) => accountKey(base, email);

  List<ManagedPb> get _list => readCached(
    store,
    _key(CacheKeys.managedPbs),
    (json) => [for (final p in json! as List) ManagedPb.fromJson(p)],
    const <ManagedPb>[],
  );

  void _saveList(Iterable<ManagedPb> list) => writeCached(
    store,
    _key(CacheKeys.managedPbs),
    [for (final p in list) p.toJson()],
  );

  /// PB yang terakhir dibuka. Yang lain ada di [_stash].
  ManageState get _opened => readCached(
    store,
    _key(CacheKeys.manage),
    manageStateFromJson,
    const ManageState(),
  );

  T _stash<T>(T Function(Object? json) read, T none) =>
      readCached(store, _key(CacheKeys.manageStash), read, none);

  void _putInStash(ManageState data) =>
      writeCached(store, _key(CacheKeys.manageStash), {
        ..._stash((json) => json! as Map<String, Object?>, const {}),
        data.pb!.id: manageStateToJson(data),
      });

  void _open(ManageState data) =>
      writeCached(store, _key(CacheKeys.manage), manageStateToJson(data));

  /// Semua PB yang bisa dibuka akun ini.
  List<ManageState> get all => [
    if (_opened case final data when data.hasPb) data,
    ..._stash(
      (json) => [for (final x in (json! as Map).values) manageStateFromJson(x)],
      const <ManageState>[],
    ),
  ];

  /// Yang dimiliki, bukan yang cuma ikut diurus.
  List<ManageState> get owned {
    final helped = {
      for (final p in _list)
        if (!p.owner) p.id,
    };
    return [
      for (final data in all)
        if (!helped.contains(data.pb!.id)) data,
    ];
  }

  /// Menyimpan perubahan pada PB yang sudah ada.
  void save(ManageState data) =>
      _opened.pb?.id == data.pb!.id ? _open(data) : _putInStash(data);

  /// Menambah PB ke akun ini. Mengembalikan id-nya di sini.
  String add(ManageState data, {required bool owner, bool newOwner = false}) {
    final list = _list;
    var id = data.pb!.id;
    while (list.any((p) => p.id == id)) {
      id = '$id$_twin';
    }
    final pb = copyPb(data.pb!, id: id);
    final own = data.copyWith(pb: pb);
    _opened.hasPb ? _putInStash(own) : _open(own);
    _saveList([
      ...list,
      ManagedPb(id: id, name: pb.name, owner: owner, newOwner: newOwner),
    ]);
    return id;
  }

  /// Membuang PB [original] yang cuma ikut diurus, karena sekarang dimiliki.
  void dropHelped(String original) {
    final gone = {
      for (final p in _list)
        if (!p.owner && isCopyOf(p.id, original)) p.id,
    };
    if (gone.isEmpty) return;
    _saveList(_list.where((p) => !gone.contains(p.id)));
    final left = all.where((data) => !gone.contains(data.pb!.id)).toList();
    store
      ..remove(_key(CacheKeys.manage))
      ..remove(_key(CacheKeys.manageStash));
    for (final data in left) {
      _opened.hasPb ? _putInStash(data) : _open(data);
    }
  }

  /// Akun [gone] sudah dihapus: tidak lagi jadi pengurus, dan namanya di daftar
  /// member tidak tertaut ke akun lagi.
  void forget(String gone) {
    for (final data in all) {
      if (!data.coManagers.any((c) => c.account == gone) &&
          !data.members.any((m) => m.account == gone)) {
        continue;
      }
      save(
        data.copyWith(
          members: [
            for (final m in data.members)
              m.account == gone ? m.copyWith(clearAccount: true) : m,
          ],
          coManagers: [
            for (final c in data.coManagers)
              if (c.account != gone) c,
          ],
        ),
      );
    }
  }

  /// Akun [gone] keluar dari PB [pbId]. Iurannya yang sudah lunas tetap ada.
  void leave(String pbId, String gone) {
    for (final data in all) {
      if (data.pb!.id != pbId) continue;
      final ids = {
        for (final m in data.members)
          if (m.account == gone) m.id,
      };
      if (ids.isEmpty) continue;
      save(
        data.copyWith(
          members: [
            for (final m in data.members)
              if (!ids.contains(m.id)) m,
          ],
          events: [
            for (final e in data.events)
              e.copyWith(
                rsvps: {...e.rsvps}..removeWhere((id, _) => ids.contains(id)),
                waitlist: [
                  for (final id in e.waitlist)
                    if (!ids.contains(id)) id,
                ],
                dues: {...e.dues}
                  ..removeWhere((id, d) => ids.contains(id) && !d.paid),
              ),
          ],
        ),
      );
    }
  }

  /// [id] adalah PB [original] dari akun lain (lihat [add]).
  static bool isCopyOf(String id, String original) {
    while (id != original && id.endsWith(_twin)) {
      id = id.substring(0, id.length - _twin.length);
    }
    return id == original;
  }
}
