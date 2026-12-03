import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// توقيع الإنتاج (موجة-0 #1 — SEC-01/STORE-01): بيانات التوقيع الحقيقية
// تعيش في android/key.properties — ملف خارج الشجرة ومُتجاهَل في git
// (android/.gitignore) — ولا تدخل الريبو أبدًا. إنشاء الـkeystore نفسه
// وكلمات سره خطوة مالك وتُحفظ في الخزنة الآمنة؛ هنا التوصيل فقط.
// القالب الموثّق: android/key.properties.template.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
    // ملف موجود ناقص = خطأ صريح من لحظة الإعداد (رسالة واضحة بدل فشل
    // توقيع غامض في آخر البناء).
    for (requiredKey in listOf("storeFile", "storePassword", "keyAlias", "keyPassword")) {
        require(keystoreProperties.getProperty(requiredKey) != null) {
            "key.properties موجود لكن المفتاح «$requiredKey» ناقص — " +
                "قارن android/key.properties.template وأكمل القيم."
        }
    }
}

android {
    namespace = "co.automation3a.mister"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "co.automation3a.mister"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        // مثبّت صراحة (STORE-03): متطلب Play الحالي ≥35 (من أغسطس 2025)
        // و≥36 من أغسطس 2026. القيمة 36 تساوي افتراضي Flutter 3.50
        // (flutter.targetSdkVersion) حرفيًا فلا تغيير سلوكيًا اليوم —
        // التثبيت يمنع انحراف الرقم مع اختلاف نسخة فلاتر عند أي بنّاء.
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // فلافيورز البيئة الرسمية: dev (الديمو) / prod (البرودكشن).
    // ‏dev بهوية منفصلة (.dev + اسم «مستر Dev») حتى لا يُخلط بين بناء
    // ديمو وبناء برودكشن على الهاتف نفسه؛ ‏prod = الهوية الحالية حرفيًا.
    flavorDimensions += "env"

    productFlavors {
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            manifestPlaceholders["appLabel"] = "مستر Dev"
        }
        create("prod") {
            dimension = "env"
            manifestPlaceholders["appLabel"] = "مستر"
        }
    }

    signingConfigs {
        // تُنشأ فقط عند وجود key.properties — غيابها لا يكسر أي مهمة
        // (analyze/test/debug وبناء CI الدخاني بنكهة dev لا يلمسونها).
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                // سقوط مؤقت مقصود لبناء dev/CI الدخاني فقط. بناء prod
                // الحقيقي بلا key.properties يفشل صراحةً بحارس المهام
                // تحت — لا يخرج أبدًا موقّعًا بمفتاح debug.
                signingConfigs.getByName("debug")
            }
        }
    }
}

// حارس النشر: أي مهمة تجميع/تحزيم/تغليف release بنكهة prod بلا
// key.properties = فشل فوري برسالة واضحة، قبل إنتاج أي مخرَج.
// نكهة dev (بناء CI الدخاني) وبقية المهام لا تتأثر إطلاقًا.
afterEvaluate {
    tasks.matching { task ->
        (task.name.startsWith("assemble") ||
            task.name.startsWith("bundle") ||
            task.name.startsWith("package")) &&
            task.name.contains("ProdRelease")
    }.configureEach {
        doFirst {
            if (!keystorePropertiesFile.exists()) {
                throw GradleException(
                    "بناء إنتاج (prod release) مرفوض: ملف التوقيع " +
                        "android/key.properties غير موجود. أنشئ الـkeystore " +
                        "(خطوة مالك — القيم في الخزنة) ثم انسخ " +
                        "android/key.properties.template إلى key.properties " +
                        "واملأه. ممنوع نشر بناء موقّع بمفتاح debug."
                )
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
