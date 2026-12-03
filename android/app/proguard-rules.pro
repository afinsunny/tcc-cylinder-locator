# The ML Kit Flutter plugin references the Chinese/Devanagari/Japanese/Korean
# recognizers, but the app only bundles the Latin one. Tell R8 that's fine.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
