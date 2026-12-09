-- Gộp đáp án hỏi đáp NGUYÊN TỬ ngay trong DB (thay cho kiểu "tải cả kho về -> gộp -> ghi đè" ở máy chủ web).
-- * Không mất đáp án khi nhiều máy gửi cùng lúc (khoá dòng quiz_bank trong lúc gộp).
-- * Máy chủ web không phải tải cả kho (hàng chục KB) mỗi lần có người gửi câu mới -> giảm egress Supabase.
-- Chỉ THÊM 1 hàm: không sửa / xoá bảng hay dữ liệu nào. Máy chủ web tự quay về cách cũ nếu hàm này chưa có.
create or replace function public.auto_quiz_merge(p_entries jsonb, p_max int default 20000)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  cur jsonb;
  k text;
  v text;
  n int;
  added int := 0;
begin
  if p_entries is null or jsonb_typeof(p_entries) <> 'object' then
    return jsonb_build_object('added', 0, 'count', 0);
  end if;
  insert into public.auto_settings (key, value) values ('quiz_bank', '{}'::jsonb)
    on conflict (key) do nothing;
  select value into cur from public.auto_settings where key = 'quiz_bank' for update;
  if cur is null or jsonb_typeof(cur) <> 'object' then
    cur := '{}'::jsonb;
  end if;
  select count(*) into n from jsonb_object_keys(cur);
  for k, v in select e.key, e.value from jsonb_each_text(p_entries) e loop
    if length(k) < 4 or v is null or v = '' then continue; end if;
    if (cur ->> k) is not distinct from v then continue; end if;
    if not (cur ? k) then
      if n >= p_max then continue; end if;
      n := n + 1;
    end if;
    cur := cur || jsonb_build_object(k, v);
    added := added + 1;
  end loop;
  if added > 0 then
    update public.auto_settings set value = cur, updated_at = now() where key = 'quiz_bank';
  end if;
  return jsonb_build_object('added', added, 'count', n);
end $$;

revoke all on function public.auto_quiz_merge(jsonb, int) from public, anon, authenticated;
grant execute on function public.auto_quiz_merge(jsonb, int) to service_role;
