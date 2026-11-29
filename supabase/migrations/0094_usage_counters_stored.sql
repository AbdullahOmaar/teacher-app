-- ============================================================================
-- 0094 — عدّادات استخدام مخزّنة لكل المفاتيح (P-05 — خطة الأداء PR-03):
-- المشكلة: usage_summary (0062) تحسب أربعة من مفاتيحها الخمسة حياً في كل
-- نداء: عدّ الطلاب النشطين + عدّ أعضاء الفريق + عدّ تشغيلات المساعد في
-- الشهر + مجموع أحجام storage.objects بمسح LIKE على بادئة الحساب —
-- القياس قبل التغيير (characterization — مدرس الديمو): نداء واحد =
-- ‏10.03ms تنفيذ و‏1807 ‏buffer hits، وأثقل مكوّن هو مسح التخزين.
--
-- قرار المالك 2026-11-29 ~07:04: أرقام الاستخدام عدّادات مخزّنة في قاعدة
-- البيانات — تحديث عند الكتابة + مصالحة ليلية. هذه المهاجرة تنفّذ القرار
-- وتتجاوز بوعي مبرّر 0062 الأصلي («محسوب حياً فلا انحراف أبداً»):
-- الانحراف صار مضبوطاً بآليتين — التحديث عند الكتابة يعيد الحساب من
-- المصدر نفسه (قيمة مرجعية لا دلتا تراكمية — فلا انحراف يتراكم أصلاً)،
-- والمصالحة الليلية تعيد حساب كل المفاتيح لكل المدرسين من مصادرها.
--
-- التصميم:
-- • usage_counters تُوسَّع بأربعة مفاتيح: ‏students_active (نقطة زمنية)،
--   ‏team_members (نقطة زمنية)، ‏storage_bytes (نقطة زمنية — بايتات)،
--   ‏ai_messages_month (شهري) — وتُخزَّن قيم النقطة الزمنية على صف
--   الشهر الحالي. عمود value يُوسَّع لـbigint (البايتات تتجاوز int).
-- • تحديث عند الكتابة بتريجرات AFTER: ‏students (إدراج/حذف/تغيّر
--   paused أو teacher_id) ← إعادة حساب students_active من المصدر؛
--   ‏teacher_members (إدراج/حذف) ← team_members؛ ‏storage.objects
--   (إدراج/حذف/تحديث metadata لباكت payment-proofs) ← storage_bytes؛
--   ‏assistant_runs (إدراج) ← ai_messages_month بدلتا +1 (نفس نمط
--   رسائل واتساب في 0062 — الاستهلاك تراكمي بالشهر).
-- • تريجر التخزين لا يكسر عملية التخزين أبداً: جسمه داخل كتلة
--   exception تبتلع أي خطأ (ابتلاع مقصود وموثّق هنا) — العدّاد جهد
--   أفضل عند الكتابة والمصالحة الليلية هي المرجع المصحّح.
-- • ‏messages_month لا تُمسّ: عدّادها هو سجل الاستهلاك المرجعي بتصميم
--   0062 (محاولة إرسال = مستهلَكة حتى لو حُذف صف السجل لاحقاً —
--   متحقق حياً: عدّاد الديمو 19 بينما سجل الشهر الحالي 0 بعد تنضيفات
--   جولات الاختبار) — فالمصالحة لا تعيد حسابها من السجل أبداً.
-- • ‏usage_summary تُعاد كتابتها: تقرأ المفاتيح الخمسة من العدّادات
--   باستعلام واحد على صفوف المفتاح الأساسي، ولكل مفتاح غائب صفّه
--   ترجع للحساب الحي نفسه من 0062 (سلوك الشهر الجديد قبل أول كتابة
--   أو مصالحة) — الحارس والحدود الفعّالة وشكل المخرجات بلا أي تغيير.
-- • ‏reconcile_usage_counters(): مصالحة ليلية (pg_cron ‏02:15) تعيد
--   حساب المفاتيح الأربعة لكل المدرسين من مصادرها دفعة واحدة.
-- • إنفاذ حد الطلاب (enforce_student_limit في 0062) لا يُمسّ: الإنفاذ
--   يبقى عدّاً حياً دقيقاً عند الإدراج كما هو.
--
-- تعبئة رجعية عند التطبيق: المفاتيح الأربعة تُحسب لكل المدرسين من
-- مصادرها (نفس عبارات المصالحة) — فأول قراءة بعد التطبيق مطابقة
-- للحساب الحي بايت-بايت (متحقق بالـcharacterization قبل/بعد).
--
-- ‏Rollback: ‏cron.unschedule('usage-counters-reconcile-nightly') +
-- حذف التريجرات الأربع ودوالها + حذف صفوف المفاتيح الأربعة الجديدة +
-- إعادة قيد CHECK لمفتاح messages_month وحده + إعادة تعريف
-- ‏usage_summary بنص 0062 §3 حرفياً (المهاجرة 0062 في التاريخ).
-- توسيع value لـbigint يبقى (توسيع آمن بلا أثر سلوكي).
-- ============================================================================

begin;

-- ---------------------------------------------------------------------------
-- 1) توسيع الجدول: value ‏bigint + مفاتيح العدّادات الأربعة الجديدة
-- ---------------------------------------------------------------------------
alter table public.usage_counters
  alter column value type bigint;

alter table public.usage_counters
  drop constraint if exists usage_counters_counter_key_check;

alter table public.usage_counters
  add constraint usage_counters_counter_key_check
  check (counter_key in ('messages_month', 'ai_messages_month',
                         'students_active', 'team_members',
                         'storage_bytes'));

-- ---------------------------------------------------------------------------
-- 2) إعادة حساب مرجعية لمفتاح واحد لمدرس واحد — من المصدر دائماً
-- ---------------------------------------------------------------------------
create or replace function public.usage_counter_refresh(
  p_teacher_id uuid,
  p_key text
)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_period date := date_trunc('month', now())::date;
  v_value bigint;
begin
  v_value := case p_key
    when 'students_active' then
      (select count(*) from public.students
        where teacher_id = p_teacher_id and paused = false)
    when 'team_members' then
      (select count(*) from public.teacher_members
        where teacher_id = p_teacher_id)
    when 'storage_bytes' then
      (select coalesce(sum((metadata ->> 'size')::bigint), 0)
         from storage.objects
        where bucket_id = 'payment-proofs'
          and name like p_teacher_id::text || '/%')
    when 'ai_messages_month' then
      (select count(*) from public.assistant_runs
        where teacher_id = p_teacher_id
          and created_at >= v_period)
    else null
  end;
  if v_value is null then
    return;
  end if;
  insert into public.usage_counters
    (teacher_id, period_month, counter_key, value)
  values (p_teacher_id, v_period, p_key, v_value)
  on conflict (teacher_id, period_month, counter_key)
  do update set value = excluded.value, updated_at = now();
end $$;

-- مساعد تريجر/مصالحة فقط: لا استدعاء مباشر من العميل.
revoke execute on function public.usage_counter_refresh(uuid, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3) تريجرات التحديث عند الكتابة — مفاتيح الحالة (إعادة حساب مرجعية)
-- ---------------------------------------------------------------------------
create or replace function public.sync_usage_counter_students()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if tg_op = 'INSERT' then
    perform public.usage_counter_refresh(new.teacher_id, 'students_active');
  elsif tg_op = 'DELETE' then
    perform public.usage_counter_refresh(old.teacher_id, 'students_active');
  else
    perform public.usage_counter_refresh(new.teacher_id, 'students_active');
    if old.teacher_id <> new.teacher_id then
      perform public.usage_counter_refresh(old.teacher_id, 'students_active');
    end if;
  end if;
  return null;
end $$;

revoke execute on function public.sync_usage_counter_students()
  from public, anon, authenticated;

create trigger students_usage_counter_trg
  after insert or delete or update of paused, teacher_id
  on public.students
  for each row execute function public.sync_usage_counter_students();

create or replace function public.sync_usage_counter_team()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  if tg_op = 'INSERT' then
    perform public.usage_counter_refresh(new.teacher_id, 'team_members');
  elsif tg_op = 'DELETE' then
    perform public.usage_counter_refresh(old.teacher_id, 'team_members');
  end if;
  return null;
end $$;

revoke execute on function public.sync_usage_counter_team()
  from public, anon, authenticated;

create trigger teacher_members_usage_counter_trg
  after insert or delete on public.teacher_members
  for each row execute function public.sync_usage_counter_team();

-- تريجر التخزين: لا يكسر عملية التخزين أبداً — أي خطأ يُبتلع داخل
-- الكتلة (مقصود وموثّق في الترويسة) والمصالحة الليلية تصحّح.
create or replace function public.sync_usage_counter_storage()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_bucket text;
  v_name text;
  v_prefix text;
begin
  begin
    v_bucket := case when tg_op = 'DELETE' then old.bucket_id
                     else new.bucket_id end;
    v_name := case when tg_op = 'DELETE' then old.name else new.name end;
    if v_bucket = 'payment-proofs' and v_name like '%/%' then
      v_prefix := split_part(v_name, '/', 1);
      if v_prefix ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
        perform public.usage_counter_refresh(v_prefix::uuid, 'storage_bytes');
      end if;
    end if;
  exception when others then
    null;
  end;
  return null;
end $$;

revoke execute on function public.sync_usage_counter_storage()
  from public, anon, authenticated;

create trigger storage_objects_usage_counter_trg
  after insert or delete or update of metadata on storage.objects
  for each row execute function public.sync_usage_counter_storage();

-- ---------------------------------------------------------------------------
-- 4) تريجر الاستهلاك الشهري — رسائل الذكاء (دلتا +1، نمط 0062 نفسه)
-- ---------------------------------------------------------------------------
create or replace function public.bump_usage_counter_ai()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  insert into public.usage_counters
    (teacher_id, period_month, counter_key, value)
  values (new.teacher_id, date_trunc('month', new.created_at)::date,
          'ai_messages_month', 1)
  on conflict (teacher_id, period_month, counter_key)
  do update set value = public.usage_counters.value + 1,
                updated_at = now();
  return new;
end $$;

revoke execute on function public.bump_usage_counter_ai()
  from public, anon, authenticated;

create trigger assistant_runs_count_trg
  after insert on public.assistant_runs
  for each row execute function public.bump_usage_counter_ai();

-- ---------------------------------------------------------------------------
-- 5) تعبئة رجعية — المفاتيح الأربعة لكل المدرسين من مصادرها
-- ---------------------------------------------------------------------------
insert into public.usage_counters
  (teacher_id, period_month, counter_key, value)
select t.id, date_trunc('month', now())::date, 'students_active',
       (select count(*) from public.students s
         where s.teacher_id = t.id and s.paused = false)
  from public.teachers t
on conflict (teacher_id, period_month, counter_key)
do update set value = excluded.value, updated_at = now();

insert into public.usage_counters
  (teacher_id, period_month, counter_key, value)
select t.id, date_trunc('month', now())::date, 'team_members',
       (select count(*) from public.teacher_members m
         where m.teacher_id = t.id)
  from public.teachers t
on conflict (teacher_id, period_month, counter_key)
do update set value = excluded.value, updated_at = now();

insert into public.usage_counters
  (teacher_id, period_month, counter_key, value)
select t.id, date_trunc('month', now())::date, 'storage_bytes',
       (select coalesce(sum((o.metadata ->> 'size')::bigint), 0)
          from storage.objects o
         where o.bucket_id = 'payment-proofs'
           and o.name like t.id::text || '/%')
  from public.teachers t
on conflict (teacher_id, period_month, counter_key)
do update set value = excluded.value, updated_at = now();

insert into public.usage_counters
  (teacher_id, period_month, counter_key, value)
select t.id, date_trunc('month', now())::date, 'ai_messages_month',
       (select count(*) from public.assistant_runs r
         where r.teacher_id = t.id
           and r.created_at >= date_trunc('month', now()))
  from public.teachers t
on conflict (teacher_id, period_month, counter_key)
do update set value = excluded.value, updated_at = now();

commit;

begin;

-- ---------------------------------------------------------------------------
-- 6) المصالحة الليلية — إعادة حساب المفاتيح الأربعة لكل المدرسين
-- ---------------------------------------------------------------------------
create or replace function public.reconcile_usage_counters()
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_period date := date_trunc('month', now())::date;
begin
  insert into public.usage_counters
    (teacher_id, period_month, counter_key, value)
  select t.id, v_period, 'students_active',
         (select count(*) from public.students s
           where s.teacher_id = t.id and s.paused = false)
    from public.teachers t
  on conflict (teacher_id, period_month, counter_key)
  do update set value = excluded.value, updated_at = now();

  insert into public.usage_counters
    (teacher_id, period_month, counter_key, value)
  select t.id, v_period, 'team_members',
         (select count(*) from public.teacher_members m
           where m.teacher_id = t.id)
    from public.teachers t
  on conflict (teacher_id, period_month, counter_key)
  do update set value = excluded.value, updated_at = now();

  insert into public.usage_counters
    (teacher_id, period_month, counter_key, value)
  select t.id, v_period, 'storage_bytes',
         (select coalesce(sum((o.metadata ->> 'size')::bigint), 0)
            from storage.objects o
           where o.bucket_id = 'payment-proofs'
             and o.name like t.id::text || '/%')
    from public.teachers t
  on conflict (teacher_id, period_month, counter_key)
  do update set value = excluded.value, updated_at = now();

  insert into public.usage_counters
    (teacher_id, period_month, counter_key, value)
  select t.id, v_period, 'ai_messages_month',
         (select count(*) from public.assistant_runs r
           where r.teacher_id = t.id and r.created_at >= v_period)
    from public.teachers t
  on conflict (teacher_id, period_month, counter_key)
  do update set value = excluded.value, updated_at = now();

  -- messages_month لا تُمسّ عمداً: عدّادها سجل الاستهلاك المرجعي
  -- (0062) والسجل التفصيلي نفسه قابل للحذف بالتنضيف والاحتفاظ.
end $$;

-- المصالحة تعمل من pg_cron وservice role فقط — لا استدعاء عميل.
revoke execute on function public.reconcile_usage_counters()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 7) usage_summary — قراءة العدّادات المخزّنة (حارس وحدود ومخرجات 0062
--    نفسها حرفياً؛ التغيير الوحيد: مصدر قيم «used»)
-- ---------------------------------------------------------------------------
create or replace function public.usage_summary(p_teacher_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, extensions
as $$
declare
  v_ent jsonb;
  v_limits jsonb;
  v_period date := date_trunc('month', now())::date;
  v_students bigint;
  v_messages bigint;
  v_storage_bytes bigint;
  v_storage_mb integer;
  v_team bigint;
  v_ai bigint;
  v_out jsonb := '{}'::jsonb;
  v_key text;
  v_limit integer;
  v_used bigint;
begin
  -- الحارس يعمل أيضاً عند غياب الجلسة: بلا auth.uid() يرفض الكل.
  -- العضو النشط مشمول: مسار إضافة الطالب يمر به أيضاً.
  if not (public.is_teacher_owner(p_teacher_id)
          or public.is_teacher_member(p_teacher_id)
          or public.is_platform_admin()) then
    raise exception 'not authorized';
  end if;

  -- الحدود الفعّالة من 0059 (باقة ⊕ تجاوزات) — بلا اشتراك ترجع null
  -- فتكون كل الحدود null (بلا حد) بدل قيم مخترعة.
  v_ent := public.effective_entitlements(p_teacher_id);
  v_limits := case when v_ent is null then null
                   else v_ent -> 'limits' end;

  -- العدّادات المخزّنة للشهر الحالي — استعلام واحد على المفتاح الأساسي.
  select
    max(value) filter (where counter_key = 'students_active'),
    max(value) filter (where counter_key = 'messages_month'),
    max(value) filter (where counter_key = 'storage_bytes'),
    max(value) filter (where counter_key = 'team_members'),
    max(value) filter (where counter_key = 'ai_messages_month')
  into v_students, v_messages, v_storage_bytes, v_team, v_ai
  from public.usage_counters
  where teacher_id = p_teacher_id and period_month = v_period;

  -- رجوع حي لكل مفتاح غائب صفّه (شهر جديد قبل أول كتابة/مصالحة) —
  -- نفس حسابات 0062 حرفياً، فلا قيمة صفرية كاذبة أبداً.
  if v_students is null then
    select count(*) into v_students
      from public.students
     where teacher_id = p_teacher_id and paused = false;
  end if;

  if v_messages is null then
    select count(*) into v_messages
      from public.whatsapp_message_log
     where teacher_id = p_teacher_id
       and created_at >= v_period;
  end if;

  if v_storage_bytes is null then
    select coalesce(sum((metadata ->> 'size')::bigint), 0)
      into v_storage_bytes
      from storage.objects
     where bucket_id = 'payment-proofs'
       and name like p_teacher_id::text || '/%';
  end if;
  v_storage_mb := ceil(v_storage_bytes::numeric / 1048576)::integer;

  if v_team is null then
    select count(*) into v_team
      from public.teacher_members
     where teacher_id = p_teacher_id;
  end if;

  if v_ai is null then
    select count(*) into v_ai
      from public.assistant_runs
     where teacher_id = p_teacher_id
       and created_at >= v_period;
  end if;

  for v_key in
    select unnest(array['max_students', 'max_messages_month',
                         'max_storage_mb', 'max_team_members',
                         'max_ai_messages_month'])
  loop
    -- حد jsonb: عدد صحيح ≥ 0، أو JSON null / غائب = بلا حد.
    v_limit := case
      when v_limits is null then null
      when (v_limits -> v_key) is null then null
      when jsonb_typeof(v_limits -> v_key) <> 'number' then null
      else floor((v_limits ->> v_key)::numeric)::integer
    end;
    v_used := case v_key
      when 'max_students' then v_students
      when 'max_messages_month' then v_messages
      when 'max_storage_mb' then v_storage_mb
      when 'max_team_members' then v_team
      else v_ai
    end;
    v_out := jsonb_set(
      v_out,
      array[v_key],
      jsonb_build_object(
        'limit', v_limit,
        'used', v_used,
        'remaining', case when v_limit is null then null
                          else greatest(v_limit - v_used, 0) end,
        'at_limit', case when v_limit is null then false
                          else v_used >= v_limit end
      )
    );
  end loop;

  return jsonb_build_object(
    'teacher_id', p_teacher_id,
    'period_month', v_period,
    'students', v_out -> 'max_students',
    'messages_month', v_out -> 'max_messages_month',
    'storage_mb', v_out -> 'max_storage_mb',
    'team_members', v_out -> 'max_team_members',
    'ai_messages_month', v_out -> 'max_ai_messages_month'
  );
end $$;

revoke execute on function public.usage_summary(uuid) from public, anon;
grant execute on function public.usage_summary(uuid) to authenticated;

commit;

-- ---------------------------------------------------------------------------
-- 8) الجدولة الليلية — باسم ثابت (إعادة التطبيق تحديث لا تكرار، نمط 0015)
-- ---------------------------------------------------------------------------
begin;

select cron.schedule(
  'usage-counters-reconcile-nightly',
  '15 2 * * *',
  $$select public.reconcile_usage_counters()$$
);

commit;

-- ============================================================================
-- نهاية 0094 — جدول موسّع: usage_counters (قيد مفاتيح خماسي + value
-- ‏bigint) | دوال جديدة: usage_counter_refresh / sync_usage_counter_students
-- / sync_usage_counter_team / sync_usage_counter_storage /
-- ‏bump_usage_counter_ai / reconcile_usage_counters | دالة معاد تعريفها:
-- ‏usage_summary (نفس التوقيع والمخرجات — مصدر القيم عدّادات مخزّنة) |
-- تريجرات: students_usage_counter_trg / teacher_members_usage_counter_trg
-- / storage_objects_usage_counter_trg / assistant_runs_count_trg |
-- جدولة: usage-counters-reconcile-nightly ‏(02:15 يومياً).
-- ترتيب التطبيق بعد 0062 و0093.
-- ============================================================================
