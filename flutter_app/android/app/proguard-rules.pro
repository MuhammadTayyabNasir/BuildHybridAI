# ML Kit text recognition references optional script models (Chinese,
# Devanagari, Japanese, Korean) that PMA does not bundle; PMA uses the Latin
# recognizer only. Without these, R8 stops the release build.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Firebase AI Logic on-device (Gemini Nano via AICore) is loaded reflectively.
-keep class com.google.firebase.ai.ondevice.** { *; }
-keep class com.google.mlkit.genai.** { *; }
-dontwarn com.google.mlkit.genai.**
