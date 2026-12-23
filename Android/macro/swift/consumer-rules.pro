# swift-java's Android guide: the classes jextract generates are reached from Swift through JNI by name, so R8
# must keep them in any app that shrinks. swiftkit-core's own classes carry their rules in their jar.
-keep class dev.svindland.stadig.macro.core.** { *; }
-keep interface dev.svindland.stadig.macro.core.** { *; }
