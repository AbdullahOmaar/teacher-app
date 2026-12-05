-- ===========================================================================
-- 0122 — حساب الطالب/ولي الأمر الموحّد (خطة UNIFIED-STUDENT-ACCOUNT
-- 2026-12-01 — قرار المالك 16:43 + تصحيحه 16:44 + توضيحه 18:16؛
-- PR-أ: قاعدة البيانات فقط، والعميل في PR-ب).
--
-- الفكرة: فوق حسابات البوابة القائمة لكل مدرس (0040–0044/0056/0099)
-- تُبنى «هوية» واحدة للشخص عبر كل سناتره: دخول واحد (يوزرنيم **أو**
-- موبايل + كلمة سر — معرّف واحد يقبل الشكلين) وصفحة واحدة بكل سنتر
-- قسماً. لا كسر لأي حساب قائم: الدخول القديم ومنتقي 0099 يبقيان كما
-- هما حرفياً، والوضع المزدوج انتقالي — العميل يجرّب v2 أولاً ويرجع
-- للقديم لمن لم يدّعِ بعد.
--
-- ما تبنيه هذه الهجرة:
-- 1) portal_identities: الهوية العالمية — يوزرنيم فريد عالمياً
--    (lowercase بصيغة مقيدة بقيد CHECK — يُضبط من صاحبه عند أول
--    ادعاء، فيبقى NULL حتى ذلك)، وهاتف مُطبَّع (portal_norm_phone بعد
--    تحويل الأرقام العربية-الهندية لحروف لاتينية) فريد **لكل دور**
--    (نفس الرقم قد يكون هاتف ولي أمر وهاتف طالب في عائلة واحدة —
--    فالفرادة على (role, phone) لا على الهاتف وحده)، وكلمة سر bcrypt
--    بنفس تخزين portal_accounts، وعدّاد فشل + قفل بنفس سياسة 0043
--    (8 محاولات ← قفل 15 دقيقة).
-- 2) portal_identity_links: ربط الهوية بسجلّاتها — كل سجل (طالب عند
--    مدرس / ولي أمر عند مدرس) يرتبط بهوية واحدة فقط (فرادة على
--    student_id وعلى guardian_id)، والهوية الواحدة لها سجلّات عند
--    مدرسين كثيرين.
-- 3) ترحيل تلقائي آمن: حسابات البوابة النشطة التي تتشارك **نفس**
--    الهاتف المُطبَّع و**نفس بصمة كلمة السر** (password_hash نفسه)
--    ونفس الدور تُجمَّع في هوية واحدة بروابطها. ملاحظة صدق موثقة:
--    bcrypt يُملّح كل كلمة سر على حدة، فكلمتا سر متطابقتان عند
--    سنترين لهما بصمتان مختلفتان عادةً — التجميع التلقائي يلتقط من
--    تتطابق بصمته فعلاً (حسابات منسوخة/مبذورة بنفس الهاش)، وكل من
--    عداه يتوحّد عبر الادعاء بالتحقق الحي من الاعتماد (crypt) —
--    لا دمج صامتاً عبر كلمات سر مختلفة أبداً. التجميع حتمي (ترتيب
--    ثابت بأقدم حساب) وآمن عند إعادة التشغيل (يُتخطى كل سجل مرتبط
--    أصلاً وكل مجموعة لها هوية قائمة بنفس البصمة).
-- 4) portal_sessions تُوسَّع بـ identity_id (nullable — انتقالي):
--    الجلسة إما حسابية قديمة (account_id + teacher_id) أو هوياتية
--    (identity_id وحده) — قيد شكل يفرض أحد النمطين تماماً، والصفوف
--    القائمة كلها من النمط الأول فلا تتأثر.
-- 5) portal_login_v2: دخول الهوية — المعرّف يوزرنيم أو موبايل
--    (تطبيع على الجانبين + أرقام عربية-هندية)، حلّ هوية واحدة
--    بالتحقق bcrypt، قفل وعدّاد بسياسة 0043 (الفشل يعود ككائن خطأ
--    بعد حفظ العدّاد — درس 0043)، وجلسة على مستوى الهوية.
-- 6) الادعاء/الربط: portal_identity_claim_centre — جلسة بوابة قائمة
--    (قديمة أو هوياتية) تدّعي حساب سنتر آخر بتقديم اعتماده مرة
--    واحدة (نفس مطابقة 0099 الحية + تحقق crypt)، وتعدّد المطابقات
--    بنفس الاعتماد يرجع منتقياً بنفس عقد 0099، وأول ادعاء يتيح
--    ضبط اليوزرنيم العالمي (portal_identity_set_username للضبط
--    المستقل أيضاً). حساب مرتبط بهوية أخرى يُرفض بخطأ الاعتماد
--    العام نفسه — لا دمج هويات في هذا الـPR ولا تسريب وجود.
-- 7) portal_identity_overview: الحمولة الموحدة — للطالب: كل سنتر
--    قسماً بحمولة student_portal_build_overview نفسها؛ ولولي الأمر:
--    أولاده × مدرسيهم بحمولة portal_build_overview نفسها. العزل
--    بالبناء: لا تُقرأ إلا روابط الهوية صاحبة الجلسة.
--
-- الأمان: كل دالة security definer بـ search_path مثبّت وحارس صريح
-- يعمل عند غياب auth.uid() (صفحات عامة بـ anon key). التوكنات
-- تُخزن SHA-256 فقط (نمط 0040). الدوال الداخلية مسحوبة من الجميع.
-- RLS: الروابط بسياسة مالك عبر is_teacher_owner(teacher_id) كنموذج
-- portal_accounts؛ أما portal_identities فلا مالك مدرس لها (هوية
-- عالمية) — RLS مفعّلة **بلا أي سياسة عميل**: مخزن اعتماد عالمي لا
-- يُلمس إلا داخل الدوال المعرّفة هنا، تماماً كما لا يخرج
-- password_hash من دوال 0041 أبداً.
--
-- ⚠️ هجرة كود فقط — لا تُطبَّق على الإنتاج بقاعدة تجميد الفيز؛
-- التطبيق عند بوابة تجميد فيز 2 + QA. (حتى تطبيقها يبقى الدخول
-- الحالي بمنتقي 0099 هو السلوك الحي.)
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1) جدول الهويات
-- ---------------------------------------------------------------------------
create table public.portal_identities (
  id              uuid primary key default gen_random_uuid(),
  username        text unique,
  phone           text,
  password_hash   text not null,
  display_name    text not null default '',
  role            text not null check (role in ('student', 'guardian')),
  failed_attempts int not null default 0,
  locked_until    timestamptz,
  last_login_at   timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  -- اليوزرنيم العالمي: lowercase، يبدأ بحرف (فلا يلتبس أبداً برقم
  -- هاتف في معرّف الدخول)، 3–30 حرفاً من الحروف والأرقام و _ و .
  constraint portal_identities_username_shape check (
    username is null or username ~ '^[a-z][a-z0-9_.]{2,29}$'
  )
);

-- فرادة الهاتف لكل دور على حدة (رقم عائلي واحد قد يخدم الدورين)
create unique index portal_identities_role_phone_uidx
  on public.portal_identities (role, phone)
  where phone is not null;

create index portal_identities_phone_idx
  on public.portal_identities (phone);

alter table public.portal_identities enable row level security;

-- لا سياسات عميل عمداً (انظر الترويسة): الوصول حصراً عبر دوال
-- security definer في هذه الهجرة.

-- ---------------------------------------------------------------------------
-- 2) جدول الروابط: سجل عند مدرس ↔ هوية واحدة
-- ---------------------------------------------------------------------------
create table public.portal_identity_links (
  id          uuid primary key default gen_random_uuid(),
  identity_id uuid not null references public.portal_identities (id) on delete cascade,
  teacher_id  uuid not null references public.teachers (id) on delete cascade,
  student_id  uuid references public.students (id) on delete cascade,
  guardian_id uuid references public.guardians (id) on delete cascade,
  created_at  timestamptz not null default now(),
  constraint portal_identity_links_shape check (
    (student_id is not null and guardian_id is null)
    or (student_id is null and guardian_id is not null)
  ),
  -- السجل الواحد عند مدرس يرتبط بهوية واحدة فقط أبداً
  unique (student_id),
  unique (guardian_id),
  -- والهوية لا تربط السجل نفسه مرتين
  unique (identity_id, student_id),
  unique (identity_id, guardian_id)
);

create index portal_identity_links_identity_idx
  on public.portal_identity_links (identity_id);
create index portal_identity_links_teacher_idx
  on public.portal_identity_links (teacher_id);

alter table public.portal_identity_links enable row level security;

create policy portal_identity_links_owner_all on public.portal_identity_links
  for all
  using (public.is_teacher_owner(teacher_id))
  with check (public.is_teacher_owner(teacher_id));

-- ---------------------------------------------------------------------------
-- 3) توسيع جلسات البوابة بـ identity_id (انتقالي)
-- ---------------------------------------------------------------------------
alter table public.portal_sessions
  add column identity_id uuid
    references public.portal_identities (id) on delete cascade;

create index portal_sessions_identity_idx
  on public.portal_sessions (identity_id);

-- الجلسة حسابية قديمة أو هوياتية — أحد النمطين تماماً
alter table public.portal_sessions
  alter column account_id drop not null,
  alter column teacher_id drop not null,
  add constraint portal_sessions_shape check (
    (identity_id is null and account_id is not null and teacher_id is not null)
    or (identity_id is not null and account_id is null and teacher_id is null)
  );

-- ---------------------------------------------------------------------------
-- داخلي: تحويل الأرقام العربية-الهندية (U+0660–U+0669) والممتدة
-- (U+06F0–U+06F9) إلى لاتينية — مرآة toLatinDigits في قاعدة الويب.
-- portal_norm_phone وحدها لا تكفي: تعبيرها \D يحذف هذه الأرقام
-- أصلاً فتضيع من الرقم بدل تحويلها.
-- ---------------------------------------------------------------------------
create or replace function public.portal_digits_latin(p_text text)
returns text
language plpgsql
immutable
set search_path = public
as $$
begin
  return translate(
    coalesce(p_text, ''),
    '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹',
    '01234567890123456789'
  );
end $$;

revoke execute on function public.portal_digits_latin(text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- داخلي: تطبيع هاتف بمعايير الهوية — تحويل الأرقام أولاً ثم
-- portal_norm_phone نفسها (البادئة الدولية المصرية للصيغة المحلية).
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_phone(p_text text)
returns text
language plpgsql
immutable
set search_path = public
as $$
begin
  return public.portal_norm_phone(public.portal_digits_latin(p_text));
end $$;

revoke execute on function public.portal_identity_phone(text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4) الترحيل التلقائي الآمن: تجميع الحسابات النشطة المتشاركة في
-- (الدور + الهاتف المُطبَّع + بصمة كلمة السر نفسها) في هوية واحدة.
-- حتمي: ترتيب المجموعات ثابت (أقدم حساب أولاً)؛ وعند تشارك أكثر من
-- مجموعة في (دور + هاتف) ببصمات مختلفة تأخذ الأولى الهاتفَ وتبقى
-- الأخريات بهاتف NULL (لا دمج — توحّدهن الادعاءات لاحقاً). آمن عند
-- إعادة التشغيل: يُستبعد كل حساب مرتبط أصلاً وكل مجموعة قائمة
-- بهويتها بنفس البصمة.
-- ---------------------------------------------------------------------------
-- التجميع يعيش داخل دالة داخلية مسحوبة من كل العملاء لسببين: (١)
-- الهجرة تناديها مرة واحدة هنا كأي ترحيل بيانات، و(٢) قسم authz
-- الحي (0122) يقدر يعيد نداءها على فيكستشراته فيثبت الحتمية وعدم
-- التكرار بفحوص حقيقية بدل ادعاء موثّق. تعود بعدد الروابط المنشأة.
create or replace function public.portal_identity_group_existing()
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_links int;
begin
  with src as (
    select
      a.id as account_id,
      a.teacher_id,
      a.role,
      a.student_id,
      a.guardian_id,
      a.password_hash,
      a.created_at,
      case
        when a.role = 'guardian' then public.portal_identity_phone(g.phone)
        else public.portal_identity_phone(s.phone)
      end as phone,
      case
        when a.role = 'guardian' then coalesce(g.display_name, '')
        else coalesce(s.name, '')
      end as display_name
    from public.portal_accounts a
    left join public.guardians g on g.id = a.guardian_id
    left join public.students s on s.id = a.student_id
    where a.is_active
      and not exists (
        select 1 from public.portal_identity_links l
        where (a.student_id is not null and l.student_id = a.student_id)
           or (a.guardian_id is not null and l.guardian_id = a.guardian_id)
      )
  ),
  grp as (
    select
      role,
      phone,
      password_hash,
      min(created_at) as first_at,
      (array_agg(display_name order by (display_name = ''), created_at))[1]
        as display_name,
      md5(role || '|' || phone || '|' || password_hash) as grp_key
    from src
    where phone is not null and length(phone) >= 10
      and not exists (
        select 1 from public.portal_identities i
        where i.role = src.role
          and i.phone = src.phone
          and i.password_hash = src.password_hash
      )
    group by role, phone, password_hash
  ),
  ranked as (
    select
      grp.*,
      row_number() over (
        partition by role, phone order by first_at, grp_key
      ) as rn,
      gen_random_uuid() as new_id
    from grp
  ),
  new_identities as (
    insert into public.portal_identities (
      id, username, phone, password_hash, display_name, role
    )
    select
      new_id,
      null,
      case when rn = 1 then phone else null end,
      password_hash,
      display_name,
      role
    from ranked
    returning id
  )
  insert into public.portal_identity_links (
    identity_id, teacher_id, student_id, guardian_id
  )
  select r.new_id, s.teacher_id, s.student_id, s.guardian_id
  from src s
  join ranked r
    on r.grp_key = md5(s.role || '|' || s.phone || '|' || s.password_hash)
  where s.phone is not null and length(s.phone) >= 10;

  get diagnostics v_links = row_count;
  return v_links;
end $$;

revoke execute on function public.portal_identity_group_existing()
  from public, anon, authenticated;

-- تشغيل التجميع مرة واحدة وقت الهجرة نفسها على الحسابات القائمة
select public.portal_identity_group_existing();

-- ---------------------------------------------------------------------------
-- داخلي: فتح جلسة هوية وبناء حمولة الدخول (مرآة portal_issue_session
-- على مستوى الهوية: توكن خام 32 بايت يُعاد مرة واحدة ويُخزن SHA-256
-- فقط، بصلاحية 90 يوماً). ملخص السناتر من الروابط مباشرة.
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_issue_session(
  p_identity_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  ident public.portal_identities;
  v_raw text;
  v_centres jsonb;
begin
  select * into ident from public.portal_identities where id = p_identity_id;
  if not found then
    raise exception 'identity not found';
  end if;

  v_raw := translate(encode(gen_random_bytes(32), 'base64'), '+/=', '-_');
  insert into public.portal_sessions (
    identity_id, token_hash, expires_at
  ) values (
    ident.id,
    encode(digest(v_raw, 'sha256'), 'hex'),
    now() + interval '90 days'
  );

  if ident.role = 'student' then
    select coalesce(jsonb_agg(jsonb_build_object(
      'teacher_id', l.teacher_id,
      'teacher_name', t.display_name,
      'student_id', l.student_id,
      'student_name', s.name
    ) order by t.display_name), '[]'::jsonb)
    into v_centres
    from public.portal_identity_links l
    join public.teachers t on t.id = l.teacher_id
    join public.students s on s.id = l.student_id
    where l.identity_id = ident.id and l.student_id is not null;
  else
    select coalesce(jsonb_agg(jsonb_build_object(
      'teacher_id', l.teacher_id,
      'teacher_name', t.display_name,
      'guardian_id', l.guardian_id,
      'students', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', cs.id, 'name', cs.name, 'code', cs.public_code
        ) order by cs.name), '[]'::jsonb)
        from public.guardian_students gs
        join public.students cs on cs.id = gs.student_id
        where gs.guardian_id = l.guardian_id
      )
    ) order by t.display_name), '[]'::jsonb)
    into v_centres
    from public.portal_identity_links l
    join public.teachers t on t.id = l.teacher_id
    where l.identity_id = ident.id and l.guardian_id is not null;
  end if;

  return jsonb_build_object(
    'session_token', v_raw,
    'identity_id', ident.id,
    'role', ident.role,
    'username', ident.username,
    'display_name', ident.display_name,
    'phone', ident.phone,
    'centres', coalesce(v_centres, '[]'::jsonb)
  );
end $$;

revoke execute on function public.portal_identity_issue_session(uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- داخلي: هوية حساب بوابة قائم — القائمة عبر رابطه إن وُجد، وإلا
-- تُبنى من الحساب نفسه (هاتفه/اسمه/بصمته/دوره) ويُربط. تُستخدم عند
-- أول ادعاء من جلسة قديمة. إن سبقته هوية أخرى بنفس (الدور + الهاتف)
-- وببصمة مختلفة فلا دمج صامتاً: تُبنى الهوية الجديدة بلا هاتف
-- (تسجيل دخولها باليوزرنيم الذي يضبطه صاحبها أو بجلسات الادعاء).
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_ensure_for_account(
  p_account_id uuid
)
returns public.portal_identities
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  acct public.portal_accounts;
  ident public.portal_identities;
  v_phone text;
  v_name text;
begin
  select * into acct from public.portal_accounts where id = p_account_id;
  if not found then
    raise exception 'account not found';
  end if;

  select i.* into ident
  from public.portal_identities i
  join public.portal_identity_links l on l.identity_id = i.id
  where (acct.student_id is not null and l.student_id = acct.student_id)
     or (acct.guardian_id is not null and l.guardian_id = acct.guardian_id);
  if found then
    return ident;
  end if;

  if acct.role = 'guardian' then
    select public.portal_identity_phone(g.phone), g.display_name
    into v_phone, v_name
    from public.guardians g where g.id = acct.guardian_id;
  else
    select public.portal_identity_phone(s.phone), s.name
    into v_phone, v_name
    from public.students s where s.id = acct.student_id;
  end if;
  if v_phone is not null and length(v_phone) < 10 then
    v_phone := null;
  end if;

  begin
    insert into public.portal_identities (
      phone, password_hash, display_name, role
    ) values (
      v_phone, acct.password_hash, coalesce(v_name, ''), acct.role
    )
    returning * into ident;
  exception when unique_violation then
    insert into public.portal_identities (
      phone, password_hash, display_name, role
    ) values (
      null, acct.password_hash, coalesce(v_name, ''), acct.role
    )
    returning * into ident;
  end;

  insert into public.portal_identity_links (
    identity_id, teacher_id, student_id, guardian_id
  ) values (
    ident.id, acct.teacher_id, acct.student_id, acct.guardian_id
  );

  return ident;
end $$;

revoke execute on function public.portal_identity_ensure_for_account(uuid)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- داخلي: الهوية خلف أي جلسة بوابة صالحة — جلسة هوياتية مباشرة، أو
-- جلسة حساب قديم مرتبط أصلاً (قراءة فقط: لا بناء هنا — البناء في
-- مسار الادعاء وحده). أي فشل = خطأ التوكن العام نفسه.
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_from_session(
  p_session_token text
)
returns public.portal_identities
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  sess public.portal_sessions;
  acct public.portal_accounts;
  ident public.portal_identities;
begin
  select * into sess
  from public.portal_sessions
  where token_hash = encode(digest(p_session_token, 'sha256'), 'hex')
    and revoked_at is null
    and expires_at > now();

  if not found then
    raise exception 'invalid or expired token';
  end if;

  update public.portal_sessions set last_used_at = now() where id = sess.id;

  if sess.identity_id is not null then
    select * into ident from public.portal_identities
    where id = sess.identity_id;
    if not found then
      raise exception 'invalid or expired token';
    end if;
    return ident;
  end if;

  select * into acct from public.portal_accounts where id = sess.account_id;
  if not found or not acct.is_active then
    raise exception 'invalid or expired token';
  end if;

  select i.* into ident
  from public.portal_identities i
  join public.portal_identity_links l on l.identity_id = i.id
  where (acct.student_id is not null and l.student_id = acct.student_id)
     or (acct.guardian_id is not null and l.guardian_id = acct.guardian_id);
  if not found then
    raise exception 'invalid or expired token';
  end if;

  return ident;
end $$;

revoke execute on function public.portal_identity_from_session(text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- داخلي: ضبط يوزرنيم الهوية العالمي (ضبط لمرة واحدة عند أول ادعاء).
-- يعود {username} أو كائن خطأ مصمماً: صيغة فاسدة / محجوز / مضبوط
-- سلفاً بقيمة أخرى. التطابق مع القيمة الحالية نجاح صامت (لا إعادة).
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_apply_username(
  p_identity_id uuid,
  p_new_username text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_name text := lower(btrim(coalesce(p_new_username, '')));
  v_current text;
  v_rows int;
begin
  if v_name !~ '^[a-z][a-z0-9_.]{2,29}$' then
    return jsonb_build_object('error', 'invalid username');
  end if;

  select username into v_current
  from public.portal_identities where id = p_identity_id;
  if not found then
    return jsonb_build_object('error', 'identity not found');
  end if;

  if v_current is not null then
    if v_current = v_name then
      return jsonb_build_object('username', v_name);
    end if;
    return jsonb_build_object('error', 'username already set');
  end if;

  begin
    update public.portal_identities
    set username = v_name, updated_at = now()
    where id = p_identity_id and username is null;
    get diagnostics v_rows = row_count;
  exception when unique_violation then
    return jsonb_build_object('error', 'username taken');
  end;

  if v_rows = 0 then
    -- سباق ضبط متزامن: القيمة الحالية تحسم (تطابق = نجاح، غيره = مضبوط)
    select username into v_current
    from public.portal_identities where id = p_identity_id;
    if v_current = v_name then
      return jsonb_build_object('username', v_name);
    end if;
    return jsonb_build_object('error', 'username already set');
  end if;

  return jsonb_build_object('username', v_name);
end $$;

revoke execute on function public.portal_identity_apply_username(uuid, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- الدخول الموحّد — portal_login_v2: المعرّف يوزرنيم **أو** موبايل
-- (حقل واحد يقبل الشكلين — تصحيح المالك 16:44) + كلمة السر.
-- التطبيع على الجانبين: أرقام عربية-هندية ← لاتينية، والهاتف عبر
-- portal_norm_phone، واليوزرنيم lowercase. اليوزرنيم يبدأ بحرف دائماً
-- (قيد الجدول) فلا التباس بين المسارين أبداً.
-- القفل والعدّاد بسياسة 0043 حرفياً: 8 فشلات متراكمة ← قفل 15
-- دقيقة، والفشل يعود ككائن خطأ **بعد** حفظ تحديث العدّاد (لا رفع
-- يلغي المعاملة — درس 0043). تطابق أكثر من هوية بنفس الاعتماد
-- (هاتف عائلي واحد + نفس كلمة السر في الدورين) = خطأ «multiple
-- accounts match» التوجيهي المصمم كما قبل 0099 — لا اختيار صامت.
-- ---------------------------------------------------------------------------
create or replace function public.portal_login_v2(
  p_identifier text,
  p_password text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_phone text := public.portal_identity_phone(p_identifier);
  v_is_phone boolean := length(v_phone) >= 10;
  v_username text := lower(btrim(coalesce(p_identifier, '')));
  v_match public.portal_identities;
  v_match_count int := 0;
  cand public.portal_identities;
begin
  if p_password is null or length(p_password) = 0 then
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  for cand in
    select * from public.portal_identities
    where (v_is_phone and phone is not null and phone = v_phone)
       or (username is not null and username = v_username)
    limit 10
  loop
    if cand.locked_until is not null and cand.locked_until > now() then
      continue;
    end if;
    if crypt(p_password, cand.password_hash) = cand.password_hash then
      v_match := cand;
      v_match_count := v_match_count + 1;
    end if;
  end loop;

  if v_match_count = 0 then
    -- عدّاد فشل على الهويات المرشحة بالمعرّف (هاتف أو يوزرنيم) —
    -- التحديث يسبق الإرجاع ولا يتبعه أي رفع (إصلاح 0043).
    update public.portal_identities
    set failed_attempts = failed_attempts + 1,
        locked_until = case
          when failed_attempts + 1 >= 8 then now() + interval '15 minutes'
          else locked_until
        end,
        updated_at = now()
    where ((v_is_phone and phone is not null and phone = v_phone)
        or (username is not null and username = v_username))
      and (locked_until is null or locked_until <= now());
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  if v_match_count > 1 then
    return jsonb_build_object('error', 'multiple accounts match');
  end if;

  update public.portal_identities
  set failed_attempts = 0,
      locked_until = null,
      last_login_at = now(),
      updated_at = now()
  where id = v_match.id;

  return public.portal_identity_issue_session(v_match.id);
end $$;

grant execute on function public.portal_login_v2(text, text)
  to anon, authenticated;

-- ---------------------------------------------------------------------------
-- ضبط اليوزرنيم العالمي من جلسة بوابة قائمة (أول ادعاء): الجلسة
-- القديمة تُنشئ هويتها ضمناً (ensure) فيضبط صاحبها اسمه؛ والجلسة
-- الهوياتية تضبط هويتها مباشرة. الأخطاء مصممة من apply_username.
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_set_username(
  p_session_token text,
  p_new_username text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  sess public.portal_sessions;
  acct public.portal_accounts;
  v_identity public.portal_identities;
  v_result jsonb;
begin
  select * into sess
  from public.portal_sessions
  where token_hash = encode(digest(p_session_token, 'sha256'), 'hex')
    and revoked_at is null
    and expires_at > now();

  if not found then
    return jsonb_build_object('error', 'invalid or expired session');
  end if;

  if sess.identity_id is not null then
    select * into v_identity from public.portal_identities
    where id = sess.identity_id;
    if not found then
      return jsonb_build_object('error', 'invalid or expired session');
    end if;
  else
    select * into acct from public.portal_accounts where id = sess.account_id;
    if not found or not acct.is_active then
      return jsonb_build_object('error', 'invalid or expired session');
    end if;
    v_identity := public.portal_identity_ensure_for_account(acct.id);
  end if;

  v_result := public.portal_identity_apply_username(
    v_identity.id, p_new_username
  );
  if v_result ? 'error' then
    return v_result;
  end if;

  return jsonb_build_object(
    'identity_id', v_identity.id,
    'username', v_result ->> 'username'
  );
end $$;

grant execute on function public.portal_identity_set_username(text, text)
  to anon, authenticated;

-- ---------------------------------------------------------------------------
-- ادعاء/ربط سنتر آخر: جلسة بوابة قائمة (هوياتية أو قديمة — والقديمة
-- تُنشئ هويتها ضمناً) + تقديم اعتماد حساب السنتر المستهدف مرة واحدة
-- بنفس مطابقة portal_login الحية (اسم الدخول = الهاتف المُطبَّع أو
-- الكود، أو هاتف الطالب المسجل) وتحقق crypt خادمياً، وبنفس الدور
-- حصراً. تعدّد المطابقات المتحقق منها بنفس الاعتماد يرجع منتقياً
-- بعقد 0099 نفسه، والاختيار يُستكمل بتمرير p_target_account_id في
-- نداء ثانٍ بنفس الاعتماد (يُعاد التحقق منه كاملاً). فشل الاعتماد
-- يرفع عدّاد فشل الحسابات المرشحة كما في الدخول تماماً (لا باب
-- تخمين موازٍ بلا عدّاد). حساب مرتبط بهوية أخرى = خطأ الاعتماد
-- العام نفسه (لا دمج هويات ولا تسريب وجود). أول ادعاء يقبل ضبط
-- اليوزرنيم العالمي عبر p_new_username.
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_claim_centre(
  p_session_token text,
  p_target_identifier text,
  p_target_password text,
  p_new_username text default null,
  p_target_account_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  sess public.portal_sessions;
  acct public.portal_accounts;
  v_identity public.portal_identities;
  v_un jsonb;
  v_phone text := public.portal_identity_phone(p_target_identifier);
  v_code text := upper(btrim(
    public.portal_digits_latin(coalesce(p_target_identifier, ''))
  ));
  cand public.portal_accounts;
  v_match public.portal_accounts;
  v_match_count int := 0;
  v_match_ids uuid[] := '{}';
  v_teacher_name text;
begin
  -- ١) جلسة المتصل → هويته (البناء الضمني للجلسات القديمة)
  select * into sess
  from public.portal_sessions
  where token_hash = encode(digest(p_session_token, 'sha256'), 'hex')
    and revoked_at is null
    and expires_at > now();

  if not found then
    return jsonb_build_object('error', 'invalid or expired session');
  end if;

  update public.portal_sessions set last_used_at = now() where id = sess.id;

  if sess.identity_id is not null then
    select * into v_identity from public.portal_identities
    where id = sess.identity_id;
    if not found then
      return jsonb_build_object('error', 'invalid or expired session');
    end if;
  else
    select * into acct from public.portal_accounts where id = sess.account_id;
    if not found or not acct.is_active then
      return jsonb_build_object('error', 'invalid or expired session');
    end if;
    v_identity := public.portal_identity_ensure_for_account(acct.id);
  end if;

  -- ٢) يوزرنيم أول ادعاء (اختياري)
  if p_new_username is not null then
    v_un := public.portal_identity_apply_username(
      v_identity.id, p_new_username
    );
    if v_un ? 'error' then
      return v_un;
    end if;
    select * into v_identity from public.portal_identities
    where id = v_identity.id;
  end if;

  -- ٣) التحقق من اعتماد الهدف — مرشحون بنفس الدور فقط
  if p_target_password is null or length(p_target_password) = 0 then
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  for cand in
    select * from public.portal_accounts
    where is_active
      and role = v_identity.role
      and (
        username = v_phone
        or username = v_code
        or (
          role = 'student'
          and length(v_phone) >= 10
          and exists (
            select 1 from public.students s
            where s.id = portal_accounts.student_id
              and public.portal_identity_phone(s.phone) = v_phone
          )
        )
      )
    limit 10
  loop
    if cand.locked_until is not null and cand.locked_until > now() then
      continue;
    end if;
    if crypt(p_target_password, cand.password_hash) = cand.password_hash then
      v_match := cand;
      v_match_count := v_match_count + 1;
      v_match_ids := array_append(v_match_ids, cand.id);
    end if;
  end loop;

  if v_match_count = 0 then
    -- نفس عدّاد فشل الدخول على كل الحسابات حاملة المعرّف (بلا قيد
    -- الدور — مرآة 0099) حتى لا يكون الادعاء باب تخمين بلا عدّاد.
    update public.portal_accounts
    set failed_attempts = failed_attempts + 1,
        locked_until = case
          when failed_attempts + 1 >= 8 then now() + interval '15 minutes'
          else locked_until
        end,
        updated_at = now()
    where is_active
      and (
        username = v_phone
        or username = v_code
        or (
          role = 'student'
          and length(v_phone) >= 10
          and exists (
            select 1 from public.students s
            where s.id = portal_accounts.student_id
              and public.portal_identity_phone(s.phone) = v_phone
          )
        )
      )
      and (locked_until is null or locked_until <= now());
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  if v_match_count > 1 and p_target_account_id is null then
    -- عقد منتقي 0099 نفسه: لا ربط قبل أن يختار صاحب الاعتماد سنتره
    return jsonb_build_object(
      'needs_choice', true,
      'choices', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'account_id', a.id,
          'teacher_id', a.teacher_id,
          'teacher_name', t.display_name,
          'role', a.role,
          'student_name', case
            when a.role = 'student' then (
              select s.name from public.students s where s.id = a.student_id
            )
            else null
          end
        ) order by t.display_name, a.created_at), '[]'::jsonb)
        from public.portal_accounts a
        join public.teachers t on t.id = a.teacher_id
        where a.id = any (v_match_ids)
      )
    );
  end if;

  if p_target_account_id is not null then
    if not (p_target_account_id = any (v_match_ids)) then
      return jsonb_build_object('error', 'invalid credentials');
    end if;
    select * into v_match from public.portal_accounts
    where id = p_target_account_id;
  end if;

  -- ٤) مرتبط بهويتي أصلاً؟ نجاح مكرر بلا صف جديد
  if exists (
    select 1 from public.portal_identity_links l
    where l.identity_id = v_identity.id
      and (
        (v_match.student_id is not null and l.student_id = v_match.student_id)
        or (v_match.guardian_id is not null and l.guardian_id = v_match.guardian_id)
      )
  ) then
    select display_name into v_teacher_name from public.teachers
    where id = v_match.teacher_id;
    return jsonb_build_object(
      'linked', true,
      'already_linked', true,
      'teacher_id', v_match.teacher_id,
      'teacher_name', v_teacher_name,
      'username', v_identity.username
    );
  end if;

  -- ٥) مرتبط بهوية أخرى؟ رفض عام — لا دمج هويات ولا تسريب وجود
  if exists (
    select 1 from public.portal_identity_links l
    where (v_match.student_id is not null and l.student_id = v_match.student_id)
       or (v_match.guardian_id is not null and l.guardian_id = v_match.guardian_id)
  ) then
    return jsonb_build_object('error', 'invalid credentials');
  end if;

  -- ٦) الربط
  insert into public.portal_identity_links (
    identity_id, teacher_id, student_id, guardian_id
  ) values (
    v_identity.id, v_match.teacher_id, v_match.student_id, v_match.guardian_id
  );

  select display_name into v_teacher_name from public.teachers
  where id = v_match.teacher_id;

  return jsonb_build_object(
    'linked', true,
    'teacher_id', v_match.teacher_id,
    'teacher_name', v_teacher_name,
    'username', v_identity.username
  );
end $$;

grant execute on function public.portal_identity_claim_centre(
  text, text, text, text, uuid
) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- الحمولة الموحدة — portal_identity_overview: صفحة واحدة بكل السناتر
-- أقساماً. الطالب: لكل رابط قسم بحمولة student_portal_build_overview
-- نفسها لطالب السنتر؛ وولي الأمر: لكل رابط (ولي أمر عند مدرس) قسم
-- بأولاده ولكل ولد حمولة portal_build_overview نفسها. لا يُقرأ إلا
-- روابط هوية الجلسة نفسها — حساب غير مرتبط لا يظهر ولا يُلمَّح إليه.
-- ---------------------------------------------------------------------------
create or replace function public.portal_identity_overview(
  p_session_token text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_identity public.portal_identities;
  v_centres jsonb;
begin
  begin
    v_identity := public.portal_identity_from_session(p_session_token);
  exception when others then
    return jsonb_build_object('error', 'invalid or expired session');
  end;

  if v_identity.role = 'student' then
    select coalesce(jsonb_agg(jsonb_build_object(
      'teacher_id', l.teacher_id,
      'teacher_name', t.display_name,
      'student_id', l.student_id,
      'student_name', s.name,
      'overview', public.student_portal_build_overview(l.student_id)
    ) order by t.display_name), '[]'::jsonb)
    into v_centres
    from public.portal_identity_links l
    join public.teachers t on t.id = l.teacher_id
    join public.students s on s.id = l.student_id
    where l.identity_id = v_identity.id and l.student_id is not null;
  else
    select coalesce(jsonb_agg(jsonb_build_object(
      'teacher_id', l.teacher_id,
      'teacher_name', t.display_name,
      'guardian_id', l.guardian_id,
      'children', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'student_id', gs.student_id,
          'student_name', cs.name,
          'overview', public.portal_build_overview(gs.student_id)
        ) order by cs.name), '[]'::jsonb)
        from public.guardian_students gs
        join public.students cs on cs.id = gs.student_id
        where gs.guardian_id = l.guardian_id
      )
    ) order by t.display_name), '[]'::jsonb)
    into v_centres
    from public.portal_identity_links l
    join public.teachers t on t.id = l.teacher_id
    where l.identity_id = v_identity.id and l.guardian_id is not null;
  end if;

  return jsonb_build_object(
    'role', v_identity.role,
    'identity', jsonb_build_object(
      'id', v_identity.id,
      'username', v_identity.username,
      'display_name', v_identity.display_name,
      'phone', v_identity.phone
    ),
    'centres', coalesce(v_centres, '[]'::jsonb)
  );
end $$;

grant execute on function public.portal_identity_overview(text)
  to anon, authenticated;
