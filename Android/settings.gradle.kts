pluginManagement {
    includeBuild("build-logic")
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "stadig-android"

include(":design")
include(":swiftkit-core")
include(":swiftcall")
include(":files")
include(":sharing")
include(":alerts")
include(":health")
include(":widgets")
include(":swift")
include(":lift:shared")
include(":lift:app")
include(":lift:wear")
include(":macro:swift")
include(":macro:shared")
include(":macro:app")

// What both apps do with the platform itself is in one place, each module by what it brings with it.
project(":alerts").projectDir = file("platform/alerts")
project(":health").projectDir = file("platform/health")
project(":widgets").projectDir = file("platform/widgets")
