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
        versionCode = 1
        versionName = "0.1.0"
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

    // Semnare stabilă: actualizările se instalează peste versiunea veche doar dacă cheia rămâne aceeași.
    // Cheia proprie: MINDSTORM_KEYSTORE (cale), MINDSTORM_STORE_PASS, MINDSTORM_KEY_PASS, MINDSTORM_KEY_ALIAS;
    // altfel se folosește tools/mindstorm-public.jks (cheie publică, doar pentru sideload).
    signingConfigs {
        create("mindstorm") {
            storeFile = file(System.getenv("MINDSTORM_KEYSTORE") ?: "../tools/mindstorm-public.jks")
            storePassword = System.getenv("MINDSTORM_STORE_PASS") ?: "mindstorm-public"
            keyAlias = System.getenv("MINDSTORM_KEY_ALIAS") ?: "mindstorm"
            keyPassword = System.getenv("MINDSTORM_KEY_PASS") ?: "mindstorm-public"
        }
    }

    testOptions { unitTests.isReturnDefaultValues = true }

    buildTypes {
        release {
            // JNA (folosit de Vosk) se strică ușor la minificare; păstrăm APK-ul nemicșorat în 0.1.
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("mindstorm")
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
