-- ============================================================================
-- 0162 — خصوصية التنبيهات: إعداد «ولي الأمر يشوف الموقف المالي»
-- (teacher_settings.portal_guardian_show_money) كان بيتطبق على أقسام
-- البوابة بس، مش على قائمة التنبيهات — فإشعار الفاتورة كان لسه بيرجّع
-- الإجمالي والباقي لولي أمر مقفول عنه الموقف المالي (زين، جولة ٢، دفعة ٣).
-- الإصلاح هنا في المصدر: الحقول المالية بترجع null لما الإعداد مقفول،
-- والبوابة بتحيد السطر المالي بدل ما تعرضه. الافتراضي (إعداد غائب) = ظاهر
-- كما كان، فلا تغيير سلوك لمن لم يقفل شيئاً.
-- ============================================================================
begin;

create or replace function public.portal_list_guardian_notifications(
  p_token text,
  p_student_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  tok public.guardian_access_tokens;
  v_show_money boolean;
begin
  tok := public.portal_validate_token(p_token, p_student_id);

  select coalesce(ts.portal_guardian_show_money, true)
    into v_show_money
  from public.students st
  join public.teacher_settings ts on ts.teacher_id = st.teacher_id
  where st.id = p_student_id;
  v_show_money := coalesce(v_show_money, true);

  return jsonb_build_object(
    'unread_count', (
      select count(*) from public.guardian_notifications gn
      where gn.student_id = p_student_id and gn.read_at is null
    ),
    'notifications', coalesce((
      select jsonb_agg(t order by event_at desc)
      from (
        select jsonb_build_object(
          'id', gn.id,
          'kind', gn.kind,
          'event_at', gn.event_at,
          'read_at', gn.read_at,
          'session_date', se.session_date,
          'start_time', se.start_time,
          'group_name', coalesce(sg.name, ig.name),
          'invoice_period', case when gn.invoice_id is not null
            then to_char(i.period_month, 'YYYY-MM') end,
          'invoice_total', case when v_show_money then ib.total end,
          'invoice_balance', case when v_show_money then ib.balance end
        ) as t, gn.event_at
        from public.guardian_notifications gn
        left join public.sessions se on se.id = gn.session_id
        left join public.groups sg on sg.id = se.group_id
        left join public.invoices i on i.id = gn.invoice_id
        left join public.groups ig on ig.id = i.group_id
        left join public.invoice_balances ib on ib.invoice_id = gn.invoice_id
        where gn.student_id = p_student_id
          and gn.teacher_id = tok.teacher_id
        order by gn.event_at desc
        limit 30
      ) x
    ), '[]'::jsonb)
  );
end $$;

grant execute on function public.portal_list_guardian_notifications(text, uuid) to anon, authenticated;

commit;
