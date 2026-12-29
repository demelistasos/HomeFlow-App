import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Υπογραφή της έκδοσης: από το android/key.properties (δεν ανεβαίνει στο GitHub) ή από τα secrets του GitHub.
// Ίδιο κλειδί σε κάθε έκδοση, ώστε η νέα να μπαίνει πάνω από την παλιά χωρίς να χάνονται τα δεδομένα.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasKey = keyProps.getProperty("storeFile") != null

// Έκδοση για το Google Play (--dart-define=PLAY=true). Το Flutter περνάει τα dart-define εδώ σε base64, με κόμματα.
val play = (project.findProperty("dart-defines") as String?).orEmpty().split(",").filter { it.isNotBlank() }
    .any { String(Base64.getDecoder().decode(it)) == "PLAY=true" }
if (play && !hasKey) throw GradleException("Η έκδοση για το Google Play θέλει το κανονικό κλειδί: λείπει το android/key.properties")

android {
    namespace = "com.demelistasos.homeflow"
    compileSdk = 37 // οι βιβλιοθήκες (androidx.core 1.19) το απαιτούν
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // για τις προγραμματισμένες ειδοποιήσεις (flutter_local_notifications)
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Στο Play έχει δικό της μόνιμο όνομα, ώστε να μπαίνει δίπλα στις εκδόσεις εκτός Play. ΔΕΝ αλλάζει μετά το πρώτο ανέβασμα.
        applicationId = if (play) "com.demelistasos.nikonomy" else "com.demelistasos.homeflow"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasKey) {
            create("release") {
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Χωρίς κλειδί (π.χ. δοκιμή στον υπολογιστή) υπογράφεται με το κλειδί δοκιμών
            signingConfig = if (hasKey) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
