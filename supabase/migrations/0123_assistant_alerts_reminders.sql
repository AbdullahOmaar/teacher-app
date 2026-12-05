-- ============================================================================
-- 0123 — المساعد: قواعد التنبيه الشرطية + تذكيرات المتابعة
--        (جولة تطوير الشات الثانية — أمر المالك 2026-12-04)
-- ----------------------------------------------------------------------------
-- قدرتان طلبهما المالك فوق مساعد 0048:
--
-- • assistant_alert_rules: قواعد تنبيه محفوظة («لو غاب طالب أكتر من
--   3 مرات بلّغني»). القاعدة شرط قراءة يُقيَّم عند الطلب فقط (حالة
--   التنبيهات + ملخص اليوم في دالة assistant-chat) — لا إرسال تلقائي
--   ولا جدولة في هذه الجولة. النوع المبني: 'absence' بحدّ غياب.
-- • assistant_reminders: تذكيرات متابعة للمدرّس نفسه («ذكّرني أتابع
--   المتأخرين بكرة») تظهر في ملخص يوم استحقاقها.
--
-- النمط هو نمط 0048 حرفياً: لا كتابة مباشرة من العميل إطلاقاً —
-- الكتابة عبر دوال RPC محروسة فقط (security definer + search_path
-- مثبّت + حارس auth.uid() + دور الممثل عبر assistant_actor_role)،
-- والقراءة للمالك عبر RLS (is_teacher_owner). إنشاء القاعدة/التذكير
-- يمرّ بآلة اقتراح/تأكيد 0048 نفسها في الدالة (أدوات إجراء بهاش) —
-- هذه المهاجرة تبني التخزين ودوال وصوله فقط.
--
-- الجدولان مغطّيان ببوابة التفعيل (0091) كبقية جداول بيانات المدرّس
-- (assistant_runs بينها). وحذف الحساب منذ 0075 حذف ناعم (البيانات
-- تبقى معلّمة) فلا قائمة حذف تُحدَّث هنا؛ وربط teacher_id بـ
-- on delete cascade يغطي أي تطهير صلب مستقبلي.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) جدول قواعد التنبيه
-- ---------------------------------------------------------------------------
create table public.assistant_alert_rules (
  id            uuid primary key default gen_random_uuid(),
  teacher_id    uuid not null references public.teachers (id) on delete cascade,
  created_by    uuid not null,
  kind          text not null check (kind in ('absence')),
  min_absences  integer not null check (min_absences between 1 and 50),
  active        boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index assistant_alert_rules_teacher_active_idx
  on public.assistant_alert_rules (teacher_id, active);

alter table public.assistant_alert_rules enable row level security;

-- المالك يرى الكل؛ لا سياسات كتابة لأي عميل — الكتابة عبر RPC فقط
create policy assistant_alert_rules_owner_select on public.assistant_alert_rules
  for select using (public.is_teacher_owner(teacher_id));

create trigger assistant_alert_rules_updated_trg
  before update on public.assistant_alert_rules
  for each row execute function public.set_updated_at();

revoke all on public.assistant_alert_rules from public, anon, authenticated;
grant select on public.assistant_alert_rules to authenticated;
grant all on public.assistant_alert_rules to service_role;

-- ---------------------------------------------------------------------------
-- 2) جدول التذكيرات
-- ---------------------------------------------------------------------------
create table public.assistant_reminders (
  id            uuid primary key default gen_random_uuid(),
  teacher_id    uuid not null references public.teachers (id) on delete cascade,
  created_by    uuid not null,
  note          text not null check (char_length(note) between 1 and 200),
  due_date      date not null,
  done_at       timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index assistant_reminders_teacher_due_idx
  on public.assistant_reminders (teacher_id, due_date)
  where done_at is null;

alter table public.assistant_reminders enable row level security;

create policy assistant_reminders_owner_select on public.assistant_reminders
  for select using (public.is_teacher_owner(teacher_id));

create trigger assistant_reminders_updated_trg
  before update on public.assistant_reminders
  for each row execute function public.set_updated_at();

revoke all on public.assistant_reminders from public, anon, authenticated;
grant select on public.assistant_reminders to authenticated;
grant all on public.assistant_reminders to service_role;

-- ---------------------------------------------------------------------------
-- 3) بوابة التفعيل (0091): الجدولان بيانات مدرّس تُكتب بـ JWT مدرّس
-- ---------------------------------------------------------------------------
do $$
declare
  t text;
  gated_tables text[] := array['assistant_alert_rules', 'assistant_reminders'];
begin
  foreach t in array gated_tables loop
    execute format('drop trigger if exists activation_gate_trg on public.%I', t);
    execute format(
      'create trigger activation_gate_trg '
      'before insert or update or delete on public.%I '
      'for each row execute function public.activation_gate_guard()', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 4) إضافة قاعدة تنبيه (idempotent: قاعدة نشطة بنفس النوع والحدّ
--    تُعاد كما هي — إعادة الطلب لا تصنع نسخاً)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_add_alert_rule(
  p_teacher_id uuid,
  p_kind text,
  p_min_absences integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  if p_kind <> 'absence' then
    raise exception 'unsupported alert rule kind';
  end if;
  if p_min_absences is null or p_min_absences < 1 or p_min_absences > 50 then
    raise exception 'min_absences must be between 1 and 50';
  end if;
  select id into v_id
  from public.assistant_alert_rules
  where teacher_id = p_teacher_id
    and kind = p_kind
    and min_absences = p_min_absences
    and active
  limit 1;
  if v_id is null then
    insert into public.assistant_alert_rules
      (teacher_id, created_by, kind, min_absences)
    values
      (p_teacher_id, auth.uid(), p_kind, p_min_absences)
    returning id into v_id;
  end if;
  return jsonb_build_object('id', v_id);
end $$;

revoke execute on function public.assistant_add_alert_rule(uuid, text, integer) from public, anon;
grant execute on function public.assistant_add_alert_rule(uuid, text, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- 5) قائمة القواعد النشطة (للتقييم عند الطلب في الدالة)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_list_alert_rules(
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
        'id', r.id,
        'kind', r.kind,
        'min_absences', r.min_absences,
        'active', r.active
      ) order by r.created_at)
     from public.assistant_alert_rules r
     where r.teacher_id = p_teacher_id and r.active),
    '[]'::jsonb);
end $$;

revoke execute on function public.assistant_list_alert_rules(uuid) from public, anon;
grant execute on function public.assistant_list_alert_rules(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 6) حذف قواعد تنبيه الغياب (تعطيل لا حذف صلب — سجلّ القاعدة يبقى):
--    p_min_absences = 0 يعني كل القواعد النشطة. يرجع عدد المعطّلة.
-- ---------------------------------------------------------------------------
create or replace function public.assistant_delete_alert_rules(
  p_teacher_id uuid,
  p_min_absences integer
)
returns integer
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
  v_n integer;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  if p_min_absences is null or p_min_absences < 0 or p_min_absences > 50 then
    raise exception 'min_absences must be between 0 and 50';
  end if;
  update public.assistant_alert_rules
  set active = false
  where teacher_id = p_teacher_id
    and kind = 'absence'
    and active
    and (p_min_absences = 0 or min_absences = p_min_absences);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

revoke execute on function public.assistant_delete_alert_rules(uuid, integer) from public, anon;
grant execute on function public.assistant_delete_alert_rules(uuid, integer) to authenticated;

-- ---------------------------------------------------------------------------
-- 7) إضافة تذكير متابعة
-- ---------------------------------------------------------------------------
create or replace function public.assistant_add_reminder(
  p_teacher_id uuid,
  p_note text,
  p_due_date date
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_role text := public.assistant_actor_role(p_teacher_id);
  v_note text := btrim(coalesce(p_note, ''));
  v_id uuid;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if v_role is null then
    raise exception 'not authorized for this teacher';
  end if;
  if v_note = '' or char_length(v_note) > 200 then
    raise exception 'note must be 1..200 chars';
  end if;
  if p_due_date is null then
    raise exception 'due_date is required';
  end if;
  insert into public.assistant_reminders
    (teacher_id, created_by, note, due_date)
  values
    (p_teacher_id, auth.uid(), v_note, p_due_date)
  returning id into v_id;
  return jsonb_build_object('id', v_id);
end $$;

revoke execute on function public.assistant_add_reminder(uuid, text, date) from public, anon;
grant execute on function public.assistant_add_reminder(uuid, text, date) to authenticated;

-- ---------------------------------------------------------------------------
-- 8) التذكيرات المستحقة حتى تاريخ (غير المنتهية، بالأقدم أولاً،
--    بحدّ 20 حتى لا يبتلع تذكيرٌ متراكم ملخصَ اليوم كله)
-- ---------------------------------------------------------------------------
create or replace function public.assistant_list_due_reminders(
  p_teacher_id uuid,
  p_date date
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
  if p_date is null then
    raise exception 'date is required';
  end if;
  return coalesce(
    (select jsonb_agg(jsonb_build_object(
        'id', r.id,
        'note', r.note,
        'due_date', r.due_date
      ) order by r.due_date, r.created_at)
     from (
       select * from public.assistant_reminders
       where teacher_id = p_teacher_id
         and done_at is null
         and due_date <= p_date
       order by due_date, created_at
       limit 20
     ) r),
    '[]'::jsonb);
end $$;

revoke execute on function public.assistant_list_due_reminders(uuid, date) from public, anon;
grant execute on function public.assistant_list_due_reminders(uuid, date) to authenticated;

commit;
