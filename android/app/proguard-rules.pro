# flutter_local_notifications koristi Gson za zakazana obavještenja.
# Bez ovih pravila R8 u release verziji može ukloniti potrebne tipove.
-keep class com.google.gson.reflect.TypeToken
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type
-keep class com.dexterous.** { *; }
