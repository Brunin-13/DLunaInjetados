import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.producao_calcados"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    // Chave de assinatura de release. O arquivo `android/key.properties` e o
    // keystore não entram no Git (veja .gitignore). Build de release sem essa
    // chave falha de propósito: um APK assinado com a chave de debug não
    // instala por cima do app real e não prova de onde veio. O build de debug
    // continua funcionando sem keystore.
    val arquivoChave = rootProject.file("key.properties")
    val chaveRelease = Properties().apply {
        if (arquivoChave.exists()) {
            arquivoChave.inputStream().use { load(it) }
        }
    }
    val keystoreRelease = chaveRelease.getProperty("storeFile")
        ?.let { file(it) }
    val chaveCompleta = arquivoChave.exists() &&
        keystoreRelease?.exists() == true
    val pediuRelease = gradle.startParameter.taskNames.any {
        it.contains("release", ignoreCase = true)
    }

    if (pediuRelease && !chaveCompleta) {
        throw GradleException(
            "Build de release sem chave de assinatura. Crie " +
                "android/key.properties e o keystore antes de publicar " +
                "(veja o README). Para testar sem assinar, use --debug."
        )
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.producao_calcados"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Mantém apenas os idiomas usados pelo app e pelo Flutter, removendo
        // traduções de bibliotecas que não são necessárias no APK.
        resourceConfigurations.addAll(listOf("pt", "en"))
    }

    signingConfigs {
        if (chaveCompleta) {
            create("release") {
                keyAlias = chaveRelease.getProperty("keyAlias")
                keyPassword = chaveRelease.getProperty("keyPassword")
                storeFile = keystoreRelease
                storePassword = chaveRelease.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (chaveCompleta) {
                signingConfigs.getByName("release")
            } else {
                null
            }
            // O ML Kit usa reflexão; as regras de keep ficam em
            // proguard-rules.pro. Se a leitura de imagem falhar no release,
            // confira essas regras antes de desligar o R8 novamente.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    // O lint de release quebra com "NoSuchMethodError: List.removeLast" ao
    // analisar o plugin image_picker quando o Gradle usa um JDK 17.
    // Como o lint não participa do APK gerado, ele fica desativado no release.
    lint {
        checkReleaseBuilds = false
        abortOnError = false
        checkDependencies = false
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
