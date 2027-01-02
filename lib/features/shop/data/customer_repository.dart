import 'package:supabase_flutter/supabase_flutter.dart';

import 'customer_models.dart';
import 'shop_backend.dart' show ShopBackendException;

/// Pelanggan toko di Supabase (migrasi `pelanggan_toko`). Hanya pemilik
/// tokonya yang bisa membaca dan mengubahnya.
abstract interface class CustomerRepository {
  Future<CustomerBook> load(String shopId);
  Future<void> saveCustomer(String shopId, ShopCustomer customer);
  Future<void> deleteCustomer(String customerId);

  /// Catatan baru memakai jatah bulan ini; server menolak kalau sudah habis.
  Future<void> addService(String shopId, ShopService service);
  Future<void> updateService(ShopService service);
  Future<void> deleteService(String serviceId);
  Future<void> addWait(String shopId, StockWait wait);
  Future<void> updateWait(StockWait wait);
  Future<void> deleteWait(String waitId);
}

class SupabaseCustomerRepository implements CustomerRepository {
  const SupabaseCustomerRepository(this.client);

  final SupabaseClient client;

  /// Pesan dari server sudah berbahasa Indonesia.
  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PostgrestException catch (e) {
      throw ShopBackendException(
        e.code == 'P0001' || e.code == '42501' && !e.message.contains('policy')
            ? e.message
            : 'Belum tersimpan. Coba lagi sebentar lagi.',
      );
    }
  }

  @override
  Future<CustomerBook> load(String shopId) async {
    final (customers, services, waits, usage) = await (
      client
          .from('shop_customers')
          .select()
          .eq('shop_id', shopId)
          .order('name'),
      client
          .from('shop_services')
          .select()
          .eq('shop_id', shopId)
          .order('received_at', ascending: false),
      client
          .from('shop_waits')
          .select()
          .eq('shop_id', shopId)
          .order('created_at'),
      client.from('shop_service_usage').select().eq('shop_id', shopId),
    ).wait;
    return CustomerBook(
      customers: [for (final r in customers) ShopCustomer.fromRow(r)],
      services: [for (final r in services) ShopService.fromRow(r)],
      waits: [for (final r in waits) StockWait.fromRow(r)],
      usage: {
        for (final r in usage)
          CustomerBook.monthKey(DateTime.parse(r['month'] as String)):
              (r['used'] as num).toInt(),
      },
    );
  }

  @override
  Future<void> saveCustomer(String shopId, ShopCustomer customer) => _run(
    () => client.from('shop_customers').upsert({
      ...customer.toRow(),
      'shop_id': shopId,
    }),
  );

  @override
  Future<void> deleteCustomer(String customerId) =>
      _run(() => client.from('shop_customers').delete().eq('id', customerId));

  @override
  Future<void> addService(String shopId, ShopService service) => _run(
    () => client.from('shop_services').insert({
      ...service.toRow(),
      'shop_id': shopId,
    }),
  );

  @override
  Future<void> updateService(ShopService service) => _run(
    () => client
        .from('shop_services')
        .update(service.toRow())
        .eq('id', service.id),
  );

  @override
  Future<void> deleteService(String serviceId) =>
      _run(() => client.from('shop_services').delete().eq('id', serviceId));

  @override
  Future<void> addWait(String shopId, StockWait wait) => _run(
    () =>
        client.from('shop_waits').insert({...wait.toRow(), 'shop_id': shopId}),
  );

  @override
  Future<void> updateWait(StockWait wait) => _run(
    () => client.from('shop_waits').update(wait.toRow()).eq('id', wait.id),
  );

  @override
  Future<void> deleteWait(String waitId) =>
      _run(() => client.from('shop_waits').delete().eq('id', waitId));
}
