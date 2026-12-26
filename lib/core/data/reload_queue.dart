/// Memuat ulang satu per satu. Yang diminta selagi ada yang berjalan digabung
/// dan dikerjakan sesudahnya, supaya jawaban lama yang datang terlambat tidak
/// menimpa yang lebih baru.
///
/// Yang diminta adalah daftar id, atau null untuk semuanya.
class ReloadQueue {
  ReloadQueue(this._load);

  final Future<void> Function(Set<String>? ids) _load;
  Future<void>? _running;
  Future<void>? _waiting;
  Set<String>? _ids;

  /// Selesai begitu [ids] sudah dimuat dengan data sesudah pemanggilan ini.
  Future<void> add(Set<String>? ids) {
    if (_waiting case final waiting?) {
      final before = _ids;
      _ids = ids == null || before == null ? null : {...before, ...ids};
      return waiting;
    }
    final running = _running;
    if (running == null) return _start(ids);
    _ids = ids;
    Future<void> next(Object? _) {
      _waiting = null;
      return _start(_ids);
    }

    return _waiting = running.then(next, onError: next);
  }

  Future<void> _start(Set<String>? ids) =>
      _running = _load(ids).whenComplete(() => _running = null);
}
