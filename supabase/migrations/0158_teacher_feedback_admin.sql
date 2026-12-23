-- ============================================================================
-- 0158 — ملاحظات المدرسين تظهر في لوحة أدمن المنصة
-- ----------------------------------------------------------------------------
-- المشكلة (بلاغ المالك 2026-12-13): فورم «ملاحظاتك لفريق مستر» بيكتب في
-- جدول teacher_feedback (0052)، والقراءة فيه كانت للمالك فقط
-- (is_teacher_owner) — فملاحظات المدرسين كانت بتتخزن في مكان **محدش
-- بيشوفه**: لا شاشة أدمن، ولا حتى سياسة تسمح لأدمن المنصة يقراها. أول
-- ملاحظة حقيقية (اقتراح من حساب Mister Admin الساعة 02:09) قعدت status
-- 'new' ومحدش وصله.
--
-- الإصلاح (موافقة المالك 2026-12-13):
-- ١) سياستا SELECT/UPDATE على teacher_feedback لـis_platform_admin()
--    — إضافة على سياسات المالك القائمة، مش استبدال لها.
-- ٢) RPC platform_teacher_feedback: قايمة للوحة (باسم المدرس، والفلترة
--    بالحالة/النوع). لازمة لأن RLS على teachers للمالك نفسه فقط، فالأدمن
--    مش قادر يجيب display_name بقراءة مباشرة.
-- ٣) RPC platform_set_teacher_feedback_status: «مقروء»/«مغلق»، موثّقة في
--    سجل التدقيق بنفس نمط set_ticket_status.
--
-- بلا أي تغيير على فورم المدرس ولا على RLS بتاعه: هو لسه بيقرا ملاحظات
-- حسابه بس (policy المالك)، والأدمن بس هو اللي شاف كل الملاحظات.
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) سياسات أدمن المنصة (إضافة — سياسات المالك في 0052 تفضل كما هي)
-- ---------------------------------------------------------------------------
drop policy if exists teacher_feedback_admin_select on public.teacher_feedback;
create policy teacher_feedback_admin_select on public.teacher_feedback
  for select using (public.is_platform_admin());

drop policy if exists teacher_feedback_admin_update on public.teacher_feedback;
create policy teacher_feedback_admin_update on public.teacher_feedback
  for update using (public.is_platform_admin())
  with check (public.is_platform_admin());

-- ---------------------------------------------------------------------------
-- 2) قائمة الملاحظات للأدمن — بمرشّح حالة ونوع اختياريين
-- ---------------------------------------------------------------------------
create or replace function public.platform_teacher_feedback(
  p_status text default null,
  p_kind text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;
  if p_status is not null and p_status not in ('new', 'read', 'closed') then
    raise exception 'invalid feedback status';
  end if;
  if p_kind is not null
    and p_kind not in ('suggestion', 'problem', 'praise', 'other')
  then
    raise exception 'invalid feedback kind';
  end if;

  return coalesce((
    select jsonb_agg(row_to_json(t) order by t.created_at desc)
    from (
      select
        f.id,
        f.teacher_id,
        f.author_user_id,
        f.kind,
        f.body,
        f.status,
        f.created_at,
        f.updated_at,
        te.display_name as teacher_name
      from public.teacher_feedback f
      join public.teachers te on te.id = f.teacher_id
      where (p_status is null or f.status = p_status)
        and (p_kind is null or f.kind = p_kind)
      order by f.created_at desc
      limit 200
    ) t
  ), '[]'::jsonb);
end $$;

revoke execute on function public.platform_teacher_feedback(text, text)
  from public, anon;
grant execute on function public.platform_teacher_feedback(text, text)
  to authenticated;

-- ---------------------------------------------------------------------------
-- 3) تغيير حالة ملاحظة — «مقروء»/«مغلق»، موثّق في سجل التدقيق
-- ---------------------------------------------------------------------------
create or replace function public.platform_set_teacher_feedback_status(
  p_id uuid,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_prev text;
  v_teacher uuid;
begin
  if not public.is_platform_admin() then
    raise exception 'not authorized';
  end if;
  if p_status is null or p_status not in ('new', 'read', 'closed') then
    raise exception 'invalid feedback status';
  end if;

  select status, teacher_id into v_prev, v_teacher
  from public.teacher_feedback where id = p_id;
  if not found then
    raise exception 'feedback not found';
  end if;

  update public.teacher_feedback
  set status = p_status, updated_at = now()
  where id = p_id;

  perform public.log_platform_audit(
    'teacher_feedback_status_changed', v_teacher,
    jsonb_build_object(
      'feedback_id', p_id,
      'previous_status', v_prev, 'new_status', p_status));

  return jsonb_build_object('id', p_id, 'status', p_status);
end $$;

revoke execute on function public.platform_set_teacher_feedback_status(uuid, text)
  from public, anon;
grant execute on function public.platform_set_teacher_feedback_status(uuid, text)
  to authenticated;

commit;
