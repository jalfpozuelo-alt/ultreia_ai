plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    // RESOLUCIÓN: Namespace obligatorio para AGP 8.x
    namespace = "com.example.ultreia_ai"
    
    // ACTUALIZACIÓN 2026: Subimos a 36 para compatibilidad con plugins modernos
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.ultreia_ai"
        
        // REQUISITO MAPLIBRE: Mínimo 21 para evitar crashes nativos
        minSdk = flutter.minSdkVersion 
        
        // REQUISITO PLUGINS: Sincronizado con SDK de compilación
        targetSdk = 36
        
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Las dependencias se gestionan mayoritariamente vía pubspec.yaml
}
