package gg.hydralauncher.mobile.core.network

import okhttp3.OkHttpClient
import okhttp3.ResponseBody
import retrofit2.http.GET
import retrofit2.http.Path

interface Steam250Api {
    @GET("{list}")
    suspend fun list(@Path("list") list: String): ResponseBody
}

private val Steam250AppLink = Regex("""<a\s[^>]*data-title=[^>]*href=["']?[^\s>"']*/app/(\d+)""")

fun steam250AppIds(html: String): List<String> =
    Steam250AppLink.findAll(html).map { it.groupValues[1] }.distinct().toList()

fun createSteam250Api(client: OkHttpClient, baseUrl: String = "https://steam250.com/"): Steam250Api =
    hydraRetrofit(client, baseUrl).create(Steam250Api::class.java)
