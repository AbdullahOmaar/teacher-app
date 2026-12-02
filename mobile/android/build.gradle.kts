allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// إصلاح جذري (flutter-check — ‏FilePickerPlugin cannot find symbol):
// ‏file_picker 11.0.3‎ لا يطبّق إضافة Kotlin في وحدته إلا عندما يكون
// ‏AGP < 9‎، مفترضًا أنّ ‏AGP ≥ 9‎ يعني «built-in Kotlin» مفعّلًا — وهذا
// المشروع يعطّله صراحةً (‏android.builtInKotlin=false‎ في
// ‏gradle.properties‎ لتوافق باقي الإضافات)، فلا تُترجم مصادر Kotlin في
// وحدة ‏file_picker‎ أبدًا ويغيب ‏FilePickerPlugin‎ عن مسار ترجمة التطبيق.
// نطبّق الإضافة هنا من جهة التطبيق بعد تقييم الوحدة (الترتيب القياسي:
// ‏AGP‎ ثم ‏KGP‎) — وهو نفس منطق الإصلاح الرسمي اللاحق داخل
// ‏android_file_picker‎ (يفحص ‏android.builtInKotlin‎ فعليًا).
// يُحذف هذا البلوك عند ترقية ‏file_picker‎ إلى الخطّ المتّحد (≥12) —
// الترقية محجوبة الآن بتعارض ‏win32‎: كلّ إصدارات ‏windows_file_picker‎
// تشترط ‏win32 ^6.3.0‎ بينما ‏device_info_plus‎ و‏share_plus‎ و
// ‏flutter_secure_storage_windows‎ عند ‏win32 ^5.x‎ في الشجرة الحالية.
subprojects {
    if (name == "file_picker") {
        afterEvaluate {
            if (!pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
                pluginManager.apply("org.jetbrains.kotlin.android")
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
