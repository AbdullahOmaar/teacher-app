import defaultTeacherAvatar from '../assets/default-teacher-avatar.svg'

/**
 * الصورة الافتراضية المصمّمة لأفاتار المدرّس (قرار مالك 2026-12-02 —
 * MR-D79): عند غياب الصورة الشخصية للمدرّس (أو سقوطها بحارس MR-D52)
 * تُعرض هذه الصورة في كل أسطح أفاتار المدرّس (شريط التطبيق، الشريط
 * الجانبي، ترويسة الملف، تبويب المنشورات، رسائل المساعد) بدل حرف
 * الاسم. أصل SVG ثابت بلونَي الهوية (نيلي ‎#4f46e5‎ على ‎#eef2ff‎)
 * بلا أي مصدر خارجي. أفاتار الطلاب (components/ui/Avatar) خارج هذا
 * النطاق ويبقى بحرف الاسم كما هو.
 */
export const DEFAULT_TEACHER_AVATAR_SRC: string = defaultTeacherAvatar
