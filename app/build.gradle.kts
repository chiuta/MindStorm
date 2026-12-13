plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "tf.trom.mindstorm"
    compileSdk = 35

    defaultConfig {
        applicationId = "tf.trom.mindstorm"
        minSdk = 30
        targetSdk = 35
        versionCode = 2
        versionName = "0.2.0"
        // Vosk aduce biblioteci native: păstrăm doar arhitecturile telefoanelor reale (+ emulator x86_64).
        externalNativeBuild {
            cmake {
                // Whisper (whisper.cpp) doar pe arm64 și x86_64; pe armeabi-v7a rămân Vosk și recunoașterea telefonului.
                abiFilters("arm64-v8a", "x86_64")
                arguments("-DANDROID_STL=c++_static", "-DCMAKE_BUILD_TYPE=Release")
            }
        }
        ndk { abiFilters += listOf("arm64-v8a", "armeabi-v7a", "x86_64") }
    }

    // Semnare release: DOAR din variabile de mediu (MINDSTORM_KEYSTORE, MINDSTORM_STORE_PASS, MINDSTORM_KEY_PASS, MINDSTORM_KEY_ALIAS).
    // Fără ele, build-ul se semnează cu cheia debug Android și iese ca "mindstorm-test-INSECURE.apk":
    // nu se instalează peste o versiune publicată și nu se distribuie. Nicio cheie nu este păstrată în repo.
    val ksPath: String? = System.getenv("MINDSTORM_KEYSTORE")
    val ksStorePass: String? = System.getenv("MINDSTORM_STORE_PASS")
    val ksKeyPass: String? = System.getenv("MINDSTORM_KEY_PASS")
    val ksAlias: String? = System.getenv("MINDSTORM_KEY_ALIAS")
    val hasReleaseKey = !ksPath.isNullOrBlank() && file(ksPath).isFile &&
        !ksStorePass.isNullOrEmpty() && !ksKeyPass.isNullOrEmpty() && !ksAlias.isNullOrBlank()

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(ksPath!!)
                storePassword = ksStorePass
                keyAlias = ksAlias
                keyPassword = ksKeyPass
            }
        }
    }

    testOptions { unitTests.isReturnDefaultValues = true }

    buildTypes {
        release {
            // JNA (folosit de Vosk) se strică ușor la minificare; păstrăm APK-ul nemicșorat în 0.1.
            isMinifyEnabled = false
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
        }
    }

    if (!hasReleaseKey) {
        applicationVariants.all {
            if (buildType.name == "release") {
                outputs.all {
                    (this as com.android.build.gradle.internal.api.BaseVariantOutputImpl).outputFileName =
                        "mindstorm-test-INSECURE.apk"
                }
            }
        }
    }

    packaging { jniLibs { useLegacyPackaging = true } }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }

    // whisper.cpp (MIT), compilat din src/main/cpp pentru motorul Whisper.
    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.12.01"))
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.documentfile:documentfile:1.0.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    // Recunoaștere vocală offline (Apache-2.0).
    implementation("net.java.dev.jna:jna:5.13.0@aar")
    implementation("com.alphacephei:vosk-android:0.3.47")

    testImplementation("junit:junit:4.13.2")
    // org.json real pentru testele pe JVM (android.jar conține doar stub-uri).
    testImplementation("org.json:json:20240303")
}
