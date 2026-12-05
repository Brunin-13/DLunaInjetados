import java.util.Properties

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
    // keystore não entram no Git (veja .gitignore). Sem ele, o build de
    // release cai na chave de debug para não travar o desenvolvimento.
    val arquivoChave = rootProject.file("key.properties")
    val chaveRelease = Properties().apply {
        if (arquivoChave.exists()) {
            arquivoChave.inputStream().use { load(it) }
        }
    }
    val temChaveRelease = arquivoChave.exists()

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
        if (temChaveRelease) {
            create("release") {
                keyAlias = chaveRelease.getProperty("keyAlias")
                keyPassword = chaveRelease.getProperty("keyPassword")
                storeFile = file(chaveRelease.getProperty("storeFile"))
                storePassword = chaveRelease.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (temChaveRelease) {
                signingConfigs.getByName("release")
            } else {
                // Sem chave própria (ex.: clone novo): usa debug temporariamente.
                signingConfigs.getByName("debug")
            }
            // O ML Kit (leitura de imagem) usa reflexão. Com o R8 ligado, o
            // release quebra com NullPointerException em processImage. Mantenha
            // desligado até validar as regras de keep em proguard-rules.pro.
            isMinifyEnabled = false
            isShrinkResources = false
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
