-- ============================================================================
-- 0124 — المساعد: إشارات التعلّم من التصحيحات
--        (جولة تطوير الشات الثالثة «خواريزمية أقوى» — أمر المالك 2026-12-04)
-- ----------------------------------------------------------------------------
-- حلقة تعلّم من تصحيحات المدرّس («لا قصدي الغايبين»): كل تصحيح ناجح
-- يُسجَّل إشارة (من نية ← إلى نية + عدّاد مرات) ويستخدمها المخطط
-- الحتمي في assistant-chat لترجيح النية المتعلَّمة عند تعادل/غموض
-- لاحق — في الجلسة نفسها وعبر الجلسات لنفس المدرّس. الترجيح انحياز
-- محدود بسقف (لا يتجاوز هامشاً صغيراً متنامياً مع التكرار) ولا
-- يلغي أي بوابة أمان: الإشارات تخصّ قراءات/توجيهات فقط، والإجراءات
-- الكاتبة تبقى خلف آلة الاقتراح/التأكيد بهاشها كما هي.
--
-- خصوصية بالتصميم: الجدول لا يحمل أي نص من كلام المدرّس ولا أي
-- بيانات شخصية — أسماء نوايا من قائمة مغلقة (نوايا سجلّ المخطط
-- الثلاث عشرة) وعدّاد صحيح فقط.
--
-- النمط هو نمط 0123/0048 حرفياً: لا كتابة مباشرة من العميل إطلاقاً —
-- الكتابة عبر RPC محروسة فقط (security definer + search_path مثبّت +
-- حارس auth.uid() + دور الممثل عبر assistant_actor_role)، والقراءة
-- للمالك عبر RLS (is_teacher_owner). الجدول مغطّى ببوابة التفعيل
-- (0091) كبقية جداول بيانات المدرّس، وحذف الحساب ناعم منذ 0075
-- وربط teacher_id بـ on delete cascade يغطي أي تطهير صلب مستقبلي.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) جدول إشارات التصحيح
-- ---------------------------------------------------------------------------
create table public.assistant_intent_corrections (
  id          uuid primary key default gen_random_uuid(),
  teacher_id  uuid not null references public.teachers (id) on delete cascade,
  from_intent text not null check (from_intent in (
    'help', 'generate_sessions', 'add_student', 'unpaid_students',
    'absence_summary', 'collection_summary', 'homework_summary',
    'sessions_overview', 'daily_brief', 'group_report',
    'compare_groups', 'entity_search', 'alert_status'
  )),
  to_intent   text not null check (to_intent in (
    'help', 'generate_sessions', 'add_student', 'unpaid_students',
    'absence_summary', 'collection_summary', 'homework_summary',
    'sessions_overview', 'daily_brief', 'group_report',
    'compare_groups', 'entity_search', 'alert_status'
  )),
  check (from_intent <> to_intent),
  hits        integer not null default 1 check (hits >= 1),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (teacher_id, from_intent, to_intent)
);

create index assistant_intent_corrections_teacher_idx
  on public.assistant_intent_corrections (teacher_id, hits desc);

alter table public.assistant_intent_corrections enable row level security;

-- المالك يرى الكل؛ لا سياسات كتابة لأي عميل — الكتابة عبر RPC فقط
create policy assistant_intent_corrections_owner_select
  on public.assistant_intent_corrections
  for select using (public.is_teacher_owner(teacher_id));

create trigger assistant_intent_corrections_updated_trg
  before update on public.assistant_intent_corrections
  for each row execute function public.set_updated_at();

revoke all on public.assistant_intent_corrections from public, anon, authenticated;
grant select on public.assistant_intent_corrections to authenticated;
grant all on public.assistant_intent_corrections to service_role;

-- ---------------------------------------------------------------------------
-- 2) بوابة التفعيل (0091): الجدول بيانات مدرّس تُكتب بـ JWT مدرّس
-- ---------------------------------------------------------------------------
do $$
begin
  execute 'drop trigger if exists activation_gate_trg on public.assistant_intent_corrections';
  execute
    'create trigger activation_gate_trg '
    'before insert or update or delete on public.assistant_intent_corrections '
    'for each row execute function public.activation_gate_guard()';
end $$;

-- ---------------------------------------------------------------------------
-- 3) تسجيل إشارة تصحيح (upsert: إشارة قائمة يزيد عدّادها — التكرار
--    هو ما يرفع وزن التعلّم في المخطط، بسقف من جهته)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_record_intent_correction(
  p_teacher_id uuid,
  p_from_intent text,
  p_to_intent text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
  v_intents text[] := array[
    'help', 'generate_sessions', 'add_student', 'unpaid_students',
    'absence_summary', 'collection_summary', 'homework_summary',
    'sessions_overview', 'daily_brief', 'group_report',
    'compare_groups', 'entity_search', 'alert_status'
  ];
  v_hits integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  if p_from_intent is null or not (p_from_intent = any (v_intents)) then
    raise exception 'unknown from_intent';
  end if;
  if p_to_intent is null or not (p_to_intent = any (v_intents)) then
    raise exception 'unknown to_intent';
  end if;
  if p_from_intent = p_to_intent then
    raise exception 'from_intent and to_intent must differ';
  end if;
  insert into public.assistant_intent_corrections
    (teacher_id, from_intent, to_intent, hits)
  values
    (p_teacher_id, p_from_intent, p_to_intent, 1)
  on conflict (teacher_id, from_intent, to_intent)
  do update set hits = public.assistant_intent_corrections.hits + 1
  returning hits into v_hits;
  return jsonb_build_object('hits', v_hits);
end $$;

revoke execute on function public.assistant_record_intent_correction(uuid, text, text) from public, anon;
grant execute on function public.assistant_record_intent_correction(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 4) قائمة إشارات مدرّس (الأقوى أولاً، بحدّ 20 — المخطط يقرأها عند
--    كل توجيه غامض؛ ما زاد عن الحدّ أضعف من أن يؤثّر أصلاً)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_list_intent_corrections(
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
        'from_intent', c.from_intent,
        'to_intent', c.to_intent,
        'hits', c.hits
      ) order by c.hits desc, c.created_at)
     from (
       select * from public.assistant_intent_corrections
       where teacher_id = p_teacher_id
       order by hits desc, created_at
       limit 20
     ) c),
    '[]'::jsonb);
end $$;

revoke execute on function public.assistant_list_intent_corrections(uuid) from public, anon;
grant execute on function public.assistant_list_intent_corrections(uuid) to authenticated;

commit;
