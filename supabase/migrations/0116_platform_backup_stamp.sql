-- ===========================================================================
-- 0116 — ختم آخر نسخة ليلية ناجحة: دالة الكتابة الوحيدة لمفتاح
-- ‏platform_settings.last_backup_at (بند الجرد ⚠️ 2026-12-02 — PR #8)
--
-- المشكلة: قسم «حالة النظام» (3A-933) يقرأ مفتاح last_backup_at من
-- ‏platform_settings (مهاجرة 0057) ويعرض «لسه مش مفعّلة» عند غيابه —
-- والقراءة كاملة ومختبَرة من يومها، لكن لم توجد أي وسيلة كتابة
-- موثّقة للمفتاح إطلاقاً: لا دالة، ولا سكربت، ولا خطوة نسخ ليلية
-- داخل هذا المشروع تكتب فيه (النسخ الليلي القائم خارج المشروع —
-- ‏os_backup.sh في ops-system — يخص جداول اوس pgos_ حصراً، وآلية
-- نسخ مستر نفسها تُبنى مع إعداد البرودكشن كما هو موثّق في
-- ‏PLATFORM-ADMIN-SYSTEM-STATUS.md). فبقي الصف نائماً للأبد حتى
-- يكتب أحدهم SQL يدوياً بلا عقد.
--
-- الحل (أصغر ربط صادق): دالة كتابة واحدة بعقد ثابت —
-- ‏platform_set_backup_stamp(p_at) تكتب لحظة نجاح النسخة (أو
-- ‏now() عند غياب الوسيط) كنص jsonb ‏ISO 8601 UTC في نفس المفتاح
-- الذي يقرأه القسم، وترجع اللحظة المكتوبة فعلياً.
--
-- بوابة التنفيذ هي الحارس (نمط 0026 للدوال الداخلية): التنفيذ
-- ‏service_role وحده — مسحوب من public وanon وauthenticated
-- صراحةً. لا جلسة مدرس ولا جلسة أدمن منصة تقدر تختم نسخة لم
-- تحدث: الختم فعل آلية النسخ (كرون/سكربت بمفتاح الخدمة) حصراً،
-- ولهذا لا حارس auth.uid()/is_platform_admin() داخل الجسم —
-- ‏auth.uid() غائب شرعياً عند المستدعي الشرعي الوحيد.
--
-- ضمانة رتابة: الختم لا يرجع للخلف أبداً — لو وُجدت قيمة صالحة
-- أحدث من الوسيط (تشغيل متأخر/مكرر لنسخة قديمة) تبقى القيمة
-- الأحدث وتُرجَع، فلا يكذب القسم بلحظة أقدم من الحقيقة.
--
-- لا جداول جديدة ولا أعمدة: التخزين قائم من 0057 (key/value)،
-- و‏updated_by يبقى null عمداً — كتابة خدمة لا مستخدم (الصف نفسه
-- بسطر updated_at هو سجل الكتابة).
-- ===========================================================================

begin;

create or replace function public.platform_set_backup_stamp(
  p_at timestamptz default null
)
returns timestamptz
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_candidate timestamptz := coalesce(p_at, now());
  v_existing  timestamptz;
  v_raw       text;
begin
  -- القيمة القائمة (إن صلحت لحظة) — للمقارنة الرتيبة فقط؛ قيمة
  -- مشوّهة تُعامَل كغياب وتُستبدَل (القسم نفسه يتجاهلها أصلاً).
  select value #>> '{}' into v_raw
    from public.platform_settings
   where key = 'last_backup_at';

  if v_raw is not null then
    begin
      v_existing := v_raw::timestamptz;
    exception when others then
      v_existing := null;
    end;
  end if;

  if v_existing is not null and v_existing >= v_candidate then
    return v_existing;
  end if;

  -- نفس عقد القراءة الموثّق: نص jsonb بلحظة ISO 8601 UTC.
  insert into public.platform_settings (key, value, updated_by)
  values ('last_backup_at', to_jsonb(v_candidate), null)
  on conflict (key) do update
     set value = excluded.value,
         updated_by = excluded.updated_by,
         updated_at = now();

  return v_candidate;
end $$;

comment on function public.platform_set_backup_stamp(timestamptz) is
  'ختم آخر نسخة ليلية ناجحة في platform_settings.last_backup_at (نص jsonb ISO UTC) — كتابة آلية النسخ حصراً: التنفيذ service_role وحده (0116). الختم رتيب: لا يرجع بلحظة أقدم من القائمة.';

-- بوابة التنفيذ هي الحارس: service_role وحده — لا public ولا
-- ‏anon ولا authenticated (جلسة أدمن المنصة نفسها لا تختم).
revoke all on function public.platform_set_backup_stamp(timestamptz) from public;
revoke execute on function public.platform_set_backup_stamp(timestamptz) from anon, authenticated;
grant execute on function public.platform_set_backup_stamp(timestamptz) to service_role;

commit;

-- ===========================================================================
-- نهاية 0116 — بلا جداول/أعمدة جديدة | دالة واحدة:
-- ‏platform_set_backup_stamp (service_role فقط).
-- خطوة الكرون (بعد تطبيق المهاجرة وبناء آلية النسخ): عند نجاح كل
-- نسخة تستدعي الآلية الدالة بمفتاح الخدمة، مثال PostgREST:
-- ‏POST /rest/v1/rpc/platform_set_backup_stamp بجسم {} (أو
-- ‏{"p_at": "<لحظة نجاح النسخة ISO>"}) — أو SQL مباشر:
-- ‏select public.platform_set_backup_stamp();
-- ⚠️ غير مطبّقة على أي بيئة بهذه الدفعة — التطبيق عند بوابة
-- التجميد عبر run_migration.py ‏statement-by-statement.
-- ===========================================================================
