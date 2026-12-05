-- ============================================================================
-- 0131 — المساعد: ذاكرة المدرّس الدائمة بين الجلسات
--        (بند تحسينات المالك ٢ — 2026-12-05)
-- ----------------------------------------------------------------------------
-- المساعد كان بيفتكر جوه الجلسة بس (history من العميل) وبيبدأ كل
-- جلسة جديدة من صفر. هذا الجدول ذاكرة صريحة صغيرة لكل مدرّس:
-- بنود (مفتاح قصير + قيمة) بيحفظها المدرّس بأمر صريح («افتكر إن…»)
-- أو يلتقطها النظام في حدود ثابتة (source='auto')، وبتتحقن في سياق
-- العقل أول كل طلب (حدّ 20 بنداً، الأحدث أولاً).
--
-- النمط هو نمط 0048/0123 حرفياً: لا كتابة مباشرة من العميل إطلاقاً —
-- الكتابة عبر دوال RPC محروسة فقط (security definer + search_path
-- مثبّت + حارس auth.uid() + دور الممثل عبر assistant_actor_role)،
-- والقراءة للمالك عبر RLS (is_teacher_owner). الدالة تصل عبر RPCs
-- بهوية المستدعي ككل جداول المساعد (لا service role في الدالة).
--
-- الجدول مغطّى ببوابة التفعيل (0091) كبقية جداول بيانات المدرّس.
-- وحذف الحساب منذ 0075 حذف ناعم فلا قائمة حذف تُحدَّث هنا؛ وربط
-- teacher_id بـ on delete cascade يغطي أي تطهير صلب مستقبلي.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) جدول ذاكرة المدرّس
-- ---------------------------------------------------------------------------
create table public.assistant_teacher_memory (
  id          uuid primary key default gen_random_uuid(),
  teacher_id  uuid not null references public.teachers (id) on delete cascade,
  created_by  uuid not null,
  mem_key     text not null check (char_length(btrim(mem_key)) between 1 and 80),
  mem_value   text not null check (char_length(btrim(mem_value)) between 1 and 500),
  source      text not null default 'explicit' check (source in ('explicit', 'auto')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (teacher_id, mem_key)
);

-- قائمة الذاكرة وحقن السياق يقرآن «الأحدث أولاً» لكل مدرّس
create index assistant_teacher_memory_teacher_updated_idx
  on public.assistant_teacher_memory (teacher_id, updated_at desc);

alter table public.assistant_teacher_memory enable row level security;

-- المالك يرى الكل؛ لا سياسات كتابة لأي عميل — الكتابة عبر RPC فقط
create policy assistant_teacher_memory_owner_select on public.assistant_teacher_memory
  for select using (public.is_teacher_owner(teacher_id));

create trigger assistant_teacher_memory_updated_trg
  before update on public.assistant_teacher_memory
  for each row execute function public.set_updated_at();

revoke all on public.assistant_teacher_memory from public, anon, authenticated;
grant select on public.assistant_teacher_memory to authenticated;
grant all on public.assistant_teacher_memory to service_role;

-- ---------------------------------------------------------------------------
-- 2) بوابة التفعيل (0091): الجدول بيانات مدرّس تُكتب بـ JWT مدرّس
-- ---------------------------------------------------------------------------
do $$
begin
  execute 'drop trigger if exists activation_gate_trg on public.assistant_teacher_memory';
  execute 'create trigger activation_gate_trg '
    'before insert or update or delete on public.assistant_teacher_memory '
    'for each row execute function public.activation_gate_guard()';
end $$;

-- ---------------------------------------------------------------------------
-- 3) قائمة ذاكرة المدرّس (الأحدث أولاً، بحدّ 20 — حدّ حقن السياق
--    وقائمة «إنت فاكر عني إيه؟» معاً)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_list_teacher_memory(
  p_teacher_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  return coalesce(
    (select jsonb_agg(jsonb_build_object(
        'id', m.id,
        'mem_key', m.mem_key,
        'mem_value', m.mem_value,
        'source', m.source,
        'updated_at', m.updated_at
      ) order by m.updated_at desc)
     from (
       select * from public.assistant_teacher_memory
       where teacher_id = p_teacher_id
       order by updated_at desc
       limit 20
     ) m),
    '[]'::jsonb);
end $$;

revoke execute on function public.assistant_list_teacher_memory(uuid) from public, anon;
grant execute on function public.assistant_list_teacher_memory(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 4) حفظ بند ذاكرة (upsert على (teacher_id, mem_key): إعادة التذكير
--    بنفس المفتاح تُحدّث القيمة والمصدر لا تصنع نسخة)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_remember_teacher_memory(
  p_teacher_id uuid,
  p_mem_key text,
  p_mem_value text,
  p_source text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
  v_key text := btrim(coalesce(p_mem_key, ''));
  v_value text := btrim(coalesce(p_mem_value, ''));
  v_source text := coalesce(p_source, 'explicit');
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  if v_key = '' or char_length(v_key) > 80 then
    raise exception 'mem_key must be 1..80 chars';
  end if;
  if v_value = '' or char_length(v_value) > 500 then
    raise exception 'mem_value must be 1..500 chars';
  end if;
  if v_source not in ('explicit', 'auto') then
    raise exception 'unsupported memory source';
  end if;
  insert into public.assistant_teacher_memory
    (teacher_id, created_by, mem_key, mem_value, source)
  values
    (p_teacher_id, auth.uid(), v_key, v_value, v_source)
  on conflict (teacher_id, mem_key) do update
    set mem_value = excluded.mem_value,
        source = excluded.source
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'mem_key', v_key);
end $$;

revoke execute on function public.assistant_remember_teacher_memory(uuid, text, text, text) from public, anon;
grant execute on function public.assistant_remember_teacher_memory(uuid, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 5) نسيان بند ذاكرة: بمفتاحه، أو الكل حين p_mem_key فارغ/null.
--    يرجع عدد المحذوف.
-- ---------------------------------------------------------------------------
create or replace function public.assistant_forget_teacher_memory(
  p_teacher_id uuid,
  p_mem_key text
)
returns integer
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
  v_key text := btrim(coalesce(p_mem_key, ''));
  v_n integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  delete from public.assistant_teacher_memory
  where teacher_id = p_teacher_id
    and (v_key = '' or mem_key = v_key);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke execute on function public.assistant_forget_teacher_memory(uuid, text) from public, anon;
grant execute on function public.assistant_forget_teacher_memory(uuid, text) to authenticated;

commit;
