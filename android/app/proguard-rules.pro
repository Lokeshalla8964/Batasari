# Flutter's engine is reached reflectively; R8 must not strip it.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Razorpay's checkout is invoked reflectively and breaks silently
# without these - the payment sheet simply never opens.
-keep class com.razorpay.** { *; }
-keepclassmembers class * {
    @com.razorpay.* <methods>;
}
-dontwarn com.razorpay.**

# The share intent handler is referenced from Dart by name.
-keep class com.batasari.app.MainActivity { *; }

# Razorpay's own rules (its checkout runs in a WebView).
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keepattributes JavascriptInterface
-keepclasseswithmembers class * {
    public void onPayment*(...);
}

# Trip update notifications (flutter_local_notifications) keep their
# details with Gson, which needs the generic types left in place.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# The background check for updates (workmanager) is started by class name.
-keep class dev.fluttercommunity.workmanager.** { *; }

# The face check at verification (ML Kit).
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google_mlkit_face_detection.** { *; }

# Flutter refers to Play's split installs, which this app doesn't use.
-dontwarn com.google.android.play.core.**
