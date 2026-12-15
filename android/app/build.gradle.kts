plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.timefit.bootstrap.timefit_native"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Bootstrap-only namespace. Production identity is injected only after REL-001/003 approval.
        applicationId = "dev.timefit.bootstrap.timefit_native"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "TimeFit Dev")
        }
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            resValue("string", "app_name", "TimeFit Staging")
        }
    }

    buildTypes {
        release {
            // Intentionally unsigned until production identity and signing are approved.
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:1.2.2")
}

val allowedFlutterTargetsByFlavor = mapOf(
    "Dev" to setOf(
        "lib/main.dart",
        "integration_test/chat_performance_test.dart",
        "integration_test/chat_e2e_test.dart",
    ),
    "Staging" to setOf("lib/main_staging.dart"),
)

val actualTarget = project.findProperty("target")?.toString() ?: "lib/main.dart"
val requestedTasks = gradle.startParameter.taskNames.map { it.substringAfterLast(':') }
val approvedDevProfileTargets = setOf(
    "integration_test/chat_performance_test.dart",
    "integration_test/chat_e2e_test.dart",
)

val approvedDevDebugTarget = "integration_test/production_schedule_preview_test.dart"
val integrationBuildTask = when (actualTarget) {
    in approvedDevProfileTargets -> "assembleDevProfile"
    approvedDevDebugTarget -> "assembleDevDebug"
    else -> null
}
if (integrationBuildTask != null) {
    val isExactIntegrationRequest = requestedTasks.isNotEmpty() &&
        requestedTasks.all { it.equals(integrationBuildTask, ignoreCase = true) }
    if (!isExactIntegrationRequest) {
        throw org.gradle.api.GradleException(
            "The approved integration target requires only ${integrationBuildTask}.",
        )
    }
} else {
    val requestedFlutterFlavor = allowedFlutterTargetsByFlavor.keys.firstOrNull { flavor ->
        requestedTasks.any { taskName -> taskName.contains(flavor, ignoreCase = true) }
    }
    if (requestedFlutterFlavor != null) {
        val allowedTargets = allowedFlutterTargetsByFlavor.getValue(requestedFlutterFlavor)
        if (actualTarget !in allowedTargets) {
            throw org.gradle.api.GradleException(
                "${requestedFlutterFlavor.lowercase()} does not allow the requested Flutter target.",
            )
        }
    }
}
