-- ============================================================================
-- 0095_home_alerts_payloads.sql — خطة الأداء PR-04 (P-01 + P-02): تجميع
-- جلب الرئيسية والتنبيهات في نداءين خادميين بدل ~38 نداءً عميلاً.
--
-- الدالتان بلا أي اشتقاق جديد: alerts_payload / home_payload ترجعان نفس
-- الصفوف التي تجلبها الاستعلامات العميلة اليوم بالضبط (نفس الجداول
-- والأعمدة والفلاتر)، والاشتقاق كله (نصوص التنبيهات، مؤشرات KPI، تصنيف
-- الخطر) يبقى في العميل كما هو — فيتغيّر النقل فقط لا السلوك.
-- الحارس بنمط 0062: مالك أو عضو نشط أو مسؤول منصة، يعمل عند غياب
-- auth.uid() برفض صريح. المقاطع المالية (fin/proof/backup في التنبيهات،
-- والدفعات والأرصدة والمتأخرات في الرئيسية) تُرجَع فقط عندما يكون
-- النداء من المالك نفسه (is_teacher_owner) — مطابقةً لبوابة isOwner
-- العميلة وحجب RLS عن المساعد أصلاً.
-- التراجع: العميل يحتفظ بمسار الاستعلامات القديم خلف علم
-- (USE_ALERTS_PAYLOAD / USE_HOME_PAYLOAD)؛ إطفاء العلم يعيد السلوك
-- السابق فوراً، وحذف الدالتين (drop function) آمن في أي وقت.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- alerts_payload — كل ما تحتاجه أقسام fetchAlerts السبعة
-- ----------------------------------------------------------------------------
create or replace function public.alerts_payload(p_teacher_id uuid, p_today date)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_is_owner boolean;
  v_from date := p_today - 29;  -- نافذة الغياب المتكرر: آخر 30 يوماً شاملاً اليوم
  v_out jsonb;
begin
  if not (public.is_teacher_owner(p_teacher_id)
          or public.is_teacher_member(p_teacher_id)
          or public.is_platform_admin()) then
    raise exception 'not authorized';
  end if;
  v_is_owner := public.is_teacher_owner(p_teacher_id);

  v_out := jsonb_build_object(
    -- أسماء المجموعات (كل المجموعات — الوعد المشترك في العميل)
    'groups', (
      select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name)), '[]'::jsonb)
      from public.groups g where g.teacher_id = p_teacher_id
    ),
    -- حصص اليوم مع بيانات مجموعتها (مرشّح المجموعات المؤرشفة كما في
    -- fetchSessionsInRange؛ مرشّح ما قبل إنشاء المجموعة يبقى عميلاً)
    'today_sessions', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', s.id, 'teacher_id', s.teacher_id, 'group_id', s.group_id,
               'session_date', s.session_date, 'start_time', s.start_time,
               'duration_minutes', s.duration_minutes, 'kind', s.kind,
               'status', s.status, 'origin_session_id', s.origin_session_id,
               'note', s.note, 'created_at', s.created_at, 'updated_at', s.updated_at,
               'group_name', gr.name, 'group_room', gr.room,
               'group_created_at', gr.created_at
             ) order by s.session_date, s.start_time), '[]'::jsonb)
      from public.sessions s
      join public.groups gr on gr.id = s.group_id
      where s.teacher_id = p_teacher_id
        and gr.archived_at is null
        and s.session_date = p_today
    ),
    -- عدد الطلاب النشطين لكل مجموعة (تسجيل + طالب غير موقوف)
    'group_active_counts', (
      select coalesce(jsonb_object_agg(e.group_id, e.n), '{}'::jsonb)
      from (
        select en.group_id as group_id, count(*) as n
        from public.enrollments en
        join public.students st on st.id = en.student_id and st.paused = false
        where en.teacher_id = p_teacher_id
        group by en.group_id
      ) e
    ),
    -- علامات حضور حصص اليوم (العميل يعدّ المعلَّمة لكل حصة)
    'today_marks', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'session_id', a.session_id, 'student_id', a.student_id, 'status', a.status
             )), '[]'::jsonb)
      from public.attendance a
      join public.sessions s on s.id = a.session_id
      where a.teacher_id = p_teacher_id and s.session_date = p_today
    ),
    -- عدّ الغيابات (a) لكل طالب في النافذة (العميل يطبّق العتبة 3)
    'absence_counts', (
      select coalesce(jsonb_object_agg(x.student_id, x.n), '{}'::jsonb)
      from (
        select a.student_id as student_id, count(*) as n
        from public.attendance a
        join public.sessions s on s.id = a.session_id
        where a.teacher_id = p_teacher_id
          and a.status = 'a'
          and s.session_date >= v_from
          and s.session_date <= p_today
        group by a.student_id
      ) x
    ),
    -- كل طلاب المدرس بأعمدة الاتصال (العميل يختار بالمعرّفات لكل قسم)
    'contact_students', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'id', st.id, 'name', st.name, 'public_code', st.public_code,
               'paused', st.paused, 'phone', st.phone,
               'guardian_name', st.guardian_name, 'guardian_phone', st.guardian_phone
             )), '[]'::jsonb)
      from public.students st where st.teacher_id = p_teacher_id
    ),
    -- جهة اتصال ولي الأمر المرتبطة لكل طالب (أول صف كما في العميل)
    'guardian_contacts', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'student_id', c.student_id, 'name', c.name, 'phone', c.phone
             )), '[]'::jsonb)
      from (
        select distinct on (gs.student_id)
               gs.student_id as student_id,
               gu.display_name as name,
               gu.phone as phone
        from public.guardian_students gs
        join public.guardians gu on gu.id = gs.guardian_id
        where gs.teacher_id = p_teacher_id
      ) c
    ),
    -- تسجيلات الباقات المدفوعة مقدماً (طالب نشط فقط، كما في العميل)
    'prepaid_enrollments', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'student_id', en.student_id, 'group_id', en.group_id,
               'prepaid_sessions', en.prepaid_sessions,
               'group_name', gr.name,
               'student_name', st.name, 'student_public_code', st.public_code,
               'student_phone', st.phone, 'student_guardian_name', st.guardian_name,
               'student_guardian_phone', st.guardian_phone
             )), '[]'::jsonb)
      from public.enrollments en
      join public.students st on st.id = en.student_id and st.paused = false
      left join public.groups gr on gr.id = en.group_id
      where en.teacher_id = p_teacher_id
        and en.prepaid_sessions is not null
    ),
    -- الحضور الفعلي (p/l/m) معدوداً لكل (طالب، مجموعة) — باقي الباقة
    'prepaid_used_counts', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'student_id', u.student_id, 'group_id', u.group_id, 'n', u.n
             )), '[]'::jsonb)
      from (
        select a.student_id as student_id, s.group_id as group_id, count(*) as n
        from public.attendance a
        join public.sessions s on s.id = a.session_id
        where a.teacher_id = p_teacher_id
          and a.status in ('p', 'l', 'm')
        group by a.student_id, s.group_id
      ) u
    ),
    -- درجات كل التقييمات (العميل يشتق المنخفضين < 50%)
    'scores', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'student_id', sc.student_id, 'score', sc.score,
               'assessment_id', a.id, 'assessment_title', a.title,
               'assessment_max_score', a.max_score, 'assessment_group_id', a.group_id
             )), '[]'::jsonb)
      from public.scores sc
      join public.assessments a on a.id = sc.assessment_id
      where sc.teacher_id = p_teacher_id
    ),
    -- مالية المالك فقط: أرصدة موجبة + فواتير مستحقة + عدّ الإثباتات + آخر تصدير
    'student_balances', case when v_is_owner then (
      select coalesce(jsonb_agg(jsonb_build_object(
               'student_id', b.student_id, 'balance', b.balance
             )), '[]'::jsonb)
      from public.student_balances b
      where b.teacher_id = p_teacher_id and b.balance > 0
    ) else '[]'::jsonb end,
    'invoice_balances_due', case when v_is_owner then (
      select coalesce(jsonb_agg(jsonb_build_object(
               'invoice_id', b.invoice_id, 'student_id', b.student_id,
               'group_id', b.group_id, 'period_month', b.period_month,
               'total', b.total, 'paid', b.paid, 'balance', b.balance
             )), '[]'::jsonb)
      from public.invoice_balances b
      where b.teacher_id = p_teacher_id and b.balance > 0
    ) else '[]'::jsonb end,
    'proof_count', case when v_is_owner then (
      select count(*) from public.payment_proofs pp
      where pp.teacher_id = p_teacher_id
        and pp.status = 'pending'
        and pp.uploaded_at is not null
    ) else 0 end,
    'last_export_at', case when v_is_owner then (
      select ts.last_export_at from public.teacher_settings ts
      where ts.teacher_id = p_teacher_id
    ) else null end
  );
  return v_out;
end;
$$;

revoke execute on function public.alerts_payload(uuid, date) from public, anon;
grant execute on function public.alerts_payload(uuid, date) to authenticated;

-- ----------------------------------------------------------------------------
-- home_payload — مؤشرات الرئيسية ودلتاتها وأرصدتها وقطاع الخطر وعلامات
-- حصص اليوم وغداً. نوافذ الشهر والشهر السابق تُحسب هنا بنفس منطق
-- prevMonthSameDaysWindow العميل (نفس عدد الأيام مقصوصاً عند نهاية
-- الشهر الأقصر).
-- ----------------------------------------------------------------------------
create or replace function public.home_payload(p_teacher_id uuid, p_today date)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_is_owner boolean;
  v_ms date := date_trunc('month', p_today)::date;
  v_me date := (date_trunc('month', p_today) + interval '1 month - 1 day')::date;
  v_day int := extract(day from p_today)::int;
  v_prev_start date := (date_trunc('month', p_today) - interval '1 month')::date;
  v_prev_end_all date := (date_trunc('month', p_today) - interval '1 day')::date;
  v_prev_end date;
  v_out jsonb;
begin
  if not (public.is_teacher_owner(p_teacher_id)
          or public.is_teacher_member(p_teacher_id)
          or public.is_platform_admin()) then
    raise exception 'not authorized';
  end if;
  v_is_owner := public.is_teacher_owner(p_teacher_id);
  v_prev_end := least(v_prev_start + (v_day - 1), v_prev_end_all);

  v_out := jsonb_build_object(
    'active_students_count', (
      select count(*) from public.students st
      where st.teacher_id = p_teacher_id and st.paused = false
    ),
    -- حضور الشهر: معدود من attendance لحصص الشهر (كما في العميل)
    'month_attendance', (
      select jsonb_build_object(
               'marked', count(*) filter (where a.status is not null),
               'attended', count(*) filter (where a.status in ('p', 'l', 'm')))
      from public.attendance a
      join public.sessions s on s.id = a.session_id
      where a.teacher_id = p_teacher_id
        and s.session_date >= v_ms and s.session_date <= v_me
    ),
    'any_attendance_count', (
      select count(*) from public.attendance a
      where a.teacher_id = p_teacher_id and a.status is not null
    ),
    'whatsapp_config_count', (
      select count(*) from public.teacher_whatsapp_config c
      where c.teacher_id = p_teacher_id
    ),
    -- تحصيل الشهر واليوم (مالك فقط)
    'month_payments', case when v_is_owner then (
      select jsonb_build_object(
               'collected_month', coalesce(sum(p.amount), 0),
               'collected_today', coalesce(sum(p.amount) filter (where p.paid_on = p_today), 0))
      from public.payments p
      where p.teacher_id = p_teacher_id
        and p.paid_on >= v_ms and p.paid_on <= v_me
    ) else null end,
    'deltas', jsonb_build_object(
      'att_prev', (
        select jsonb_build_object(
                 'marked', count(*) filter (where a.status is not null),
                 'attended', count(*) filter (where a.status in ('p', 'l', 'm')))
        from public.attendance a
        join public.sessions s on s.id = a.session_id
        where a.teacher_id = p_teacher_id
          and s.session_date >= v_prev_start and s.session_date <= v_prev_end
      ),
      'joins_cur', (
        select count(*) from public.students st
        where st.teacher_id = p_teacher_id
          and st.created_at >= v_ms::timestamptz
          and st.created_at < (p_today + 1)::timestamptz
      ),
      'joins_prev', (
        select count(*) from public.students st
        where st.teacher_id = p_teacher_id
          and st.created_at >= v_prev_start::timestamptz
          and st.created_at < (v_prev_end + 1)::timestamptz
      ),
      'collected_prev', case when v_is_owner then (
        select coalesce(sum(p.amount), 0) from public.payments p
        where p.teacher_id = p_teacher_id
          and p.paid_on >= v_prev_start and p.paid_on <= v_prev_end
      ) else null end
    ),
    -- كل أرصدة الفواتير (مالك فقط — الاشتقاق العميل كما هو)
    'invoice_balances', case when v_is_owner then (
      select coalesce(jsonb_agg(jsonb_build_object(
               'invoice_id', b.invoice_id, 'teacher_id', b.teacher_id,
               'student_id', b.student_id, 'group_id', b.group_id,
               'period_month', b.period_month, 'total', b.total,
               'paid', b.paid, 'balance', b.balance, 'is_paid', b.is_paid,
               'status', b.status, 'voided_at', b.voided_at, 'void_reason', b.void_reason
             )), '[]'::jsonb)
      from public.invoice_balances b where b.teacher_id = p_teacher_id
    ) else '[]'::jsonb end,
    -- عدّ الطلاب النشطين لكل مجموعة + علامات حصص اليوم وغداً (تغذّي
    -- خطافَي الجلسات بعد التوليد؛ حصة جديدة بلا علامات = غير معلَّمة)
    'group_active_counts', (
      select coalesce(jsonb_object_agg(e.group_id, e.n), '{}'::jsonb)
      from (
        select en.group_id as group_id, count(*) as n
        from public.enrollments en
        join public.students st on st.id = en.student_id and st.paused = false
        where en.teacher_id = p_teacher_id
        group by en.group_id
      ) e
    ),
    'sessions_2d_marks', (
      select coalesce(jsonb_agg(jsonb_build_object(
               'session_id', a.session_id, 'student_id', a.student_id, 'status', a.status
             )), '[]'::jsonb)
      from public.attendance a
      join public.sessions s on s.id = a.session_id
      where a.teacher_id = p_teacher_id
        and s.session_date >= p_today and s.session_date <= p_today + 1
    ),
    -- قطاع الخطر (fetchAtRisk): نفس صفوف موجاته الثلاث
    'atrisk', jsonb_build_object(
      'students', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', st.id, 'name', st.name, 'public_code', st.public_code,
                 'phone', st.phone, 'guardian_name', st.guardian_name,
                 'guardian_phone', st.guardian_phone
               )), '[]'::jsonb)
        from public.students st
        where st.teacher_id = p_teacher_id and st.paused = false
      ),
      'groups', (
        select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name)), '[]'::jsonb)
        from public.groups g where g.teacher_id = p_teacher_id
      ),
      'sessions', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', s.id, 'group_id', s.group_id,
                 'session_date', s.session_date, 'start_time', s.start_time
               ) order by s.session_date, s.start_time), '[]'::jsonb)
        from public.sessions s
        where s.teacher_id = p_teacher_id
          and s.session_date <= p_today
          and s.status <> 'cancelled'
      ),
      'overdue_balances', case when v_is_owner then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'invoice_id', b.invoice_id, 'student_id', b.student_id,
                 'period_month', b.period_month, 'balance', b.balance
               )), '[]'::jsonb)
        from public.invoice_balances b
        where b.teacher_id = p_teacher_id
          and b.balance > 0
          and b.period_month < v_ms
      ) else '[]'::jsonb end,
      'enrollments', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'student_id', en.student_id, 'group_id', en.group_id
               )), '[]'::jsonb)
        from public.enrollments en where en.teacher_id = p_teacher_id
      ),
      'marks', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'session_id', a.session_id, 'student_id', a.student_id, 'status', a.status
               )), '[]'::jsonb)
        from public.attendance a
        join public.sessions s on s.id = a.session_id
        where a.teacher_id = p_teacher_id
          and a.status is not null
          and s.session_date <= p_today
          and s.status <> 'cancelled'
      ),
      'invoice_created', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', i.id, 'created_at', i.created_at
               )), '[]'::jsonb)
        from public.invoices i where i.teacher_id = p_teacher_id
      ),
      'followups', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'student_id', f.student_id, 'followed_at', f.followed_at
               ) order by f.followed_at desc), '[]'::jsonb)
        from public.at_risk_followups f where f.teacher_id = p_teacher_id
      ),
      'guardian_contacts', (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'student_id', c.student_id, 'name', c.name, 'phone', c.phone
               )), '[]'::jsonb)
        from (
          select distinct on (gs.student_id)
                 gs.student_id as student_id,
                 gu.display_name as name,
                 gu.phone as phone
          from public.guardian_students gs
          join public.guardians gu on gu.id = gs.guardian_id
          where gs.teacher_id = p_teacher_id
        ) c
      )
    )
  );
  return v_out;
end;
$$;

revoke execute on function public.home_payload(uuid, date) from public, anon;
grant execute on function public.home_payload(uuid, date) to authenticated;
