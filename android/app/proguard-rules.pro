# ML Kit (quitar fondo): en el APK final R8 optimizaba su registro interno de componentes y
# SubjectSegmentation.getClient() fallaba con NullPointerException. Se conservan tal cual.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class com.google.android.gms.common.moduleinstall.** { *; }
-dontwarn com.google.mlkit.**
