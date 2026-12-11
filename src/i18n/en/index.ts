/**
 * قاموس الإنجليزية (MR-D65) — مرآة بنيوية لقاموس العربية:
 * نفس المفاتيح حرفياً (بوابة التكافؤ في scripts/check-i18n.mjs
 * والاختبارات تثبّت ذلك). المصدر: ملف ARB الإنجليزي للموبايل
 * حيث وُجد المقابل، وترجمة بنفس سجلّه لباقي المفاتيح.
 */

import { common } from './common'
import { shell } from './shell'
import { notifications } from './notifications'
import { home } from './home'
import { atrisk } from './atrisk'
import { analytics } from './analytics'
import { students } from './students'
import { invoices } from './invoices'
import { activity } from './activity'
import { money } from './money'
import { components } from './components'
import { auth } from './auth'
import { attendance } from './attendance'
import { homework } from './homework'
import { exams } from './exams'
import { enrol } from './enrol'
import { centre } from './centre'
import { portal } from './portal'
import { studentPortal } from './studentPortal'
import { grades } from './grades'
import { groups } from './groups'
import { schedule } from './schedule'
import { settings } from './settings'
import { paymentProofs } from './paymentProofs'
import { assistant } from './assistant'
import { feedback } from './feedback'
import { platformAdmin } from './platformAdmin'
import { planFeatures } from './planFeatures'
import { support } from './support'
import { errorLog } from './errorLog'
import { format } from './format'
import { mascot } from './mascot'
import { profile } from './profile'
import { whatsNew } from './whatsNew'
import { quran } from './quran'
import { legal } from './legal'
import type { Dict } from '../dict'

export const en: Dict = {
  common,
  shell,
  notifications,
  home,
  atrisk,
  analytics,
  students,
  invoices,
  activity,
  money,
  components,
  auth,
  attendance,
  homework,
  exams,
  enrol,
  centre,
  portal,
  studentPortal,
  grades,
  groups,
  schedule,
  settings,
  paymentProofs,
  assistant,
  feedback,
  platformAdmin,
  planFeatures,
  support,
  errorLog,
  format,
  mascot,
  profile,
  whatsNew,
  quran,
  legal,
}
