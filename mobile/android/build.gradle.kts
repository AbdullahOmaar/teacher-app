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
// نطبّق الإضافة هنا من جهة التطبيق أثناء تهيئة الوحدة (لا ‏afterEvaluate‎ —
// ‏KGP 2.x‎ يرفض البدء في حالة ‏EXECUTING‎) — وهو نفس منطق الإصلاح الرسمي
// اللاحق داخل ‏android_file_picker‎ (يفحص ‏android.builtInKotlin‎ فعليًا).
// يُحذف هذا البلوك عند ترقية ‏file_picker‎ إلى الخطّ المتّحد (≥12) —
// الترقية محجوبة الآن بتعارض ‏win32‎: كلّ إصدارات ‏windows_file_picker‎
// تشترط ‏win32 ^6.3.0‎ بينما ‏device_info_plus‎ و‏share_plus‎ و
// ‏flutter_secure_storage_windows‎ عند ‏win32 ^5.x‎ في الشجرة الحالية.
subprojects {
    if (name == "file_picker" &&
        !pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
        pluginManager.apply("org.jetbrains.kotlin.android")
        // نفس الفرع المعطّل في ملف الحزمة كان يضبط أيضًا ‏jvmTarget = 17‎
        // عبر ‏kotlinOptions‎ — بدونه يأخذ ‏KGP‎ هدف الـ‏JDK‎ الجاري (25)
        // فيتعارض مع ‏compileOptions‎ ‏(17)‎ في وحدة ‏file_picker‎ نفسها.
        extensions.configure<org.jetbrains.kotlin.gradle.dsl.KotlinAndroidExtension> {
            compilerOptions.jvmTarget.set(
                org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
