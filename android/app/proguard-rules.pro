# Flutter, Firebase and the other plugins ship their own consumer rules.
# Keep line numbers so Play Console crash reports can be de-obfuscated.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Referenced by Flutter's deferred components, which Tessera doesn't use.
-dontwarn com.google.android.play.core.**
