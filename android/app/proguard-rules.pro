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
