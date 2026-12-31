-- Grafik mingguan statistik toko: 8 minggu, bukan hanya minggu-minggu di
-- dalam 30 hari terakhir.
--
-- Perkiraan minggu depan dihitung di app dari minggu yang sudah penuh, jadi
-- perlu riwayat yang lebih panjang. Minggunya mulai hari Senin waktu Jakarta.
-- Aman dijalankan ulang.

begin;

create or replace function public.shop_weekly(p_shop text, p_weeks integer default 8)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with batas as (
    select date_trunc('week', now() at time zone 'Asia/Jakarta')::date
      - 7 * (p_weeks - 1) as mulai
  )
  select coalesce(jsonb_agg(w order by w.week_start), '[]'::jsonb) from (
    select week_start, sum(impressions) as impressions,
      sum(taps) as taps, sum(contacts) as contacts
    from (
      select date_trunc('week', i.day)::date as week_start,
        sum(i.count)::bigint as impressions, 0::bigint as taps, 0::bigint as contacts
      from public.product_impressions i, batas
      where i.shop_id = p_shop and i.day >= batas.mulai
      group by 1
      union all
      select date_trunc('week', e.created_at at time zone 'Asia/Jakarta')::date,
        0::bigint,
        count(*) filter (where e.kind = 'tekan'),
        count(*) filter (where e.kind = 'kontak')
      from public.product_events e, batas
      where e.shop_id = p_shop
        and e.created_at >= batas.mulai::timestamp at time zone 'Asia/Jakarta'
      group by 1
    ) u
    group by week_start
  ) w;
$$;
-- Hanya lewat shop_stats(), yang memeriksa pemilik dan paketnya.
revoke all on function public.shop_weekly(text, integer) from public, anon, authenticated;

create or replace function public.shop_stats(p_shop text, p_days integer default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  -- Yang ditolak bukan pemilik atau admin.
  v_all jsonb := public.shop_stats_full(p_shop, p_days);
  v_level text := case when public.is_admin() then 'pro'
    else public.shop_stats_level(p_shop) end;
begin
  if v_level = 'basic' then
    v_all := v_all || '{"top_products": [], "weekly": [], "sources": []}'::jsonb;
  else
    v_all := v_all || jsonb_build_object('weekly', public.shop_weekly(p_shop));
  end if;
  return v_all || jsonb_build_object('level', v_level);
end;
$$;
revoke all on function public.shop_stats(text, integer) from public, anon;
grant execute on function public.shop_stats(text, integer) to authenticated;

commit;
