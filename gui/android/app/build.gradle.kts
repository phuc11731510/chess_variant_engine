plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.chaquo.python")
}

android {
    namespace = "vn.fairyzero.xem"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Xem ván của dữ liệu huấn luyện FairyZero trên Android.
        applicationId = "vn.fairyzero.xem"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // minSdk 24: engine .so cross-compile voi aarch64-linux-android24-clang;
        // libonnxruntime.so toi thieu API21 -> 24 la an toan.
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Chi co .so arm64-v8a (jniLibs); gioi han ABI cho khop & APK gon.
        ndk {
            abiFilters += "arm64-v8a"
        }
    }

    // Hai app từ cùng mã (`flutter build apk --flavor <tên>`; Dart đọc tên qua appFlavor, main.dart):
    //  * xem: xem ván dữ liệu huấn luyện của vòng lặp Termux (máy bảng), vn.fairyzero.xem như trước;
    //  * gui: FairyZero như trên máy tính (Kho mạng, xem tự đấu, chơi với máy; mạng chạy GPU + CPU), vn.fairyzero.gui.
    buildFeatures {
        resValues = true   // app_name của từng flavor (AndroidManifest android:label)
    }
    flavorDimensions += "app"
    productFlavors {
        create("xem") {
            dimension = "app"
            applicationId = "vn.fairyzero.xem"
            resValue("string", "app_name", "FairyZero Xem ván")
        }
        create("gui") {
            dimension = "app"
            applicationId = "vn.fairyzero.gui"
            resValue("string", "app_name", "FairyZero")
        }
    }

    // Chỉ arm64 (ndk.abiFilters không lọc .so của các gói Maven như LiteRT): bỏ bản armeabi-v7a / x86 / x86_64 của chúng.
    packaging {
        jniLibs {
            excludes += listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// Python trong app (Chaquopy, thư viện chuẩn, không pip): mỗi ván một thế khởi đầu mới của chính
// custom_engine/python/sinh_the_khoi_dau*.py (+ luat_py.py), gọi từ MainActivity.randomStartFen. Chỉ chép bốn tệp
// đó (thư mục python/ còn mã huấn luyện, dữ liệu kiểm), mỗi lần build lấy bản mới nhất.
val fzPython = layout.buildDirectory.dir("fz_python")
val chepPython by tasks.registering(Sync::class) {
    from("../../../custom_engine/python") {
        include("sinh_the_khoi_dau.py", "sinh_the_khoi_dau_ma.py", "sinh_the_khoi_dau_cu.py", "luat_py.py")
    }
    into(fzPython)
}
chaquopy {
    sourceSets {
        getByName("main") { setSrcDirs(listOf(fzPython.get().asFile)) }
    }
}
// Chaquopy đọc thư mục trên lúc build; phải chép Python trước, nếu không app.imy rỗng (điện thoại
// không sinh được thế ngẫu nhiên). flutter clean xoá build/fz_python nên phụ thuộc này là bắt buộc.
tasks.matching { it.name.startsWith("merge") && it.name.endsWith("PythonSources") }.configureEach {
    dependsOn(chepPython)
}
tasks.named("preBuild") { dependsOn(chepPython) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Mạng chạy trên GPU (engine dlopen libtensorflowlite_jni.so + libtensorflowlite_gpu_jni.so, provider "gpu"): LiteRT 1.x
    // = TensorFlow Lite đổi tên, còn C API và GPU delegate cổ điển (LiteRT 2.x đổi sang API khác).
    implementation("com.google.ai.edge.litert:litert:1.4.2")
    implementation("com.google.ai.edge.litert:litert-gpu:1.4.2")
}
