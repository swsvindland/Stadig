# The annotations of Guava's that the build leaves out (build.gradle.kts): R8 would stop at not finding them.
-dontwarn com.google.errorprone.annotations.**
-dontwarn com.google.j2objc.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**
