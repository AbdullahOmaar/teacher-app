import { Link } from 'react-router-dom'
import { Card } from '../../components/ui/Card'
import { getLocale } from '../../i18n/locale'

/**
 * صفحة سياسة الخصوصية (مسار عام بلا تسجيل دخول — /privacy).
 *
 * المصدر: سلوك التطبيق نفسه وقت الكتابة، مش نص عام:
 *  - الحقول المخزنة مأخوذة من مخطط قاعدة البيانات (teachers, students,
 *    guardians, groups, sessions, attendance, enrollments, invoices,
 *    payments, assessments, activity_log, web_vitals, push_subscriptions).
 *  - مين بيشوف إيه: المدرس المالك، المساعدون بصلاحيات يحددها المدرس،
 *    ولي الأمر/الطالب عبر رمز بوابة مؤقت، وإدارة المنصة للدعم.
 *  - الحذف: حذف ناعم ٣٠ يوم ثم مسح نهائي (نص إعدادات الحذف نفسه).
 *  - التصدير: تصدير CSV موجود فعلاً في الإعدادات.
 *  - مفيش معالجة بطاقات: المدفوعات يسجّلها المدرس يدوياً.
 *
 * المالك وافق على النص في ١١ ديسمبر ٢٠٢٦ — الصفحة منشورة كسياسة رسمية.
 */

const CONTACT = 'mister.teachers.app@gmail.com'

function Section({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="mb-5">
      <h2 className="type-section m-0 mb-2">{title}</h2>
      <div className="text-[14px] leading-7 text-text space-y-2">{children}</div>
    </section>
  )
}

function Bullets({ items }: { items: string[] }) {
  return (
    <ul className="list-disc pr-5 pl-0 m-0 space-y-1">
      {items.map((i) => (
        <li key={i}>{i}</li>
      ))}
    </ul>
  )
}

function PrivacyAr() {
  return (
    <>
      <Section title="إيه البيانات اللي بنجمعها">
        <p className="m-0">بنجمع نوعين: بيانات حسابك، وبيانات الشغل اللي إنت بتدخّلها بنفسك.</p>
        <Bullets
          items={[
            'حساب المدرس: الاسم اللي بتكتبه، البريد الإلكتروني، رقم الموبايل (لو كتبته)، واسم المستخدم.',
            'بيانات شغلك: المجموعات، أسماء الطلاب وصفوفهم ومدارسهم وأرقام موبايلهم وملاحظات المستوى، بيانات ولي الأمر (الاسم والموبايل)، الحصص والحضور والغياب، الاشتراكات، الفواتير والمدفوعات، والتقييمات والامتحانات.',
            'بيانات تشغيلية: سجل للنشاط داخل حسابك (مين عمل إيه وامتى) عشان تقدر تراجع أي تغيير، وقياسات أداء الصفحات (سرعة التحميل) عشان نصلّح البطء.',
            'إشعارات المتصفح: لو فعّلت الإشعارات، بنخزّن معرّف جهاز الإشعار ومفاتيحه المشفّرة — بس علشان نوصّل الإشعار.',
          ]}
        />
        <p className="m-0">مش بنجمع بيانات دفع ببطاقات، ومفيش أي تتبع إعلاني جوه التطبيق.</p>
      </Section>
      <Section title="مين بيشوف إيه">
        <Bullets
          items={[
            'إنت (المدرس صاحب الحساب): كل بيانات حسابك.',
            'المساعدون اللي إنت تضيفهم بنفسك: بس في حدود الصلاحيات اللي إنت بتحددها لكل واحد (مثلاً إدارة الطلاب أو الفواتير).',
            'ولي الأمر: بيانات ابنه فقط، وفي حدود اللي إنت بتفعّله له في البوابة، عن طريق رابط/رمز مؤقت بينتهي بعد مدة.',
            'الطالب: بوابته الخاصة، وفي حدود اللي إنت بتفعّله.',
            'إدارة المنصة: وصول إداري محدود لأغراض الدعم وتفعيل الحسابات ومراجعة الأخطاء، مش للاطلاع على شغلك اليومي.',
          ]}
        />
        <p className="m-0">
          إحنا مش بنبيع بياناتك ولا بنشاركها مع أي طرف لأغراض دعائية، ومش بنستخدم بيانات طلابك لأي غرض غير
          تشغيل حسابك.
        </p>
      </Section>
      <Section title="فين البيانات بتتخزن">
        <Bullets
          items={[
            'قاعدة البيانات والمصادقة: Supabase (قاعدة بيانات مستضافة).',
            'واجهة التطبيق: Cloudflare Pages.',
            'رسائل البريد والواتساب: مزوّد بريد ومزوّد واتساب، بيشوفوا بريد/رقم المستلم ونص الرسالة فقط.',
            'إشعارات المتصفح: خدمة الإشعارات في متصفحك (Web Push).',
          ]}
        />
        <p className="m-0">
          منطقة استضافة قاعدة البيانات (الدولة/المنطقة) هتتحدد نهائيًا قبل الإطلاق، وهتُكتب هنا وقتها.
        </p>
      </Section>
      <Section title="مدة الاحتفاظ والحذف">
        <Bullets
          items={[
            'بياناتك بتفضل محفوظة طول ما حسابك شغال.',
            'لو حذفت حسابك: الدخول بيتقفل فورًا وبياناتك بتختفي من التطبيق، وتفضل محفوظة ٣٠ يوم (فرصة رجوع لو الحذف كان بالغلط عن طريق إدارة المنصة)، وبعدها بتتمسح نهائيًا.',
            'تقدر تحذف طالب أو مجموعة أو فاتورة بنفسك من التطبيق في أي وقت.',
          ]}
        />
      </Section>
      <Section title="حقوقك">
        <Bullets
          items={[
            'تعديل بيانات حسابك من الإعدادات.',
            'تصدير بياناتك: من الإعدادات فيه تصدير CSV لجداول شغلك (طلاب، مجموعات، حصص، حضور، فواتير، مدفوعات).',
            'حذف حسابك بنفسك من الإعدادات (حذف ناعم ٣٠ يوم زي ما فوق).',
            'أي طلب تاني (نسخة من بياناتك، تصحيح، حذف نهائي بدري): راسلنا على ' + CONTACT + '.',
          ]}
        />
      </Section>
      <Section title="بيانات الطلاب وأولياء الأمور">
        <p className="m-0">
          بيانات الطلاب بيُدخلها المدرس (أو ولي الأمر) لتشغيل الحساب. ولي الأمر يقدر يشوف بيانات ابنه من بوابة
          ولي الأمر بالرابط اللي المدرس يبعتهوله. لو ولي أمر عايز بيانات ابنه تتشال، يتواصل مع المدرس صاحب
          الحساب، وإحنا بنساعده في التنفيذ لو احتاج.
        </p>
      </Section>
      <Section title="الأمان">
        <p className="m-0">
          الوصول لبيانات كل مدرس محمي بجلسة دخول، وقاعدة البيانات مفعّل عليها عزل على مستوى الصف (Row Level
          Security) فمدرسش بيقدر يقرا بيانات مدرس تاني. كلمات المرور مش بتتخزن عندنا نصًا صريحًا، والمصادقة
          بتتم عبر Supabase Auth.
        </p>
      </Section>
      <Section title="تغييرات على السياسة">
        <p className="m-0">
          لو غيّرنا حاجة جوهرية هنا، هنقولها جوه التطبيق قبل ما تسري. تاريخ آخر تحديث مكتوب تحت.
        </p>
      </Section>
      <p className="text-muted text-[13px] m-0">
        للتواصل: <span dir="ltr">{CONTACT}</span> — آخر تحديث: ١١ ديسمبر ٢٠٢٦.
      </p>
    </>
  )
}

function PrivacyEn() {
  return (
    <div dir="ltr" className="text-left">
      <Section title="What we collect">
        <p className="m-0">Two kinds of data: your account data, and the work data you enter yourself.</p>
        <Bullets
          items={[
            'Teacher account: the display name you type, your email address, your phone number (if you add one), and your username.',
            'Your work data: groups, student names, grades, schools, phone numbers and level notes, guardian name and phone, sessions, attendance, enrolments, invoices and payments, assessments and exams.',
            'Operational data: an activity log inside your account (who did what, when) so you can review changes, and page performance measurements (load speed) so we can fix slowness.',
            'Browser push: if you enable notifications we store the push endpoint and its encrypted keys, only to deliver the notification.',
          ]}
        />
        <p className="m-0">We do not collect card payment data, and there is no advertising tracking inside the app.</p>
      </Section>
      <Section title="Who can see what">
        <Bullets
          items={[
            'You (the teacher who owns the account): all data in your account.',
            'Assistants you add yourself: only within the permissions you set for each one (for example students or invoices).',
            'Guardians: only their own child\'s data, only within what you enable in the portal, through a temporary link/code that expires.',
            'Students: their own portal, within what you enable.',
            'Platform administration: limited administrative access for support, account activation and error review — not to browse your day-to-day work.',
          ]}
        />
        <p className="m-0">
          We do not sell your data or share it with any third party for advertising, and we do not use your
          students' data for anything other than running your account.
        </p>
      </Section>
      <Section title="Where the data lives">
        <Bullets
          items={[
            'Database and authentication: Supabase (hosted Postgres).',
            'App front end: Cloudflare Pages.',
            'Email and WhatsApp messages: an email provider and a WhatsApp provider, which see only the recipient address/number and the message text.',
            'Browser push: your browser\'s push service (Web Push).',
          ]}
        />
        <p className="m-0">
          The database hosting region will be fixed before launch and written here at that point.
        </p>
      </Section>
      <Section title="Retention and deletion">
        <Bullets
          items={[
            'Your data is kept while your account is active.',
            'If you delete your account: sign-in stops immediately and your data disappears from the app, but it is kept for 30 days (a window to reverse it through platform administration), then permanently erased.',
            'You can delete a student, group or invoice yourself from the app at any time.',
          ]}
        />
      </Section>
      <Section title="Your rights">
        <Bullets
          items={[
            'Edit your account data from settings.',
            'Export your data: settings include CSV export of your tables (students, groups, sessions, attendance, invoices, payments).',
            'Delete your account yourself from settings (soft delete for 30 days as above).',
            'Any other request (a copy of your data, correction, earlier permanent deletion): email ' + CONTACT + '.',
          ]}
        />
      </Section>
      <Section title="Student and guardian data">
        <p className="m-0">
          Student data is entered by the teacher (or the guardian) to run the account. A guardian can see their
          child's data through the guardian portal using the link the teacher sends. If a guardian wants their
          child's data removed, they contact the teacher who owns the account, and we help carry it out if needed.
        </p>
      </Section>
      <Section title="Security">
        <p className="m-0">
          Access to each teacher's data is protected by a signed-in session, and the database has row-level
          security enabled so one teacher cannot read another teacher's data. Passwords are not stored in plain
          text with us; authentication runs through Supabase Auth.
        </p>
      </Section>
      <Section title="Changes to this policy">
        <p className="m-0">
          If we change something material here, we will say so inside the app before it takes effect. The last
          updated date is below.
        </p>
      </Section>
      <p className="text-muted text-[13px] m-0">
        Contact: {CONTACT} — last updated: 11 December 2026.
      </p>
    </div>
  )
}

export function PrivacyPage() {
  const ar = getLocale() !== 'en'
  return (
    <div className="min-h-screen bg-bg text-text">
      <div className="mx-auto w-full max-w-[760px] px-4 py-10">
        <h1 className="type-screen m-0 mb-1">{ar ? 'سياسة الخصوصية' : 'Privacy policy'}</h1>
        <p className="text-muted text-[13.5px] mt-1 mb-5">
          {ar ? 'إيه اللي بنجمعه، مين بيشوفه، وإزاي يتمسح.' : 'What we collect, who sees it, and how it gets deleted.'}
        </p>
        <Card>{ar ? <PrivacyAr /> : <PrivacyEn />}</Card>
        <p className="text-center mt-5 mb-0">
          <Link to="/login" className="text-primary font-bold text-[14px]">
            {ar ? 'رجوع لتسجيل الدخول' : 'Back to sign in'}
          </Link>
        </p>
      </div>
    </div>
  )
}
