import '../../gear/data/gear_models.dart';
import '../widgets/admin_widgets.dart' show inDaysText;
import 'admin_seen.dart' show adminNewsWindow;

/// Paketnya habis dalam tujuh hari ke depan.
bool shopEnding(Shop s, DateTime now) =>
    s.isListed(now) && s.subscribedUntil!.difference(now) <= adminNewsWindow;

/// Toko aktif yang perlu ditindak admin: minta ganti paket, atau paketnya mau
/// habis.
bool shopNeedsWork(Shop s, DateTime now) =>
    s.status == ShopStatus.aktif &&
    !s.hidden &&
    s.deleteAt == null &&
    (s.planRequest != null || shopEnding(s, now));

/// "Paket habis 4 hari lagi".
String shopEndingText(Shop s, DateTime now) =>
    'Paket habis ${inDaysText(s.subscribedUntil!, now)}';
