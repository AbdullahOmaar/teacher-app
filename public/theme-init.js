// تهيئة الثيم قبل أول رسم (إصلاح QA الخطوة 14): خطاف useTheme راكب
      // داخل AppShell فقط، فالصفحات العامة (الدخول/البوابة) كانت تظهر
      // بالفاتح دائماً مهما كان الثيم المحفوظ أو النظامي. نفس منطق
      // resolveDark في src/hooks/useTheme.ts ونفس مفتاح التخزين حرفياً،
      // وبلا وميض لأنها تعمل قبل تصيير أي محتوى.
      try {
        var savedTheme = localStorage.getItem('teacher-app-theme')
        var prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches
        document.documentElement.dataset.theme =
          savedTheme === 'dark' || (savedTheme !== 'light' && prefersDark) ? 'dark' : 'light'
        // مرآة إظهار الماسكوت (0028): يكتبها التطبيق عند كل قراءة/حفظ
        // لإعداد «إظهار دُفّي» (useMascotVisible) — قراءتها هنا قبل أول
        // رسم تجعل سبلاش الإقلاع يختار لوجو الكتاب بدل دُفّي بلا وميض
        // عندما أوقف المالك الماسكوت.
        if (localStorage.getItem('teacher-app-show-mascot') === '0') {
          document.documentElement.dataset.mascot = 'off'
        }
        // لغة العرض (MR-D65): نفس منطق الثيم — ضبط lang/dir قبل أول
        // رسم من مفتاح i18n/locale نفسه حتى لا يومض الاتجاه الخاطئ
        // على أي سطح (سبلاش/دخول/بوابات) عند لغة إنجليزية محفوظة.
        if (localStorage.getItem('teacher-app-locale') === 'en') {
          document.documentElement.lang = 'en'
          document.documentElement.dir = 'ltr'
        }
      } catch (e) {
        /* بلا وصول للتخزين: يبقى الافتراضي الفاتح من CSS */
      }
