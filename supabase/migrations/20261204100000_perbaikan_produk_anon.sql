-- YukBadmin: perbaikan untuk 20261202110000_langganan_toko.sql.
-- Policy yb_products_select memanggil is_shop_owner(), tetapi fungsi itu
-- hanya boleh dipanggil akun yang masuk. Akibatnya pengunjung tanpa akun
-- mendapat "permission denied for function is_shop_owner" saat membaca
-- produk. Untuk pengunjung, auth.uid() kosong, jadi fungsi ini selalu
-- mengembalikan false; aman diizinkan.

grant execute on function public.is_shop_owner(text) to anon;
