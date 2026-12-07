# R8 qoidalari (release build'da kod qisqartiriladi va obfuskatsiya qilinadi).
# Flutter'ning o'z qoidalari Flutter Gradle plaginidan avtomatik qo'shiladi.

# flutter_local_notifications: rejalashtirilgan bildirishnomalarni Gson bilan
# saqlaydi va telefon qayta yoqilganda o'qiydi — klass nomlari o'zgarmasligi shart.
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-dontwarn com.google.gson.**

# audio_service / just_audio: servis, receiver va platforma kanallari
-keep class com.ryanheise.** { *; }

# Flutter deferred components ishlatilmaydi — Play Core ogohlantirishlari
-dontwarn com.google.android.play.core.**
