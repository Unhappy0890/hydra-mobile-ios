package gg.hydralauncher.mobile.core.network

import kotlinx.serialization.json.Json

/** Lenient decoding: the API adds fields often and sometimes sends nulls for defaults. */
val HydraJson = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    coerceInputValues = true
    isLenient = true
}
