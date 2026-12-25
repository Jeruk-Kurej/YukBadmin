// Edge Function "baca-catatan": membaca foto catatan member PB (tulisan
// tangan, buku absen, poster, atau tangkapan layar) dengan Gemini dari
// Google AI Studio, lalu mengembalikan baris member yang diperiksa pengurus
// sebelum disimpan.
//
// Kunci API disimpan sebagai secret GEMINI_API_KEY di Supabase dan tidak
// pernah dikirim ke app. Fungsi ini hanya bisa dipanggil pengguna yang sudah
// masuk: selain verify_jwt di gateway (yang juga meloloskan publishable key),
// token pemanggil dicek ke Supabase Auth. Foto tidak disimpan di server ini.
//
// Catatan privasi: di tingkat gratis Gemini API, Google memakai isi
// permintaan untuk meningkatkan produknya. App memberi tahu pengurus soal
// ini sebelum foto dipilih. Aktifkan billing di AI Studio supaya data tidak
// dipakai, tanpa perlu mengubah kode.

import { ApiError, FinishReason, GoogleGenAI } from "npm:@google/genai@3.6.1";

const MODEL = "gemini-3.5-flash-lite";
const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
const MEDIA_TYPES = ["image/jpeg", "image/png", "image/webp"];

const SYSTEM = `Kamu membantu pengurus PB (klub badminton komunitas di Indonesia) memindahkan catatan member lama ke aplikasi.
Dari foto catatan, ambil satu baris per orang:
- name: nama orang seperti tertulis, huruf besar di awal kata. Jangan menebak nama yang tidak terbaca.
- type: "insidental" kalau tertulis insidental, tamu, harian, drop in, atau per sesi; selain itu "tetap".
- amount: nominal iuran dalam rupiah sebagai angka bulat (300rb = 300000), atau null kalau tidak ada.
- paid: true kalau ada tanda lunas, sudah bayar, transfer, atau centang; false kalau tertulis belum, nunggak, atau silang; null kalau tidak ada keterangan.
- needsReview: true kalau tulisan kabur, nama terpotong, atau kamu tidak yakin; false kalau jelas.
- reason: kalau needsReview true, alasan singkat dalam Bahasa Indonesia (misalnya "Tulisan nama kurang jelas"); selain itu null.
- source: teks baris itu persis seperti di foto.
Lewati judul, tanggal, jam, nomor HP, total, dan baris yang bukan nama orang. Kalau tidak ada daftar orang di foto, kembalikan rows kosong.`;

const ROW_SCHEMA = {
  type: "object",
  properties: {
    name: { type: "string" },
    type: { type: "string", enum: ["tetap", "insidental"] },
    amount: { anyOf: [{ type: "integer" }, { type: "null" }] },
    paid: { anyOf: [{ type: "boolean" }, { type: "null" }] },
    needsReview: { type: "boolean" },
    reason: { anyOf: [{ type: "string" }, { type: "null" }] },
    source: { type: "string" },
  },
  required: ["name", "type", "amount", "paid", "needsReview", "reason", "source"],
};

const OUTPUT_SCHEMA = {
  type: "object",
  properties: { rows: { type: "array", items: ROW_SCHEMA } },
  required: ["rows"],
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/// Pesan galat untuk pengurus, dalam Bahasa Indonesia.
function fail(status: number, message: string): Response {
  return json({ error: message }, status);
}

// Memastikan pemanggil adalah pengguna yang sudah masuk. Publishable key
// ikut di dalam app, jadi kunci itu saja tidak cukup untuk memakai kuota AI.
async function isSignedIn(req: Request): Promise<boolean> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return false;
  const url = Deno.env.get("SUPABASE_URL");
  const key = req.headers.get("apikey") ?? Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !key) return false;
  try {
    const res = await fetch(`${url}/auth/v1/user`, {
      headers: { Authorization: auth, apikey: key },
    });
    return res.ok;
  } catch (error) {
    console.error("Gagal memeriksa pengguna", error);
    return false;
  }
}

// Memakai satu jatah foto PB ini (claim_note_scan). Pesan penolakannya sudah
// dalam Bahasa Indonesia dan aman ditampilkan.
async function claimScan(req: Request, pbId: string | null): Promise<{ id: number } | Response> {
  const url = Deno.env.get("SUPABASE_URL");
  const key = req.headers.get("apikey") ?? Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  try {
    const res = await fetch(`${url}/rest/v1/rpc/claim_note_scan`, {
      method: "POST",
      headers: {
        Authorization: req.headers.get("Authorization") ?? "",
        apikey: key,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ p_pb: pbId }),
    });
    const body = await res.json();
    if (res.ok) return { id: Number(body) };
    if (body?.code === "P0001" || body?.code === "42501") {
      return fail(403, String(body.message));
    }
    console.error("Jatah foto gagal dicek", body);
  } catch (error) {
    console.error("Jatah foto gagal dicek", error);
  }
  return fail(503, "Jatah fotomu belum bisa dicek. Coba lagi.");
}

// Foto gagal dibaca: jatahnya dikembalikan.
async function releaseScan(id: number): Promise<void> {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  try {
    const res = await fetch(`${url}/rest/v1/rpc/release_note_scan`, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, apikey: key, "Content-Type": "application/json" },
      body: JSON.stringify({ p_id: id }),
    });
    if (!res.ok) console.error("Jatah foto gagal dikembalikan", await res.text());
  } catch (error) {
    console.error("Jatah foto gagal dikembalikan", error);
  }
}

const apiKey = Deno.env.get("GEMINI_API_KEY");
const ai = apiKey ? new GoogleGenAI({ apiKey }) : null;

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail(405, "Gunakan POST.");
  if (!(await isSignedIn(req))) {
    return fail(401, "Masuk dulu untuk membaca foto catatan.");
  }
  if (!ai) {
    console.error("Secret GEMINI_API_KEY belum diatur");
    return fail(503, "Layanan baca foto belum siap. Hubungi tim YukBadmin.");
  }

  let image: string;
  let mediaType: string;
  let pbId: string | null;
  try {
    const body = await req.json();
    image = String(body.image ?? "");
    mediaType = String(body.mediaType ?? "image/jpeg");
    pbId = typeof body.pbId === "string" ? body.pbId : null;
  } catch {
    return fail(400, "Isi permintaan tidak bisa dibaca.");
  }
  if (!image) return fail(400, "Foto belum dikirim.");
  if (!MEDIA_TYPES.includes(mediaType)) {
    return fail(400, "Format foto tidak didukung. Pakai JPG atau PNG.");
  }
  // Panjang base64 kira-kira 4/3 ukuran berkas.
  if (image.length * 0.75 > MAX_IMAGE_BYTES) {
    return fail(413, "Foto terlalu besar. Maksimal 5 MB.");
  }

  const claim = await claimScan(req, pbId);
  if (claim instanceof Response) return claim;
  const { response, read } = await readNote(ai, image, mediaType);
  if (!read) await releaseScan(claim.id);
  return response;
});

/// `read` false kalau tidak ada nama yang terbaca, apa pun sebabnya.
async function readNote(
  ai: GoogleGenAI,
  image: string,
  mediaType: string,
): Promise<{ response: Response; read: boolean }> {
  const failed = (status: number, message: string) => ({
    response: fail(status, message),
    read: false,
  });
  try {
    const response = await ai.models.generateContent({
      model: MODEL,
      contents: [
        { inlineData: { mimeType: mediaType, data: image } },
        { text: "Baca daftar member dari foto ini." },
      ],
      config: {
        systemInstruction: SYSTEM,
        responseMimeType: "application/json",
        responseJsonSchema: OUTPUT_SCHEMA,
      },
    });

    if (response.promptFeedback?.blockReason) {
      return failed(422, "Foto ini tidak bisa dibaca. Coba foto lain atau tempel teksnya.");
    }
    const finish = response.candidates?.[0]?.finishReason;
    if (finish === FinishReason.MAX_TOKENS) {
      return failed(422, "Catatannya terlalu panjang. Foto sebagian demi sebagian.");
    }
    if (finish && finish !== FinishReason.STOP) {
      return failed(422, "Foto ini tidak bisa dibaca. Coba foto lain atau tempel teksnya.");
    }
    const parsed = JSON.parse(response.text ?? "") as { rows?: unknown[] };
    const rows = parsed.rows ?? [];
    return { response: json({ rows }), read: rows.length > 0 };
  } catch (error) {
    if (error instanceof ApiError) {
      if (error.status === 429) {
        return failed(429, "Batas pemakaian gratis hari ini tercapai. Coba lagi nanti atau tempel teksnya.");
      }
      if (error.status === 400) {
        return failed(400, "Foto tidak bisa diproses. Coba foto lain.");
      }
      if (error.status === 401 || error.status === 403) {
        console.error("GEMINI_API_KEY salah atau tidak punya akses");
        return failed(503, "Layanan baca foto belum siap. Hubungi tim YukBadmin.");
      }
    }
    console.error(error);
    return failed(502, "Gagal membaca foto. Coba lagi.");
  }
}
