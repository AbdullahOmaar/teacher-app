-- OS-64 — سحب SELECT على 20 جدول في مستر برودكشن من دور anon
-- القياس 2026-12-24: RLS مفعّل على 101/101 جدول · صفر policy معمولة لـanon ·
-- العشرين بيرجعوا صفر صفوف لـanon دلوقتي (اختبار REST بمفتاح anon).
-- المنحة نفسها هي الدين: أول policy permissive على واحد منهم تفتح الداتا.
-- الرجوع: grant select on table public.<name> to anon;
revoke select on table public._backup_e2e_20261211 from anon;
revoke select on table public._backup_enrollments_20261211 from anon;
revoke select on table public._backup_groups_20261211 from anon;
revoke select on table public._backup_invoices_20261211 from anon;
revoke select on table public._backup_member_has_permission_20261211 from anon;
revoke select on table public._backup_teacher_members_20261211 from anon;
revoke select on table public.backup_runs from anon;
revoke select on table public.backup_watched_sources from anon;
revoke select on table public.device_push_tokens from anon;
revoke select on table public.exam_start_throttle from anon;
revoke select on table public.guardian_notification_deliveries from anon;
revoke select on table public.platform_indicators_cache from anon;
revoke select on table public.portal_identities from anon;
revoke select on table public.portal_identity_links from anon;
revoke select on table public.portal_sessions from anon;
revoke select on table public.teacher_feature_seen from anon;
revoke select on table public.teacher_whatsapp_config from anon;
revoke select on table public.teacher_whatsapp_templates from anon;
revoke select on table public.whatsapp_message_log from anon;
revoke select on table public.whatsapp_recovery_codes from anon;
