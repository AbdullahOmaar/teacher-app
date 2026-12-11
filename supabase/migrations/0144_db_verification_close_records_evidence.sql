-- ===========================================================================
-- 0144 — إقفال db_verification بيسجّل صف الدليل بنفسه (OS-9902)
--
-- المشكلة (اتلقطت 2026-12-11 وهي بتقفل OS-116/OS-9902): مسار الإقفال بـ
-- db_verification في os_issue_close_with_evidence بيشغّل الفحص المسجّل من
-- os_db_check بنفسه (os_db_check_run)، وبيقارن digest — وبعدين بيدوّر على
-- صف os_evidence فيه kind='db_verification' و ref=كود الفحص و meta.digest
-- مطابق. ومفيش أي دالة بتكتب الصف ده: os_db_check_run قراءة صافية بترجّع
-- النتيجة والـdigest ومش بتسجّل حاجة. فالنتيجة إن الإقفال بيرجع
-- db_verification_mismatch دايمًا، حتى والفحص نفسه ناجح.
--
-- الحل: البوابة تكتب الصف بنفسها بعد نجاح الفحص، بدل ما تعتمد على إن
-- المتصل يفتكر يسجّله. الاعتماد على «المتصل هيسجّل» هو نفس عيب التسجيل
-- اللي بيتنسى.
--
-- سلوك متغيّر بالحرف:
-- • صف مسجّل بنفس الـdigest  → زي الأول: بنحدّث checked_at لو أقدم من ٢٤ ساعة.
-- • صف مسجّل بـdigest مختلف  → لسه مرفوض (db_verification_mismatch) — الفحص
--   اتغيّر فعلاً، وده مش حالة «مفيش صف».
-- • مفيش صف خالص           → بنكتب صف جديد بالـdigest الحالي وبنكمّل الإقفال.
--
-- ملاحظات تنفيذ:
-- • الهجرة دي **متشغّلتش** من وكيل البناء — التنفيذ على لينة النشر.
-- • الأعمدة الإلزامية في os_evidence: kind, url, meta, created_by. الفحص مش
--   ليه URL، فبنحط 'db-check://<code>' كمرجع مقروء بدل NULL.
-- • الرقم 0144 مش 0143 عن قصد: 0143 محجوز لمهاجرة بوابة ولي الأمر (OS-116/0143
--   في خطة سند) — الفجوة في الترقيم مش مؤثرة.
-- ===========================================================================

CREATE OR REPLACE FUNCTION public.os_issue_close_with_evidence(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id    text := nullif(btrim(coalesce(p->>'identifier','')), '');
  v_url   text := nullif(btrim(coalesce(p->>'evidence_url','')), '');
  v_note  text := nullif(btrim(coalesce(p->>'evidence_note','')), '');
  v_code  text := nullif(btrim(coalesce(p->>'code_ref','')), '');
  v_kind  text := nullif(btrim(coalesce(p->>'evidence_kind','')), '');
  /* عقد النداء (سند 2026-12-11 09:23): الـsha بييجي من p->>'commit_sha' أو p->>'code_ref'
     والاتنين بيتكتبوا في العمود code_ref. مفيش عمود اسمه commit_sha على pgos_issues —
     هو مفتاح في الـpayload بس، والـtrigger os_issue_evidence_required بيقرا new.code_ref. */
  v_commit text := nullif(btrim(coalesce(p->>'commit_sha', p->>'code_ref','')), '');
  v_http  integer := nullif(btrim(coalesce(p->>'evidence_http_status','')), '')::int;
  v_chk   timestamptz := coalesce(nullif(btrim(coalesce(p->>'evidence_checked_at','')),'')::timestamptz, now());
  v_actor text;
  v_msg text;
  v_shape jsonb; v_row public.pgos_issues%rowtype; v_hash text; v_verified integer;
  v_rec jsonb; v_after_read text; v_after_read_at timestamptz;
  v_req bigint;
begin
  /* 2026-12-11 (سند 04:12): الاسم من السيرفر مش من العميل — p->>'actor' بيتجاهل. */
  select coalesce(nullif(btrim(pp.display_name),''), pp.email) into v_actor
    from public.perm_people pp where pp.auth_uid = auth.uid() limit 1;
  if v_actor is null then
    v_actor := nullif(btrim(current_setting('os.actor_name', true)),'');
  end if;
  /* مسار الإقفال الواحد (سند 2026-12-11 00:35). الهوية من توكن لينة أو جلسة إنسان أو جلسة إدارية صريحة. */
  if auth.uid() is null
     and nullif(btrim(coalesce(p->>'token','')),'') is null
     and coalesce(current_setting('os.system_write', true), '') <> 'on' then
    return jsonb_build_object('ok',false,'error','token_required',
      'message','الإقفال محتاج توكن لينة أو جلسة إنسان أو جلسة إدارية — مفيش إقفال باسم مجهول.');
  end if;
  if nullif(btrim(coalesce(p->>'token','')),'') is not null then
    perform public.os_system_write(p->>'token');
    v_actor := coalesce(nullif(btrim(current_setting('os.actor_name', true)),''), v_actor);
  end if;
  perform set_config('os.system_write','on',true);
  if v_id is null then return jsonb_build_object('ok',false,'error','identifier_required'); end if;

  /* (سند 2026-12-11 03:48 بند ٤) نوع دليل db_verification: الاستعلام من قايمة مسجلة (os_db_check)،
     والبوابة هي اللي بتشغّله بنفسها وقت الإقفال — ممنوع نص SQL جاي من البند. */
  if v_url is null and v_kind = 'db_verification' then
    declare
      v_check text := nullif(btrim(coalesce(p->>'db_check_code', p->>'code_ref', '')), '');
      v_fresh jsonb;
      v_rec public.os_evidence%rowtype;
    begin
      if v_check is null then
        return jsonb_build_object('ok',false,'error','db_check_code_required',
          'message','db_verification بياخد كود استعلام من os_db_check — مفيش نص SQL حر.');
      end if;
      if not exists (select 1 from public.os_db_check c where c.code = v_check and c.active) then
        return jsonb_build_object('ok',false,'error','db_check_unknown','code',v_check,
          'message','الكود «' || v_check || '» مش في قايمة الاستعلامات المسجلة.');
      end if;
      if length(btrim(coalesce(v_note,''))) < 20 then
        return jsonb_build_object('ok',false,'error','db_verification_needs_note',
          'message','إقفال بـdb_verification محتاج ملاحظة مكتوبة (٢٠ حرف) تقول الاستعلام بيثبت إيه.');
      end if;
      v_fresh := public.os_db_check_run(v_check);
      if not coalesce((v_fresh->>'ok')::boolean,false) then return v_fresh; end if;
      /* 0144 (OS-9902): البوابة بتسجّل صف الدليل بنفسها بعد نجاح الفحص.
         قبل كده الإقفال كان بيرفض mismatch لما مفيش صف مسجّل، ومفيش أي دالة
         بتكتب الصف — فالإقفال بـdb_verification كان مستحيل عمليًا. */
      select * into v_rec from public.os_evidence e
        where e.kind = 'db_verification' and e.ref = v_check
        order by e.created_at desc limit 1;
      if found and coalesce(v_rec.meta->>'digest','') <> coalesce(v_fresh->>'digest','') then
        return jsonb_build_object('ok',false,'error','db_verification_mismatch',
          'message','النتيجة الحالية مختلفة عن آخر نتيجة مسجّلة لنفس الفحص — الإقفال مرفوض.',
          'fresh', v_fresh, 'recorded', v_rec.meta);
      end if;
      if not found then
        insert into public.os_evidence (kind, url, ref, checked_at, meta, created_by)
        values ('db_verification', 'db-check://' || v_check, v_check, now(),
                jsonb_build_object('digest', v_fresh->>'digest',
                                   'row_count', v_fresh->>'row_count',
                                   'sql', v_fresh->>'sql',
                                   'ran_at', v_fresh->>'ran_at',
                                   'recorded_by', v_actor,
                                   'recorded_via', 'os_issue_close_with_evidence'),
                v_actor)
        returning * into v_rec;
      end if;
      /* (سند 2026-12-11 03:57) التقادم مش عقبة: البوابة شغّلت الاستعلام دلوقتي وطلع نفس البصمة،
         فالنتيجة متأكدة الآن — بنجدّد الصف بدل ما نرفض. الرفض كان هيخلي الناس تتحايل على القاعدة. */
      if v_rec.checked_at is null or v_rec.checked_at < now() - interval '24 hours' then
        update public.os_evidence
           set checked_at = now(),
               meta = meta || jsonb_build_object('refreshed_at', now(), 'refreshed_by', v_actor,
                                                 'previous_checked_at', v_rec.checked_at)
         where id = v_rec.id;
        v_rec.checked_at := now();
      end if;
      if exists (select 1 from public.pgos_issues i
                  where i.identifier <> v_id
                    and i.status_type = 'completed'
                    and i.evidence_source = 'db_verification'
                    and i.evidence_hash = v_fresh->>'digest'
                    and i.evidence_ref like v_check || '%') then
        return jsonb_build_object('ok',false,'error','duplicate_evidence',
          'message','نفس الاستعلام بنفس النتيجة اتستخدم في إقفال بند تاني — الدليل مش ملك البند ده.');
      end if;
      
      /* (سند 2026-12-11 05:43) الباب العام بقى allowlist — الكتابة دي بتسمّي مسارها. */
      perform set_config('os.close_evidence_move','on',true);
update public.pgos_issues
         set status_name = 'Done', status_type = 'completed', lane_status = 'done',
             completed_at = now(), closed_at = now(),
             evidence_source = 'db_verification',
             evidence_ref = v_check || ' — ' || (v_fresh->>'digest'),
             /* 2026-12-11 (سند 06:45): os_issue_stamp سطر 149 بيطلب code_ref = كود مسجّل في os_db_check،
                والفرع ده مكانش بيكتبه فالإقفال كان بيترفض دايمًا. السطر ده بس. */
             code_ref = v_check,
             evidence_hash = v_fresh->>'digest',
             evidence_note = v_note,
             evidence_at = now(), evidence_checked_at = now(),
             updated_at = now()
       where identifier = v_id and status_type <> 'completed';
      perform set_config('os.close_evidence_move','off',true);
      if not found then return jsonb_build_object('ok',false,'error','already_completed','identifier',v_id); end if;
      insert into public.os_write_log(id,tbl,row_id,row_ref,action,actor_name,screen,changed,created_at)
      values (gen_random_uuid(),'pgos_issues',null,v_id,'update',v_actor,'os:evidence:close:db_verification',
        jsonb_build_object('evidence_kind','db_verification','db_check',v_check,
                           'digest',v_fresh->>'digest','row_count',v_fresh->>'row_count','note',v_note), now());
      return jsonb_build_object('ok',true,'identifier',v_id,'status','Done',
        'evidence_kind','db_verification','db_check',v_check,'digest',v_fresh->>'digest');
    end;
  end if;
  /* (سند 2026-12-11 00:54) مسار evidence_kind='config_change': إصلاح إعداد مالوش لينك.
     الدليل = ملاحظة مكتوبة + صف في os_write_log بنفس البند وبنفس الفاعل خلال ٢٤ ساعة.
     ده نوع دليل مختلف، مش غياب دليل. أي نوع تاني بيفضل محتاج لينك. */
  if v_url is null then
    if v_kind in ('config_change','code_change') then
      if length(btrim(coalesce(v_note,''))) < 20 then
        return jsonb_build_object('ok',false,'error','config_change_needs_note',
          'message','إقفال تغيير إعداد محتاج ملاحظة مكتوبة (٢٠ حرف على الأقل) تقول إيه اللي اتغيّر.');
      end if;
      /* (سند 2026-12-11 06:08) شرط واحد موحّد: نفس شرط os_issue_stamp بالحرف —
         صف pgos_records نوعه config_change فيه before/after ومربوط بالبند خلال ٢٤ ساعة.
         صف os_write_log على البند نفسه مش دليل، وشال من هنا. */
      if v_kind = 'config_change' then
        select r.metadata into v_rec
          from public.pgos_records r
         where r.kind = 'config_change'
           and r.created_at > now() - interval '24 hours'
           and coalesce(r.metadata->>'row_ref', r.source_ref) = v_id
           and nullif(btrim(r.metadata->>'before'),'') is not null
           and nullif(btrim(r.metadata->>'after'),'')  is not null
           and (r.metadata->>'before') is distinct from (r.metadata->>'after')
         order by r.created_at desc limit 1;
        if v_rec is null then
          return jsonb_build_object('ok',false,'error','config_change_needs_record',
            'message','إقفال تغيير إعداد محتاج صف pgos_records نوعه config_change فيه before و after ومربوط برقم البند خلال آخر ٢٤ ساعة — نفس شرط الحارس بالحرف.');
        end if;
      else
        if not exists (select 1 from public.os_write_log w
                        where w.row_ref = v_id and w.actor_name = v_actor
                          and w.created_at > now() - interval '24 hours') then
          return jsonb_build_object('ok',false,'error', v_kind || '_needs_log_row',
            'message','مفيش صف في os_write_log بنفس البند وبنفس الفاعل خلال آخر ٢٤ ساعة — مفيش دليل على التغيير.');
        end if;
      end if;
      /* (سند 2026-12-11 06:08) القراءة بعد التغيير: القيمة اللي اتقرأت من النظام بعد التغيير
         ووقت القراءة. بتتسجّل مع الإقفال، ومش شرط بيمنع الإقفال. */
      if v_kind = 'config_change' then
        v_after_read := nullif(btrim(coalesce(v_rec->>'after_read','')),'');
        if (v_rec->>'after_read_at') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}' then
          v_after_read_at := (v_rec->>'after_read_at')::timestamptz;
        end if;
      end if;
      /* (سند 2026-12-11 09:21) مسارين للدليل: code_ref/commit_sha بيطابق sha، أو كوميت واحد
         بيسّم البند ومتحقق إنه على main. الفحص واحد في os_code_evidence_check. */
      if v_kind = 'code_change' then
        v_msg := public.os_code_evidence_check(v_id, v_commit);
        if v_msg is not null then
          return jsonb_build_object('ok',false,'error','code_change_evidence_rejected','message',v_msg);
        end if;
      end if;
      
      /* (سند 2026-12-11 05:43) الباب العام بقى allowlist — الكتابة دي بتسمّي مسارها. */
      perform set_config('os.close_evidence_move','on',true);
update public.pgos_issues
         set status_name = 'Done', status_type = 'completed',
             lane_status = 'done',
             completed_at = now(), closed_at = now(),
             evidence_note = v_note, evidence_source = v_kind,
             evidence_ref = v_kind || ' — ' || coalesce(v_commit, v_actor),
             code_ref = coalesce(v_commit, code_ref),
             evidence_at = now(), evidence_checked_at = now(), updated_at = now()
       where identifier = v_id and status_type <> 'completed';
      perform set_config('os.close_evidence_move','off',true);
      if not found then return jsonb_build_object('ok',false,'error','already_completed','identifier',v_id); end if;
      insert into public.os_write_log(id, tbl, row_id, row_ref, action, actor_name, screen, changed, created_at)
      values (gen_random_uuid(),'pgos_issues',null,v_id,'update',v_actor,'os:evidence:close:config_change',
        jsonb_build_object('evidence_kind',v_kind,'note',v_note,'commit',v_commit,
                           'record_before',v_rec->>'before','record_after',v_rec->>'after',
                           'after_read',v_after_read,'after_read_at',v_after_read_at,
                           'after_read_present', v_after_read is not null and v_after_read_at is not null), now());
      return jsonb_build_object('ok',true,'identifier',v_id,'status','Done','evidence_kind',v_kind,'commit',v_commit,
        'after_read',v_after_read,'after_read_at',v_after_read_at,
        'after_read_present', (v_after_read is not null and v_after_read_at is not null),
        'warning', case when v_kind = 'config_change' and (v_after_read is null or v_after_read_at is null)
                        then 'after_read_missing: الإقفال عدّى، بس مفيش قراءة بعد التغيير مسجّلة في صف السجل.' end);
    end if;
    return jsonb_build_object('ok',false,'error','evidence_url_required','message','مفيش إقفال من غير لينك دليل (إلا config_change بملاحظة + صف سجل).');
  end if;
  v_shape := public.os_evidence_check_shape(v_url);
  if not coalesce((v_shape->>'ok')::boolean,false) then
    return jsonb_build_object('ok',false,'error','evidence_url_rejected','detail',v_shape);
  end if;
  if v_code is not null and v_kind <> 'code_change' and v_code !~* '^https?://[a-z0-9.-]+\.[a-z]{2,}' then
    return jsonb_build_object('ok',false,'error','code_ref_invalid');
  end if;
  select * into v_row from public.pgos_issues where identifier = v_id for update;
  if not found then return jsonb_build_object('ok',false,'error','issue_not_found','identifier',v_id); end if;
  if v_row.status_type = 'completed' then
    return jsonb_build_object('ok',false,'error','already_completed','identifier',v_id);
  end if;
  v_hash := md5(v_url);
  perform set_config('os.actor_name', v_actor, true);
  /* 2026-12-11 (سند 04:00) الحارس الجديد بيرفض system_write بلا agent_ref مسمّى.
     الشاشة بتعرّف نفسها: جلسة بشرية = human:<owner>، غير كده = screen:<screen>. */
  /* 2026-12-11 (سند 04:07): التصنيف من perm_people.kind مش من وجود جلسة —
     وكيل مسجّل في perm_people لازم يتسجل agent:، مش human:. */
  perform set_config('os.agent_ref', coalesce((
    select case when pp.kind = 'human' then 'human:' || coalesce(lo.owner_ref,'unmapped')
                else 'agent:' || coalesce(lo.owner_ref, lower(split_part(coalesce(pp.email,''),'@',1)), 'unmapped') end
      from public.perm_people pp
      left join public.os_lane_owner lo on lo.assignee_ref = coalesce(pp.display_name, pp.email)
     where pp.auth_uid = auth.uid() limit 1), 'screen:os:close:evidence'), true);
  /* حارس (أ) — قرار سند 2026-12-11 00:21. الإنسان مستثنى (سند 00:23).
     ملاحظة: evidence_hash فريد على مستوى الجدول، فمش بيتحط هنا — بيتحط عند الإقفال بس. */
  if auth.uid() is null
     and not public.os_is_ceo()
     and coalesce(current_setting('os.admin_close', true), '') <> 'on' then
    /* الحارس: الرقم من فحصنا المستقل على نفس اللينك، مش من البايلود (سند 00:35).
       البايلود كان يقدر يقول evidence_http_status=200 على لينك ميت ويعدّي. */
    v_verified := case when v_row.evidence_url is not distinct from v_url
                       then v_row.evidence_http_status end;
    if v_verified is distinct from 200 then
      v_req := public.os_evidence_queue(v_url);
      
      /* (سند 2026-12-11 05:43) الباب العام بقى allowlist — الكتابة دي بتسمّي مسارها. */
      perform set_config('os.close_evidence_move','on',true);
update public.pgos_issues
         set evidence_url = v_url,
             evidence_at = now(),
             evidence_queued_at = now(),
             evidence_req_id = v_req,
             evidence_http_status = null,
             evidence_checked_at = null,
             updated_at = now()
       where id = v_row.id;
      perform set_config('os.close_evidence_move','off',true);
      return jsonb_build_object(
        'ok', false, 'error', 'evidence_not_verified',
        'http_status', v_verified, 'identifier', v_id,
        'message', 'مفيش إقفال قبل ما الفحص المستقل يرجع 200. اتسجل اللينك واتطلب الفحص — البند فاضل مفتوح. سجّل عائق بالكود ده وارجع اقفل بعد ما الفحص يخلص.');
    end if;
    v_http := v_verified;
  end if;

  begin
    
    /* (سند 2026-12-11 05:43) الباب العام بقى allowlist — الكتابة دي بتسمّي مسارها. */
    perform set_config('os.close_evidence_move','on',true);
update public.pgos_issues
       set status_name = 'Done', status_type = 'completed',
             lane_status = 'done',
           completed_at = now(), closed_at = now(),
           evidence_url = v_url,
           evidence_ref = coalesce(v_note, v_actor || ' — لينك'),
           evidence_at = now(), evidence_hash = v_hash,
           evidence_http_status = coalesce(v_http, evidence_http_status),
           evidence_checked_at = v_chk,
           code_ref = coalesce(v_code, code_ref),
           updated_at = now()
     where id = v_row.id;
    perform set_config('os.close_evidence_move','off',true);
  exception when unique_violation then
    return jsonb_build_object('ok',false,'error','duplicate_evidence','message','نفس لينك الدليل مسجّل على بند تاني');
  end;
  insert into public.os_write_log(id, tbl, row_id, row_ref, action, actor_name, screen, changed, created_at)
  values (gen_random_uuid(),'pgos_issues',v_row.id::text,v_id,'update',v_actor,'os:evidence:close',
    jsonb_build_object('via','خانة الدليل في صفحة البند','evidence_url',v_url,'from',v_row.status_name,'to','Done','code_ref',v_code), now());
  return jsonb_build_object('ok',true,'identifier',v_id,'status','Done','evidence_url',v_url,'evidence_http_status',v_http);
end $function$
