-- 0130: إصلاح F1 — بذرة باقتي free/center ما نزلتش أبدًا على الديمو.
-- الجذر (متحقق حي 2026-12-05): plans_slug_check من 0058 بيقصر الـslug
-- على (trial/basic/pro/pilot)، فزرع 0090 كان بيخبط في القيد ويموت —
-- دوال 0090 نزلت والبذرة لا، و0112 عدّت على صفوف مش موجودة (no-op).
-- الإصلاح بيخلي حالة القاعدة مطابقة لتشغيل المهاجرات بالترتيب:
-- (1) توسيع القيد بـfree/center (2) زرع 0090 حرفيًا (3) مصفوفة
-- ميزات 0112 للباقتين حرفيًا. كل خطوة آمنة التكرار.

alter table public.plans drop constraint plans_slug_check;
alter table public.plans add constraint plans_slug_check
  check (slug in ('trial', 'basic', 'pro', 'pilot', 'free', 'center'));

insert into public.plans (slug, name, limits, is_pilot, sort_order) values
  ('free', 'مجاني',
    '{"max_students": 50, "max_messages_month": 500, "max_storage_mb": 500, "max_team_members": 1, "max_ai_messages_month": 100}'::jsonb,
    false, 0),
  ('center', 'سنتر',
    '{"max_students": 1000, "max_messages_month": 10000, "max_storage_mb": 10240, "max_team_members": 10, "max_ai_messages_month": 5000}'::jsonb,
    false, 5)
on conflict (slug) do nothing;

update public.plans
   set features = coalesce(features, '{}'::jsonb) ||
     '{"personal_page": "plan_locked", "booking_page": "plan_locked",
       "analytics": "plan_locked", "at_risk": "plan_locked",
       "export": "plan_locked", "multi_centre": "plan_locked"}'::jsonb
 where slug = 'free';

update public.plans
   set features = coalesce(features, '{}'::jsonb) ||
     '{"personal_page": "working", "booking_page": "working",
       "analytics": "working", "at_risk": "working",
       "export": "working", "multi_centre": "working"}'::jsonb
 where slug = 'center';
