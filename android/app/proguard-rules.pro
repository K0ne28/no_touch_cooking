# MediaPipe greift per JNI und Reflection auf Java-Klassen und Protobuf-Nachrichten
# zu. R8 würde sie im Release-Build entfernen bzw. umbenennen, dann lädt kein Modell.
-keep class com.google.mediapipe.** { *; }
-keep class com.google.protobuf.** { *; }
# Flogger (von MediaPipe genutzt) sucht seinen Aufrufer über Klassennamen im Stacktrace.
-keep class com.google.common.flogger.** { *; }
-dontwarn com.google.mediapipe.**
-dontwarn com.google.protobuf.**
-dontwarn com.google.common.flogger.**
