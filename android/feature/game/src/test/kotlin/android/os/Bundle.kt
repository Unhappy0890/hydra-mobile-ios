package android.os

class Bundle(capacity: Int) {
    private val values = HashMap<String, Any?>(capacity)

    fun containsKey(key: String) = key in values
    fun get(key: String) = values[key]
    fun getString(key: String) = values[key] as String?
    fun getBoolean(key: String, default: Boolean) = values[key] as Boolean? ?: default
    fun putCharSequence(key: String, value: CharSequence?) = values.set(key, value)
    fun putBoolean(key: String, value: Boolean) = values.set(key, value)
}
