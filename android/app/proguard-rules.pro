# Aggressive R8 obfuscation & shrinking for Chapter 1 Demo release
-optimizationpasses 5
-allowaccessmodification
-repackageclasses 'o'
-mergeinterfacesaggressively
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Strip debug logs in Release APK
-assumenosideeffects class android.util.Log {
    public static boolean isLoggable(java.lang.String, int);
    public static int v(...);
    public static int d(...);
    public static int i(...);
}

# Keep Flutter engine entrypoints
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep flutter_local_notifications receivers, models & Gson TypeToken generics
-keep class com.dexterous.** { *; }
-dontwarn com.dexterous.**
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken { *; }
-keep class com.google.gson.** { *; }
-dontwarn com.google.gson.**

# Keep audioplayers native bridge
-keep class xyz.luan.audioplayers.** { *; }
-dontwarn xyz.luan.audioplayers.**

# Ignore optional Google Play deferred components referenced by Flutter engine
-dontwarn com.google.android.play.core.**
