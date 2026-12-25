/// Halaman yang dibuka saat notifikasi HP diketuk. [topic] ditulis server
/// (`push_queue`) atau app sendiri, misalnya "tinjau|pb|pb-7".
///
/// `pbId` diisi untuk halaman Mode Pengurus: PB itu dibuka dulu. Selain yang
/// tercantum di sini, kabarnya ada di halaman Notifikasi.
({String route, String? pbId}) pushTarget(String? topic) {
  ({String route, String? pbId}) to(String route, [String? pbId]) =>
      (route: route, pbId: pbId);
  return switch ((topic ?? '').split('|')) {
    ['lapor' || 'pb-baru', final id, ...] ||
    ['tinjau', 'pb', final id, ...] => to('/admin/pb/$id'),
    ['ganti-paket', final id, ...] ||
    ['tinjau', 'toko', final id, ...] => to('/admin/toko/$id'),
    ['nonaktif', 'pb', final id, ...] => to('/kelola/beranda', id),
    ['keluar', final id, ...] => to('/kelola/member', id),
    ['plus-berakhir', final id, ...] => to('/kelola/paket', id),
    ['nonaktif', 'toko', ...] || ['paket', ...] => to('/toko-saya/paket'),
    ['laporan-bulanan', ...] => to('/toko-saya/statistik'),
    _ => to('/notifikasi'),
  };
}
