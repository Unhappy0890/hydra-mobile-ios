// Android's DisplayPreferencesUi.kt (`LocalDisplayPreferences`) is the `displayPreferences`
// environment value in Environment+UI.swift: `@Environment(\.displayPreferences) private var display`.
// Override it for a subtree as Android's `CompositionLocalProvider` does:
// `.environment(\.displayPreferences, blocked ? muted : display)`.
