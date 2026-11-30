-- ============================================================================
-- 0098 — قياسات أداء الويب الحية (Web Vitals) — P-21 من خطة الأداء:
-- التدقيق وجد صفر قياس أداء تشغيلياً (لا RUM ولا Web Vitals) — بطء
-- المدرسين الحقيقيين كان يُكتشف بالشكوى لا بالبيانات. هذا الـPR يضيف
-- قناة قياس داخلية بنفس فلسفة 0053 (سجل الأخطاء) حرفياً:
--
-- • الجدول `web_vitals`: قياس واحد لكل (جلسة صفحة × مقياس) — المقياس
--   من مجموعة مغلقة (LCP/CLS/INP/FCP/TTFB)، القيمة double (مللي ثانية
--   أو وحدة CLS)، التقييم من مجموعة مغلقة، المسار pathname فقط.
--   **لا بيانات حساسة بالتصميم**: لا مدخلات ولا هوية جهاز — سياق
--   المدرس اختياري وبقاعدة عدم الانتحال نفسها في 0053.
-- • الاستقبال عبر RPC ‏security definer وحده (`report_web_vital`)
--   بتحقق صارم وقصّ قسري — يعمل قبل تسجيل الدخول أيضاً (قياسات شاشة
--   الدخول جزء من الصورة)، والمُرسِل العميل صامت عند غياب الجدول
--   (مصير موثق في src/lib/webVitals.ts كما في errorReporter).
-- • القراءة للمالك فقط على صفوف حسابه (نفس سياسة error_reports)؛
--   الصفوف بلا سياق لا يقرأها أي عميل — تحليل المنصة من القاعدة.
-- • حذف الحساب: 0075 حوّل delete_my_teacher_account لحذف ناعم بلا
--   قائمة كنس للأبناء (متحقق من تعريفها الحي) فلا تحديث لها هنا؛
--   وFK بـ on delete cascade يغطي أي تطهير صلب لاحق (نمط 0053).
--
-- ⛔ قاعدة تجميد الفيز: تُراجع وتُدمج في الكود؛ التطبيق على الإنتاج
-- عند بوابة التجميد. على الديمو تُطبَّق الآن للتحقق الحي.
-- ============================================================================

create table public.web_vitals (
  id               uuid primary key default gen_random_uuid(),
  teacher_id       uuid references public.teachers (id) on delete cascade,
  reporter_user_id uuid references auth.users (id) on delete set null,
  metric           text not null check (metric in ('LCP', 'CLS', 'INP', 'FCP', 'TTFB')),
  value            double precision not null check (value >= 0 and value <= 600000),
  rating           text not null check (rating in ('good', 'needs-improvement', 'poor')),
  route            text check (route is null or char_length(route) <= 300),
  app_version      text check (app_version is null or char_length(app_version) <= 40),
  created_at       timestamptz not null default now()
);
create index web_vitals_teacher_created_idx
  on public.web_vitals (teacher_id, created_at desc);
create index web_vitals_metric_created_idx
  on public.web_vitals (metric, created_at desc);

alter table public.web_vitals enable row level security;

create policy web_vitals_owner_select on public.web_vitals
  for select using (public.is_teacher_owner(teacher_id));

revoke all on public.web_vitals from public, anon, authenticated;
grant select on public.web_vitals to authenticated;
grant all on public.web_vitals to service_role;

create or replace function public.report_web_vital(
  p_teacher_id uuid,
  p_metric text,
  p_value double precision,
  p_rating text,
  p_route text,
  p_app_version text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_uid uuid := auth.uid();
  v_row public.web_vitals;
begin
  if p_metric is null or p_metric not in ('LCP', 'CLS', 'INP', 'FCP', 'TTFB') then
    raise exception 'invalid metric';
  end if;
  if p_rating is null or p_rating not in ('good', 'needs-improvement', 'poor') then
    raise exception 'invalid rating';
  end if;
  if p_value is null or p_value < 0 or p_value > 600000 then
    raise exception 'invalid value';
  end if;
  -- سياق المدرس لا يُنتحل — قاعدة 0053 حرفياً.
  if p_teacher_id is not null and v_uid is not null and not (
    public.is_teacher_owner(p_teacher_id)
    or exists (
      select 1 from public.teacher_members m
      where m.teacher_id = p_teacher_id
        and m.user_id = v_uid
        and m.status = 'active')
  ) then
    raise exception 'teacher context does not belong to the reporter';
  end if;
  if p_teacher_id is not null and v_uid is null then
    raise exception 'anonymous reports carry no teacher context';
  end if;

  insert into public.web_vitals
    (teacher_id, reporter_user_id, metric, value, rating, route, app_version)
  values (
    p_teacher_id,
    v_uid,
    p_metric,
    p_value,
    p_rating,
    left(p_route, 300),
    left(p_app_version, 40)
  )
  returning * into v_row;

  return jsonb_build_object('id', v_row.id, 'created_at', v_row.created_at);
end $$;

-- دالة استقبال بطبيعتها: تعمل أيضاً قبل تسجيل الدخول — حارسها التحقق
-- أعلاه لا الهوية (نمط report_client_error).
revoke execute on function public.report_web_vital(uuid, text, double precision, text, text, text)
  from public;
grant execute on function public.report_web_vital(uuid, text, double precision, text, text, text)
  to anon, authenticated;
