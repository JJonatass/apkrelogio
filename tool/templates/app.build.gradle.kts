plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "br.com.cuidatech"
    compileSdk = maxOf(flutter.compileSdkVersion, 35)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }

    defaultConfig {
        applicationId = "br.com.cuidatech"
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "device"
    productFlavors {
        create("phone") {
            dimension = "device"
            resValue("string", "app_name", "CuidaTech")
        }
        // Segunda versão: o próprio celular do idoso detecta a queda (sem relógio).
        create("solo") {
            dimension = "device"
            applicationIdSuffix = ".solo"
            resValue("string", "app_name", "CuidaTech Queda")
        }
        create("watch") {
            dimension = "device"
            minSdk = 30 // Wear OS 3+
            applicationIdSuffix = ".watch"
            resValue("string", "app_name", "CuidaTech Relógio")
        }
    }

    // O "solo" reaproveita o serviço de detecção do relógio (src/watch/kotlin), sem o manifest do relógio.
    sourceSets {
        getByName("solo") { java.srcDir("src/watch/kotlin") }
    }

    // Assinatura de release: só usada se as variáveis de ambiente existirem (o workflow as cria a partir dos secrets).
    val ksFile = System.getenv("KEYSTORE_FILE")
    signingConfigs {
        if (ksFile != null) {
            create("release") {
                storeFile = file(ksFile)
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KEY_ALIAS")
                keyPassword = System.getenv("KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        release {
            signingConfig = if (ksFile != null) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
        }
    }
}

flutter { source = "../.." }

dependencies {
    for (f in listOf("watch", "solo")) {
        add("${f}Implementation", "androidx.health:health-services-client:1.0.0")
        add("${f}Implementation", "androidx.security:security-crypto:1.1.0-alpha06")
        add("${f}Implementation", "org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
        add("${f}Implementation", "org.jetbrains.kotlinx:kotlinx-coroutines-guava:1.8.1")
        add("${f}Implementation", "androidx.core:core-ktx:1.13.1")
    }
    "testWatchImplementation"("junit:junit:4.13.2")
    "testWatchImplementation"("org.json:json:20231013")
}
