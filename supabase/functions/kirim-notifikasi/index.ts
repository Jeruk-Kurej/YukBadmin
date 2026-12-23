// Edge Function "kirim-notifikasi": mengantar satu notifikasi dari antrean
// push_queue ke HP penerimanya lewat Firebase Cloud Messaging (FCM).
//
// Dipanggil trigger database (lihat migrasi 20261222090000_notifikasi_hp.sql
// dan 20261223110000_pengingat_otomatis.sql), bukan app, jadi di-deploy dengan
// --no-verify-jwt. Keamanannya: pemanggil hanya mengirim id acak dari antrean,
// satu id hanya bisa diambil sekali, dan isi serta penerimanya selalu dibaca
// dari database.
//
// App yang mendukung ikon berekspresi (mascot) menampilkan notifikasinya
// sendiri, jadi hanya dikirimi data. HP lain tetap menerima notifikasi biasa.
//
// Secret yang dibutuhkan: FIREBASE_SERVICE_ACCOUNT, yaitu seluruh isi file JSON
// dari Firebase > Project settings > Service accounts.

const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type ServiceAccount = {
  client_email: string;
  private_key: string;
  project_id: string;
};

type Device = { fid: string; mascot: boolean };

type Push = {
  topic: string;
  title: string;
  body: string;
  fids: string[];
  // Kosong kalau migrasi 20261223110000 belum dijalankan.
  kind?: "iuran" | "iuran_ubah";
  unpaid_since?: string;
  devices?: Device[];
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/// Memanggil fungsi database sebagai service_role.
async function rpc(name: string, args: unknown): Promise<unknown> {
  const res = await fetch(`${supabaseUrl}/rest/v1/rpc/${name}`, {
    method: "POST",
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(args),
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${name} gagal (${res.status}): ${text}`);
  return text ? JSON.parse(text) : null;
}

function readAccount(): ServiceAccount {
  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!raw) throw new Error("Secret FIREBASE_SERVICE_ACCOUNT belum diatur.");
  let account: Partial<ServiceAccount>;
  try {
    account = JSON.parse(raw);
  } catch {
    throw new Error("FIREBASE_SERVICE_ACCOUNT bukan JSON yang utuh.");
  }
  if (!account.client_email || !account.private_key || !account.project_id) {
    throw new Error("FIREBASE_SERVICE_ACCOUNT bukan kunci service account.");
  }
  return account as ServiceAccount;
}

function base64Url(data: string | ArrayBuffer): string {
  const bytes = typeof data === "string"
    ? new TextEncoder().encode(data)
    : new Uint8Array(data);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary)
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
}

/// Izin sementara dari Google untuk mengirim lewat FCM.
async function accessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const claims = {
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${
    base64Url(JSON.stringify(claims))
  }`;
  const der = Uint8Array.from(
    atob(account.private_key.replace(/-----[^-]+-----|\s/g, "")),
    (c) => c.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${unsigned}.${base64Url(signature)}`,
    }),
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok || typeof data.access_token !== "string") {
    throw new Error(
      `Google menolak kunci Firebase (${res.status}): ${data.error ?? ""}`,
    );
  }
  return data.access_token;
}

type Result = "terkirim" | "mati" | { error: string };

// HP yang mati atau tanpa internet tetap menerimanya selama 3 hari.
const TTL = "259200s";

/// Isi pesan untuk satu HP. Null kalau HP itu tidak perlu dikirimi.
function buildMessage(push: Push, device: Device): object | null {
  const kind = push.kind ?? "iuran";
  if (device.mascot) {
    return {
      fid: device.fid,
      data: {
        kind,
        topic: push.topic,
        title: push.title,
        body: push.body,
        unpaid_since: push.unpaid_since ?? "",
      },
      android: { priority: "HIGH", ttl: TTL },
    };
  }
  // Pesan diam hanya untuk ikon, yang tidak dikenal HP ini.
  if (kind !== "iuran") return null;
  return {
    fid: device.fid,
    notification: { title: push.title, body: push.body },
    data: { topic: push.topic },
    android: {
      priority: "HIGH",
      ttl: TTL,
      notification: {
        channel_id: "yukbadmin_umum",
        tag: push.topic,
        sound: "default",
      },
    },
    apns: {
      headers: { "apns-priority": "10" },
      payload: { aps: { sound: "default" } },
    },
  };
}

async function send(
  message: object,
  project: string,
  access: string,
): Promise<Result> {
  const res = await fetch(
    `https://fcm.googleapis.com/v1/projects/${project}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${access}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ message }),
    },
  );
  if (res.ok) {
    await res.body?.cancel();
    return "terkirim";
  }
  const text = await res.text();
  // App sudah dihapus atau alamatnya diganti: jangan dikirimi lagi.
  if (res.status === 404 && text.includes("UNREGISTERED")) return "mati";
  return { error: `FCM ${res.status}: ${text.slice(0, 300)}` };
}

async function handle(req: Request): Promise<Response> {
  if (req.method !== "POST") return json({ error: "Gunakan POST." }, 405);
  const body = await req.json().catch(() => null);
  const id = String(body?.id ?? "");
  if (!UUID.test(id)) return json({ error: "Id tidak dikenal." }, 400);

  let push: Push | null;
  try {
    push = (await rpc("claim_push", { p_id: id })) as Push | null;
  } catch (error) {
    console.error("Antrean tidak bisa dibaca", error);
    return json({ error: "Belum siap." }, 500);
  }
  if (!push) return json({ ok: true, ignored: true });

  let sent = 0;
  const dead: string[] = [];
  const errors: string[] = [];
  try {
    const targets = (push.devices ??
      push.fids.map((fid): Device => ({ fid, mascot: false })))
      .flatMap((device) => {
        const message = buildMessage(push, device);
        return message ? [{ fid: device.fid, message }] : [];
      });
    if (targets.length === 0) {
      errors.push("Akun ini belum punya HP yang terdaftar.");
    } else {
      const account = readAccount();
      const access = await accessToken(account);
      const results = await Promise.all(
        targets.map(({ message }) =>
          send(message, account.project_id, access)
            .catch((error): Result => ({ error: String(error) }))
        ),
      );
      results.forEach((result, i) => {
        if (result === "terkirim") sent++;
        else if (result === "mati") dead.push(targets[i].fid);
        else errors.push(result.error);
      });
    }
  } catch (error) {
    errors.push(error instanceof Error ? error.message : String(error));
  }
  if (errors.length > 0) console.error("Notifikasi tidak lengkap", id, errors);

  try {
    await rpc("finish_push", {
      p_id: id,
      p_sent: sent,
      p_dead: dead,
      p_error: errors.length > 0 ? errors.join(" | ") : null,
    });
  } catch (error) {
    console.error("Hasil kirim tidak tercatat", error);
  }
  return json({ ok: errors.length === 0, sent });
}

Deno.serve(handle);
