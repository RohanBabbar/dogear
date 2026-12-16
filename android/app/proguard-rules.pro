# google_mlkit_text_recognition references the optional Chinese, Devanagari,
# Japanese and Korean recognizer classes. We only bundle the Latin model
# (page numbers + English text), so tell R8 those classes are intentionally
# absent instead of failing the release build.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
