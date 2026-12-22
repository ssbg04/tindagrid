# Google ML Kit Text Recognition (Latin-only bundle references optional CJK/Devanagari scripts)
-dontwarn com.google.mlkit.vision.text.**
-keep class com.google.mlkit.vision.text.** { *; }

# llama_flutter_android JNI bridge
-keep class com.write4me.llama_flutter_android.** { *; }
-dontwarn com.write4me.llama_flutter_android.**

# Play Core / Flutter deferred components & common optional annotations
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
-dontwarn org.slf4j.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-dontwarn org.bouncycastle.**
