import { ar } from './ar'

/** صيغ الجمع الست لفئات CLDR العربية (zero/one/two/few/many/other) */
interface PluralForms {
  zero?: string
  one?: string
  two?: string
  few?: string
  many?: string
  other: string
}

/** قيمة رسالة: نص مباشر أو صيغ جمع تُختار بـ Intl.PluralRules */
export type Msg = string | PluralForms

/**
 * شكل أي قاموس لغة: بنية `ar` نفسها لكن بقيم رسائل موسّعة — فالقاموس
 * العربي مبني `as const` (قيم حرفية)، وأي قاموس ثانٍ (en) يجب أن يطابق
 * البنية مفتاحاً بمفتاح مع حرية النص. فحص التطابق وقت الترجمة عبر
 * إسناد القاموس الثاني لهذا النوع + اختبار تكافؤ المفاتيح في
 * locale.test.ts + بوابة check-i18n الموسّعة.
 */
export type Dict = DeepMsg<typeof ar>

type DeepMsg<T> = {
  [K in keyof T]: T[K] extends string
    ? Msg
    : T[K] extends PluralForms
      ? PluralForms
      : T[K] extends Record<string, unknown>
        ? DeepMsg<T[K]>
        : T[K]
}

/** كل مسارات المفاتيح المنقّطة في القاموس (مشتقة من بنيته فعلياً) */
export type I18nKey = DotPaths<typeof ar>

type DotPaths<T, Prefix extends string = ''> = {
  [K in keyof T & string]: T[K] extends Msg
    ? `${Prefix}${K}`
    : T[K] extends Record<string, unknown>
      ? DotPaths<T[K], `${Prefix}${K}.`>
      : never
}[keyof T & string]

/** وسائط الاستيفاء: {name} في النص تُستبدل من هنا — count للجمع */
export type Params = Record<string, string | number>
