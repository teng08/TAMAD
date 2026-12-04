# Keep Tesseract4Android native JNI entry points intact under R8 release shrinking.
-keep class com.googlecode.tesseract.android.** { *; }
-keep class com.googlecode.leptonica.android.** { *; }
