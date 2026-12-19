# Keep Flutter engine, plugins, Android Home Widgets, & native FFI entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }

# Keep MainActivity & Android Home Screen Widget Providers + Store
-keep class com.simplefinancialplanner.simple_financial_planner.MainActivity { *; }
-keep class com.simplefinancialplanner.simple_financial_planner.FimoCompactWidgetProvider { *; }
-keep class com.simplefinancialplanner.simple_financial_planner.FimoWideWidgetProvider { *; }
-keep class com.simplefinancialplanner.simple_financial_planner.FimoWidgetStore { *; }
-keep class com.simplefinancialplanner.simple_financial_planner.FimoWidgetStore$* { *; }

# Keep FileProvider & AndroidX core components
-keep class androidx.core.content.FileProvider { *; }
-keep class android.appwidget.AppWidgetProvider { *; }

# Keep plugins that use reflection / native callbacks (printing, file_picker, share_plus, image_picker, sqlite3)
-keep class net.nfet.flutter.printing.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class dev.fluttercommunity.plus.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class eu.simonbinder.sqlite3_flutter_libs.** { *; }

# Suppress optional transitive warnings from Flutter Play Core deferred components / Apache Tika / Kotlin / AndroidX
-dontwarn com.google.android.play.core.**
-dontwarn org.apache.tika.**
-dontwarn org.slf4j.**
-dontwarn javax.annotation.**
-dontwarn java.lang.invoke.**
-dontwarn kotlin.annotations.**
-dontwarn com.google.errorprone.annotations.**
