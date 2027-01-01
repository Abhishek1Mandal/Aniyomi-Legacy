plugins {
    id("com.android.application")
    id("kotlin-android")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.aniyomilegacy.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.aniyomilegacy.app"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Replace with a release signing configuration before publishing.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    packaging {
        resources {
            excludes += setOf(
                "META-INF/versions/9/OSGI-INF/MANIFEST.MF",
                "META-INF/*.kotlin_module",
                "META-INF/INDEX.LIST",
                "META-INF/DEPENDENCIES",
                "META-INF/NOTICE",
                "META-INF/LICENSE*",
                "META-INF/NOTICE*",
                "META-INF/*.version",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

// ---------------------------------------------------------------------------
// Mihon/Tachiyomi extension runtime dependencies.
//
// Versions mirror mihonapp/mihon v0.21.3 (extension-lib 1.4/1.6 ABI) so that
// installed `tachiyomi.extension.*` APKs link against the exact same class
// signatures they were compiled with.
// ---------------------------------------------------------------------------
dependencies {
    // HTTP stack used by eu.kanade.tachiyomi.network.* and extensions.
    implementation("com.squareup.okhttp3:okhttp:5.4.0")
    implementation("com.squareup.okhttp3:logging-interceptor:5.4.0")
    implementation("com.squareup.okhttp3:okhttp-brotli:5.4.0")
    implementation("com.squareup.okhttp3:okhttp-zstd:5.4.0")
    implementation("com.squareup.okhttp3:okhttp-dnsoverhttps:5.4.0")
    implementation("com.squareup.okio:okio:3.18.2")

    // HTML parsing (org.jsoup.*) used by ParsedHttpSource implementations.
    implementation("org.jsoup:jsoup:1.23.2")

    // RxJava 1 bridge still referenced by the legacy fetch* Observable API.
    implementation("io.reactivex:rxjava:1.3.8")

    // Injekt DI used by HttpSource/ConfigurableSource (injectLazy/Injekt.get).
    implementation("uy.kohesive.injekt:injekt-core:1.16.1")

    // Coroutines + kotlinx.serialization used by extension DTO parsing.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json-okio:1.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-protobuf:1.12.0")
    implementation("io.github.pdvrieze.xmlutil:core-android:1.0.2")
    implementation("io.github.pdvrieze.xmlutil:serialization:1.0.2")

    // PreferenceScreen for ConfigurableSource and WebViewCompat for the
    // Cloudflare challenge interceptor.
    implementation("androidx.preference:preference-ktx:1.2.1")
    implementation("androidx.webkit:webkit:1.18.0")

    // JavaScriptEngine.evaluate() backing (QuickJS).
    implementation("com.github.zhanghai.quickjs-java:quickjs-android:547f5b1597")

    // Structured logging used by the ported network stack.
    implementation("com.squareup.logcat:logcat:0.4")

    // Local HTTP server used by animesource HttpServer (lib 17 hoster proxying).
    implementation("org.nanohttpd:nanohttpd:2.3.1")
}
