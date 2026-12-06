-- Isian daftar jenis untuk artikel Tahukah Kamu?: judul daftar, nama jenis,
-- dan keterangannya. Gambarnya (sampul dan gambar per jenis) dimasukkan
-- sendiri lewat halaman admin.
--
-- Jalankan di SQL Editor setelah 20261206170000_tahukah_kamu.sql. Aman
-- dijalankan ulang: daftar yang sudah diisi lewat admin tidak ditimpa. Kalau
-- sebelumnya sempat menjalankan versi berisi alamat "asset:", alamat itu
-- dibersihkan supaya kotaknya kosong dan siap diisi gambar.

begin;

-- Bersihkan alamat gambar bundel dari versi sebelumnya.
update public.articles
set cover_url = null, photo_credit = null
where kind = 'edukasi' and cover_url like 'asset:%';

update public.articles set
  items_title = 'Kelas berat raket',
  items = '[
  {
    "name": "3U",
    "description": "85–89 gram. Paling berat di antara ketiganya."
  },
  {
    "name": "4U",
    "description": "80–84 gram."
  },
  {
    "name": "5U",
    "description": "75–79 gram. Paling ringan, paling mudah diayun cepat."
  }
]'::jsonb
where id = 'artikel-08'
  and (items = '[]'::jsonb or items::text like '%asset:%');

update public.articles set
  items_title = 'Titik keseimbangan',
  items = '[
  {
    "name": "Head heavy",
    "description": "Berat lebih banyak di kepala raket."
  },
  {
    "name": "Even balance",
    "description": "Seimbang, jalan tengah di antara keduanya."
  },
  {
    "name": "Head light",
    "description": "Berat lebih dekat ke gagang, ganti arah terasa lebih mudah."
  }
]'::jsonb
where id = 'artikel-09'
  and (items = '[]'::jsonb or items::text like '%asset:%');

update public.articles set
  items_title = 'Tegangan senar',
  items = '[
  {
    "name": "Lebih kendur",
    "description": "Sekitar 20–24 lbs. Lebih memaafkan dan ramah untuk lengan, disarankan untuk pemain baru."
  },
  {
    "name": "Lebih kencang",
    "description": "Kontrol lebih tajam, tetapi butuh ayunan yang sudah terlatih."
  }
]'::jsonb
where id = 'artikel-10'
  and (items = '[]'::jsonb or items::text like '%asset:%');

update public.articles set
  items_title = 'Jenis grip',
  items = '[
  {
    "name": "Grip handuk",
    "description": "Bahan katun, unggul menyerap keringat."
  },
  {
    "name": "Overgrip",
    "description": "Lapisan tipis di atas grip bawaan yang menambah tebal gagang."
  }
]'::jsonb
where id = 'artikel-11'
  and (items = '[]'::jsonb or items::text like '%asset:%');

update public.articles set
  items_title = 'Jenis shuttlecock',
  items = '[
  {
    "name": "Shuttlecock bulu",
    "description": "Sekitar 16 helai bulu angsa atau bebek. Rapuh, jadi cepat rusak."
  },
  {
    "name": "Shuttlecock sintetis",
    "description": "Dikembangkan sebagai pilihan yang lebih awet."
  }
]'::jsonb
where id = 'artikel-12'
  and (items = '[]'::jsonb or items::text like '%asset:%');

update public.articles set
  items_title = 'Angka kecepatan',
  items = '[
  {
    "name": "76",
    "description": "Paling lambat. Cocok untuk tempat panas, lembap, atau tinggi."
  },
  {
    "name": "77",
    "description": "Sedikit lebih cepat dari 76."
  },
  {
    "name": "78",
    "description": "Lebih cepat lagi."
  },
  {
    "name": "79",
    "description": "Paling cepat di antara keempatnya."
  }
]'::jsonb
where id = 'artikel-13'
  and (items = '[]'::jsonb or items::text like '%asset:%');

update public.articles set
  items_title = 'Bedanya',
  items = '[
  {
    "name": "Sepatu lari",
    "description": "Banyak jaring, tumit lebih tinggi, dan bantalan empuk. Kurang stabil untuk gerak ke samping."
  },
  {
    "name": "Sepatu badminton",
    "description": "Sol karet anti-selip yang tetap mencengkeram saat bergerak cepat."
  }
]'::jsonb
where id = 'artikel-15'
  and (items = '[]'::jsonb or items::text like '%asset:%');

commit;
