import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Push con Firebase Cloud Messaging: descarga google-services.json de la consola de Firebase
// (app Android con el paquete pe.glpcontrol.glp_control) y ponlo en esta carpeta.
// Sin él la app compila igual y recibe las notificaciones al sincronizar.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Clave para firmar la versión que se instala en los celulares: android/key.properties
// (no se sube al repositorio; ver app/README.md). Sin ella el APK de publicación no se compila,
// salvo que se pida a propósito uno de prueba con GLP_FIRMA_DEPURACION=1.
val propiedadesFirma = Properties().apply {
    val archivo = rootProject.file("key.properties")
    if (archivo.exists()) archivo.inputStream().use { load(it) }
}
val conFirmaPropia = propiedadesFirma.getProperty("storeFile") != null
val firmaDePrueba = System.getenv("GLP_FIRMA_DEPURACION") == "1"

// HTTP sin cifrar: solo en depuración, o en un APK de prueba con GLP_PERMITIR_HTTP=1
// (servidor en la red local). En producción el servidor va detrás de HTTPS.
val permitirHttp = System.getenv("GLP_PERMITIR_HTTP") == "1"

android {
    namespace = "pe.glpcontrol.glp_control"
    // flutter_local_notifications necesita compileSdk 37 o superior.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Requerido por flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "pe.glpcontrol.glp_control"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        manifestPlaceholders["permitirHttp"] = permitirHttp.toString()
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (conFirmaPropia) {
            create("publicacion") {
                storeFile = rootProject.file(propiedadesFirma.getProperty("storeFile"))
                storePassword = propiedadesFirma.getProperty("storePassword")
                keyAlias = propiedadesFirma.getProperty("keyAlias")
                keyPassword = propiedadesFirma.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        getByName("debug") {
            manifestPlaceholders["permitirHttp"] = "true"
        }
        release {
            signingConfig = when {
                conFirmaPropia -> signingConfigs.getByName("publicacion")
                firmaDePrueba -> signingConfigs.getByName("debug")
                else -> null
            }
        }
    }
}

// Sin clave propia no se compila el APK de publicación: así no se reparte por error uno
// firmado con la clave de depuración (que no se puede actualizar con la clave definitiva).
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        if (!conFirmaPropia && !firmaDePrueba) {
            throw GradleException(
                "Falta android/key.properties con la clave para firmar el APK de publicación " +
                    "(ver app/README.md, «Firmar el APK»). Para un APK de prueba firmado con la clave " +
                    "de depuración: GLP_FIRMA_DEPURACION=1 flutter build apk --release",
            )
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
