// Edge Function "cek-pembayaran": dipanggil tombol "Cek status" di app.
// Menanyakan status transaksi langsung ke Midtrans, lalu menandai lunas
// kalau sudah dibayar. Ini cadangan untuk notifikasi Midtrans yang tidak
// sampai (misalnya Notification URL di dashboard Midtrans belum diisi atau
// terisi di akun merchant lain).
//
// - Hanya untuk pengguna yang sudah masuk, dan hanya pembayaran miliknya.
// - Nominal dan status dicek ke API Midtrans dengan server key; isi dari
//   app tidak dipercaya.
// - mark_payment_paid hanya berlaku sekali, jadi aman kalau notifikasi
//   Midtrans juga datang.

import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const production = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
const API_URL = production
  ? "https://api.midtrans.com"
  : "https://api.sandbox.midtrans.com";

/// Jenis yang bisa dicek. Samakan dengan `PaymentKind` di app.
const KINDS = new Set([
  "promosi_lomba",
  "langganan_toko",
  "penawaran_toko",
  "pb_plus_bulan",
  "pb_plus_tahun",
]);

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function fail(status: number, message: string): Response {
  return json({ error: message }, status);
}

/// Status Midtrans ke status payments. Sama dengan notifikasi-midtrans.
function mapStatus(transaction: string, fraud?: string): string {
  switch (transaction) {
    case "settlement":
      return "lunas";
    case "capture":
      return !fraud || fraud === "accept" ? "lunas" : "menunggu";
    case "deny":
    case "cancel":
    case "failure":
      return "gagal";
    case "expire":
      return "kedaluwarsa";
    default:
      return "menunggu";
  }
}

async function currentUserId(req: Request): Promise<string | null> {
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
    return typeof user?.id === "string" ? user.id : null;
  } catch (error) {
    console.error("Gagal memeriksa pengguna", error);
    return null;
  }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail(405, "Gunakan POST.");
  const userId = await currentUserId(req);
  if (!userId) return fail(401, "Masuk dulu untuk memeriksa pembayaran.");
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
  if (!KINDS.has(kind) || !refId) return fail(400, "Pembayaran tidak dikenal.");

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  // Beberapa percobaan bayar terakhir untuk barang yang sama.
  const { data: payments, error } = await db
    .from("payments")
    .select("order_id, amount, status")
    .eq("payer_id", userId)
    .eq("kind", kind)
    .eq("ref_id", refId)
    .order("created_at", { ascending: false })
    .limit(5);
  if (error) {
    console.error("Gagal membaca pembayaran", error);
    return fail(500, "Status gagal dicek. Coba lagi.");
  }
  if (!payments || payments.length === 0) {
    return json({ status: "belum_ada" });
  }
  if (payments.some((p) => p.status === "lunas")) {
    return json({ status: "lunas" });
  }

  for (const payment of payments) {
    const res = await fetch(
      `${API_URL}/v2/${encodeURIComponent(payment.order_id)}/status`,
      {
        headers: {
          Accept: "application/json",
          Authorization: `Basic ${btoa(`${serverKey}:`)}`,
        },
      },
    );
    const status = await res.json().catch(() => ({}));
    // 404: halaman bayar dibuka tetapi belum ada transaksi.
    if (!res.ok || typeof status?.transaction_status !== "string") continue;

    const transaction = status.transaction_status as string;
    const next = mapStatus(transaction, status.fraud_status);
    if (next === "lunas") {
      if (Math.round(Number(status.gross_amount)) !== payment.amount) {
        console.error("Nominal tidak cocok", payment.order_id, status.gross_amount);
        continue;
      }
      const { error: paidError } = await db.rpc("mark_payment_paid", {
        p_order_id: payment.order_id,
        p_midtrans_status: transaction,
      });
      if (paidError) {
        console.error("Gagal menandai lunas", paidError);
        return fail(500, "Pembayaran diterima Midtrans, tetapi gagal disimpan. Coba lagi.");
      }
      return json({ status: "lunas" });
    }
    if (next !== payment.status) {
      await db
        .from("payments")
        .update({ status: next, midtrans_status: transaction })
        .eq("order_id", payment.order_id);
    }
  }
  return json({ status: "menunggu" });
});
