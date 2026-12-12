# توقيع APK — الحالة والمطلوب

## الحالة الحالية

- `.github/workflows/flutter-apk.yml` بيبني APK بـ `--release` لكن **موقّع بمفتاح debug**، لأن `android/key.properties` مش موجود في الريبو و`android/app/build.gradle.kts` بيقع على مفتاح debug في الحالة دي. نكهة `prod` محمية بحارس بيفشل صراحةً، فمفيش نسخة prod بتطلع من غير توقيع حقيقي.
- الملف المنشور على فرع `apk` (`mister-flutter-dev.apk`) شهادته `CN=Android Debug`. بيتحمّل ويتنصب للتجربة على أي موبايل، لكنه **مش صالح لـGoogle Play ولا للتوزيع على المدرسين**، وأي نسخة موقّعة بمفتاح تاني مش هتتنصب فوقه.

## المطلوب قبل أول نسخة حقيقية

1. مفتاح واحد للتطبيق (keystore)، **مايتحفظش في الريبو أبداً**:

   ```
   keytool -genkeypair -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

2. تحويله لصيغة base64 عشان يتحفظ كسر:

   ```
   base64 -w0 upload-keystore.jks
   ```

3. أربعة أسرار في Settings ← Secrets and variables ← Actions:

   | السر | القيمة |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | ناتج الخطوة ٢ |
   | `ANDROID_KEYSTORE_PASSWORD` | كلمة سر الـkeystore |
   | `ANDROID_KEY_ALIAS` | `upload` |
   | `ANDROID_KEY_PASSWORD` | كلمة سر المفتاح |

4. في الـworkflow: تفك الـbase64 لـ`android/app/upload-keystore.jks`، تكتب `android/key.properties` من الأسرار قبل البناء، وتشيل الملفين بعد البناء (`if: always()`).

5. تأكد إن `mobile/android/key.properties` و`*.jks` و`*.keystore` في `.gitignore` قبل أول دفع.

## قواعد

- الأسرار بتتضاف من واجهة GitHub بإيد مالك الحساب. مفيش كلمة سر أو مفتاح بيتبعت في محادثة، ولا في كوميت، ولا في ملف — الملف ده فيه أسماء الأسرار بس.
- أي خطوة بتطلب كلمة سر أو 2FA أثناء التنفيذ = وقوف ومراجعة، مش استمرار.
- ضياع الـkeystore معناه إن التطبيق مش هيقدر يتحدّث على Play بعد كده. احتفظ بنسخة منه ومن كلماته في مكان آمن.
- تغيير المفتاح معناه إن أي نسخة debug متثبتة عند حد لازم تتشال الأول، لأن التحديث بتوقيع مختلف بيترفض.
