// Edge Function "notifikasi-midtrans": menerima HTTP notification dari
// Midtrans setelah status transaksi berubah, lalu menandai pembayaran dan
// menyalakan yang dibayar (misalnya menayangkan lomba).
//
// Dipanggil server Midtrans, bukan app, jadi di-deploy dengan
// --no-verify-jwt. Keamanannya dari dua pemeriksaan:
// 1. signature_key = SHA-512(order_id + status_code + gross_amount +
//    server key), sesuai dokumentasi Midtrans.
// 2. Status dicek ulang langsung ke API Midtrans; isi notifikasi tidak
//    dipercaya begitu saja.
// Notifikasi bisa datang berkali-kali; mark_payment_paid hanya berlaku
// sekali.

import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
const production = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
const API_URL = production
  ? "https://api.midtrans.com"
  : "https://api.sandbox.midtrans.com";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

async function sha512Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-512",
    new TextEncoder().encode(text),
  );
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/// Status Midtrans ke status payments.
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

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Gunakan POST." }, 405);
  if (!serverKey) {
    console.error("Secret MIDTRANS_SERVER_KEY belum diatur");
    return json({ error: "Belum siap." }, 503);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Isi tidak terbaca." }, 400);
  }
  const orderId = String(body.order_id ?? "");
  const statusCode = String(body.status_code ?? "");
  const grossAmount = String(body.gross_amount ?? "");
  const signature = String(body.signature_key ?? "");
  if (!orderId || !signature) return json({ error: "Data kurang." }, 400);

  const expected = await sha512Hex(
    `${orderId}${statusCode}${grossAmount}${serverKey}`,
  );
  if (expected !== signature) {
    console.warn("Tanda tangan notifikasi tidak cocok", orderId);
    return json({ error: "Tanda tangan tidak cocok." }, 401);
  }

  // Cek ulang ke Midtrans.
  const check = await fetch(`${API_URL}/v2/${encodeURIComponent(orderId)}/status`, {
    headers: {
      Accept: "application/json",
      Authorization: `Basic ${btoa(`${serverKey}:`)}`,
    },
  });
  const status = await check.json().catch(() => ({}));
  if (!check.ok || typeof status?.transaction_status !== "string") {
    console.error("Gagal cek status ke Midtrans", check.status, status);
    // 500 supaya Midtrans mengirim ulang notifikasinya nanti.
    return json({ error: "Status belum bisa dicek." }, 500);
  }

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  const { data: payment } = await db
    .from("payments")
    .select("order_id, amount, status")
    .eq("order_id", orderId)
    .maybeSingle();
  if (!payment) {
    // Misalnya notifikasi uji dari dashboard Midtrans. Jawab 200 supaya
    // tidak dikirim ulang.
    console.warn("Pembayaran tidak dikenal", orderId);
    return json({ ok: true, ignored: true });
  }
  if (Math.round(Number(status.gross_amount)) !== payment.amount) {
    console.error("Nominal tidak cocok", orderId, status.gross_amount);
    return json({ error: "Nominal tidak cocok." }, 400);
  }

  const transaction = status.transaction_status as string;
  const next = mapStatus(transaction, status.fraud_status);
  if (next === "lunas") {
    const { error } = await db.rpc("mark_payment_paid", {
      p_order_id: orderId,
      p_midtrans_status: transaction,
    });
    if (error) {
      console.error("Gagal menandai lunas", error);
      return json({ error: "Gagal menyimpan." }, 500);
    }
  } else if (payment.status !== "lunas") {
    await db
      .from("payments")
      .update({ status: next, midtrans_status: transaction })
      .eq("order_id", orderId);
  }
  return json({ ok: true });
});
