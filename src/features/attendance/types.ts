import type { AttendanceStatus } from '../../types/database'

/** قيمة حضور طالب في حصة — صف واحد في attendance يجمع الحالة + الواجب + التمييز.
 *  في وحدة محايدة (PR-10): كانت في api.ts وofflineQueue يستوردها نوعاً
 *  بينما api يستورد isNetworkFailure منه — دائرة النوع الوحيدة في src. */
export interface AttendanceValue {
  status: AttendanceStatus | null
  homework_done: boolean
  starred: boolean
}
