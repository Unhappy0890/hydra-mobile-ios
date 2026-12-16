// Kotlin's string checks, for rules ported as Android writes them.

/// Kotlin's `isBlank()`: empty, or only whitespace (newlines included).
func isBlank(_ text: String) -> Bool {
    text.allSatisfy(\.isWhitespace)
}
