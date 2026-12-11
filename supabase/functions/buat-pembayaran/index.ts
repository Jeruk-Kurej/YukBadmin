// Edge Function "buat-pembayaran": membuat transaksi Midtrans Snap untuk
// sesuatu yang dibayar ke YukBadmin, lalu mengembalikan tautan halaman bayar.
//
// - Hanya untuk pengguna yang sudah masuk (token dicek ke Supabase Auth).
// - App hanya mengirim jenis dan id yang dibayar. Nominal ditentukan di sini
//   (PRICES), jadi app tidak bisa mengubah harga.
// - Server key Midtrans disimpan sebagai secret MIDTRANS_SERVER_KEY dan
//   tidak pernah dikirim ke app. MIDTRANS_IS_PRODUCTION=true untuk akun
//   produksi; selain itu Sandbox.
// - Lunas atau tidaknya diputuskan Edge Function notifikasi-midtrans, bukan
//   app.

import { createClient } from "npm:@supabase/supabase-js@2.49.4";

/// Harga tetap dalam rupiah. Samakan dengan `Pricing` di lib/features/payment.
/// Penawaran toko (`penawaran_toko`) tidak di sini: nominalnya diambil dari
/// baris `shop_offers` yang dikirim admin. PB Plus (`pb_plus_bulan`,
/// `pb_plus_tahun`) juga tidak: harganya dibaca dari tabel `pb_plus_config`
/// supaya bisa diubah tanpa merilis ulang.
const PRICES: Record<string, { amount: number; name: string }> = {
  promosi_lomba: { amount: 25000, name: "Promosi lomba YukBadmin" },
  langganan_toko: { amount: 49000, name: "Langganan toko YukBadmin 30 hari" },
};

const PB_PLUS_KINDS: Record<string, { key: string; name: string }> = {
  pb_plus_bulan: { key: "price_month", name: "PB Plus YukBadmin 1 bulan" },
  pb_plus_tahun: { key: "price_year", name: "PB Plus YukBadmin 1 tahun" },
};

const PLAN_NAMES: Record<string, string> = {
  basic: "Basic",
  plus: "Plus",
  pro: "Pro",
  khusus: "Kesepakatan khusus",
};

const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const production = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
const SNAP_URL = production
  ? "https://app.midtrans.com/snap/v1/transactions"
  : "https://app.sandbox.midtrans.com/snap/v1/transactions";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/// Pesan galat untuk pengguna, dalam Bahasa Indonesia.
function fail(status: number, message: string): Response {
  return json({ error: message }, status);
}

type User = { id: string; email?: string };

async function currentUser(req: Request): Promise<User | null> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return null;
  const url = Deno.env.get("SUPABASE_URL");
  const key = req.headers.get("apikey") ?? Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !key) return null;
  try {
    const res = await fetch(`${url}/auth/v1/user`, {
      headers: { Authorization: auth, apikey: key },
    });
    if (!res.ok) return null;
    const user = await res.json();
    return typeof user?.id === "string" ? user : null;
  } catch (error) {
    console.error("Gagal memeriksa pengguna", error);
    return null;
  }
}

function newOrderId(kind: string): string {
  const prefix = kind === "promosi_lomba"
    ? "YB-L"
    : kind in PB_PLUS_KINDS
    ? "YB-P"
    : "YB-T";
  const random = crypto.randomUUID().replaceAll("-", "").slice(0, 8);
  return `${prefix}-${Date.now().toString(36)}-${random}`;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail(405, "Gunakan POST.");
  const user = await currentUser(req);
  if (!user) return fail(401, "Masuk dulu untuk membayar.");
  if (!serverKey) {
    console.error("Secret MIDTRANS_SERVER_KEY belum diatur");
    return fail(503, "Pembayaran belum siap. Hubungi tim YukBadmin.");
  }

  let kind: string;
  let refId: string;
  try {
    const body = await req.json();
    kind = String(body.kind ?? "");
    refId = String(body.ref_id ?? "");
  } catch {
    return fail(400, "Isi permintaan tidak bisa dibaca.");
  }
  let price = PRICES[kind];
  if (!price && kind !== "penawaran_toko" && !(kind in PB_PLUS_KINDS)) {
    return fail(400, "Jenis pembayaran ini belum tersedia.");
  }
  if (!refId) return fail(400, "Yang dibayar belum dipilih.");

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  if (kind === "promosi_lomba") {
    const { data: lomba, error } = await db
      .from("competitions")
      .select("id, status, created_by")
      .eq("id", refId)
      .maybeSingle();
    if (error) {
      console.error("Gagal membaca lomba", error);
      return fail(500, "Pembayaran gagal dimulai. Coba lagi.");
    }
    if (!lomba || lomba.created_by !== user.id) {
      return fail(404, "Lomba tidak ditemukan.");
    }
    if (lomba.status !== "menunggu_bayar") {
      return fail(409, "Lomba ini belum disetujui admin, sudah dibayar, atau dibatalkan.");
    }
    const { data: payable } = await db.rpc("competition_payable", { p_id: refId });
    if (payable !== true) {
      return fail(409, "Batas bayar 7 hari sudah lewat. Ajukan lombanya lagi.");
    }
  }

  if (kind === "penawaran_toko") {
    const { data: tawar, error } = await db
      .from("shop_offers")
      .select("id, total, plan, months, shop_id, shops(owner_id)")
      .eq("id", refId)
      .maybeSingle();
    if (error) {
      console.error("Gagal membaca penawaran", error);
      return fail(500, "Pembayaran gagal dimulai. Coba lagi.");
    }
    // deno-lint-ignore no-explicit-any
    const owner = (tawar?.shops as any)?.owner_id;
    if (!tawar || owner !== user.id) {
      return fail(404, "Penawaran tidak ditemukan.");
    }
    const { data: payable } = await db.rpc("offer_payable", { p_offer: refId });
    if (payable !== true) {
      return fail(409, "Penawaran ini sudah dibayar, diganti, atau lewat 7 hari. Hubungi tim YukBadmin.");
    }
    if (!(tawar.total > 0)) {
      return fail(409, "Penawaran ini gratis dan sudah aktif.");
    }
    price = {
      amount: tawar.total,
      // Midtrans membatasi nama item 50 karakter.
      name: `Toko YukBadmin ${PLAN_NAMES[tawar.plan] ?? tawar.plan} ${tawar.months} bulan`.slice(0, 50),
    };
  }

  if (kind in PB_PLUS_KINDS) {
    // Hanya pengurus aktif PB ini yang boleh membayarkan paketnya.
    const { data: pengurus, error } = await db
      .from("pb_managers")
      .select("id")
      .eq("pb_id", refId)
      .eq("user_id", user.id)
      .eq("status", "aktif")
      .maybeSingle();
    if (error) {
      console.error("Gagal membaca pengurus PB", error);
      return fail(500, "Pembayaran gagal dimulai. Coba lagi.");
    }
    if (!pengurus) return fail(404, "PB tidak ditemukan.");
    const { data: harga, error: hargaError } = await db
      .from("pb_plus_config")
      .select("value")
      .eq("key", PB_PLUS_KINDS[kind].key)
      .maybeSingle();
    if (hargaError || !(Number(harga?.value) > 0)) {
      console.error("Harga PB Plus belum diatur", hargaError);
      return fail(503, "Harga PB Plus belum siap. Hubungi tim YukBadmin.");
    }
    price = { amount: Number(harga!.value), name: PB_PLUS_KINDS[kind].name };
  }

  if (kind === "langganan_toko") {
    const { data: toko, error } = await db
      .from("shops")
      .select("id, owner_id")
      .eq("id", refId)
      .maybeSingle();
    if (error) {
      console.error("Gagal membaca toko", error);
      return fail(500, "Pembayaran gagal dimulai. Coba lagi.");
    }
    if (!toko || toko.owner_id !== user.id) {
      return fail(404, "Toko tidak ditemukan.");
    }
  }

  if (!price) return fail(400, "Jenis pembayaran ini belum tersedia.");

  const orderId = newOrderId(kind);
  const { error: insertError } = await db.from("payments").insert({
    order_id: orderId,
    kind,
    ref_id: refId,
    amount: price.amount,
    payer_id: user.id,
  });
  if (insertError) {
    console.error("Gagal mencatat pembayaran", insertError);
    return fail(500, "Pembayaran gagal dimulai. Coba lagi.");
  }

  const snap = await fetch(SNAP_URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      Authorization: `Basic ${btoa(`${serverKey}:`)}`,
    },
    body: JSON.stringify({
      transaction_details: { order_id: orderId, gross_amount: price.amount },
      item_details: [
        { id: kind, price: price.amount, quantity: 1, name: price.name },
      ],
      customer_details: user.email ? { email: user.email } : undefined,
    }),
  });
  const result = await snap.json().catch(() => ({}));
  if (!snap.ok || typeof result?.redirect_url !== "string") {
    console.error("Midtrans menolak transaksi", snap.status, result);
    await db
      .from("payments")
      .update({ status: "gagal", midtrans_status: `snap_${snap.status}` })
      .eq("order_id", orderId);
    return fail(502, "Midtrans sedang tidak bisa dihubungi. Coba lagi nanti.");
  }

  return json({ order_id: orderId, redirect_url: result.redirect_url });
});
