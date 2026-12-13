# media_store_plus uses Gson internally, which relies on reflection and on
# generic type information that R8 strips by default.
# See https://github.com/google/gson/blob/main/examples/android-proguard-example/proguard.cfg
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn sun.misc.**
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type

# Gson specific classes
-dontwarn sun.misc.**

# Prevent R8 from stripping the generic signature of TypeAdapter subclasses.
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking interface com.google.gson.TypeAdapterFactory
-keep,allowobfuscation,allowshrinking class com.google.gson.TypeAdapter
-keep,allowobfuscation,allowshrinking class com.google.gson.JsonSerializer
-keep,allowobfuscation,allowshrinking class com.google.gson.JsonDeserializer
