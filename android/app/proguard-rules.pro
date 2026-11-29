# ML Kit creates its component registrars by reflection (ComponentDiscovery). Without these rules
# R8 strips their no-argument constructors and image labeling, object detection and face
# detection fail in release builds ("NoSuchMethodException ...Registrar.<init>").
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
-keep class com.google.mlkit.** { *; }
-dontwarn com.google.mlkit.**
