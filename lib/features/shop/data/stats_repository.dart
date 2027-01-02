import 'package:supabase_flutter/supabase_flutter.dart';

import 'stats_models.dart';

/// Pencatatan dan pembacaan Statistik Pengunjung toko (migrasi
/// `statistik_pengunjung`). Pemain hanya menulis lewat fungsi server; toko
/// hanya membaca ringkasan, bukan baris kejadian.
abstract interface class StatsRepository {
  Future<void> record(String productId, StatKind kind, StatSource source);

  /// Tayangan berkelompok; server menolak lebih dari 50 baris per panggilan.
  Future<void> impressions(List<({String productId, StatSource source})> rows);

  /// Halaman toko dibuka pemain.
  Future<void> visit(String shopId);

  Future<ShopStats> stats(String shopId);

  Future<List<Interested>> interested(String shopId);
}

class SupabaseStatsRepository implements StatsRepository {
  const SupabaseStatsRepository(this.client);

  final SupabaseClient client;

  @override
  Future<void> record(String productId, StatKind kind, StatSource source) =>
      client.rpc(
        'record_product_event',
        params: {
          'p_product': productId,
          'p_kind': kind.name,
          'p_source': source.name,
        },
      );

  @override
  Future<void> impressions(
    List<({String productId, StatSource source})> rows,
  ) => client.rpc(
    'record_impressions',
    params: {
      'p_rows': [
        for (final r in rows)
          {'product_id': r.productId, 'source': r.source.name},
      ],
    },
  );

  @override
  Future<void> visit(String shopId) =>
      client.rpc('record_shop_visit', params: {'p_shop': shopId});

  @override
  Future<ShopStats> stats(String shopId) async {
    final json = await client.rpc('shop_stats', params: {'p_shop': shopId});
    return ShopStats.fromJson(json as Map<String, dynamic>);
  }

  @override
  Future<List<Interested>> interested(String shopId) async {
    final rows =
        await client.rpc('shop_interested', params: {'p_shop': shopId}) as List;
    return [
      for (final r in rows)
        Interested(
          name: (r as Map<String, dynamic>)['name'] as String,
          taps: (r['taps'] as num).toInt(),
        ),
    ];
  }
}
