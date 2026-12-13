-- Pengurus boleh melampirkan bukti transfer member (misalnya yang dikirim
-- lewat WhatsApp). Sebelumnya hanya member PB yang boleh mengunggah ke bucket
-- bukti-transfer. Folder tetap <pb_id>/<event_id>/<akun pengunggah>/<berkas>.
begin;

drop policy if exists yb_bukti_insert_pengurus on storage.objects;

create policy yb_bukti_insert_pengurus on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'bukti-transfer'
    and (storage.foldername(name))[3] = (select auth.uid())::text
    and public.is_pb_manager((storage.foldername(name))[1])
    and public.event_pb((storage.foldername(name))[2]) = (storage.foldername(name))[1]
  );

commit;
