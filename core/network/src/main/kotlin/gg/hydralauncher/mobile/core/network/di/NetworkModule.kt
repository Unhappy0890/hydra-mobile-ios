package gg.hydralauncher.mobile.core.network.di

import dagger.Module
import dagger.Provides
import dagger.hilt.InstallIn
import dagger.hilt.components.SingletonComponent
import gg.hydralauncher.mobile.core.network.BuildConfig
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.HydraAuthApi
import gg.hydralauncher.mobile.core.network.Steam250Api
import gg.hydralauncher.mobile.core.network.SteamStoreApi
import gg.hydralauncher.mobile.core.network.SteamWebApi
import gg.hydralauncher.mobile.core.network.auth.AuthTokenSource
import gg.hydralauncher.mobile.core.network.auth.HydraAuthInterceptor
import gg.hydralauncher.mobile.core.network.createHydraApi
import gg.hydralauncher.mobile.core.network.createHydraAuthApi
import gg.hydralauncher.mobile.core.network.createSteam250Api
import gg.hydralauncher.mobile.core.network.createSteamStoreApi
import gg.hydralauncher.mobile.core.network.createSteamWebApi
import java.util.concurrent.TimeUnit
import javax.inject.Qualifier
import javax.inject.Singleton
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor

/** The client that signs Hydra API requests with the session's token. */
@Qualifier
@Retention(AnnotationRetention.BINARY)
internal annotation class AuthenticatedClient

@Module
@InstallIn(SingletonComponent::class)
internal object NetworkModule {

    private const val USER_AGENT = "Hydra Mobile/0.1.0 (Android)"

    @Provides
    @Singleton
    fun okHttpClient(): OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .addInterceptor { chain ->
            chain.proceed(chain.request().newBuilder().header("User-Agent", USER_AGENT).build())
        }
        .apply {
            if (BuildConfig.DEBUG) {
                addInterceptor(
                    HttpLoggingInterceptor().apply {
                        level = HttpLoggingInterceptor.Level.BASIC
                        redactHeader("Authorization")
                    },
                )
            }
        }
        .build()

    /** Shares the base client's pool; the auth interceptor goes first so the logger sees the signed request. */
    @Provides
    @Singleton
    @AuthenticatedClient
    fun authenticatedClient(client: OkHttpClient, tokens: AuthTokenSource): OkHttpClient {
        val auth = HydraAuthInterceptor(tokens, BuildConfig.HYDRA_API_URL.toHttpUrl().host)
        return client.newBuilder()
            .apply { interceptors().add(0, auth) }
            .authenticator(auth)
            .build()
    }

    @Provides
    @Singleton
    fun hydraApi(@AuthenticatedClient client: OkHttpClient): HydraApi = createHydraApi(client)

    @Provides
    @Singleton
    fun hydraAuthApi(client: OkHttpClient): HydraAuthApi = createHydraAuthApi(client)

    @Provides
    @Singleton
    fun steamStoreApi(client: OkHttpClient): SteamStoreApi = createSteamStoreApi(client)

    @Provides
    @Singleton
    fun steamWebApi(client: OkHttpClient): SteamWebApi = createSteamWebApi(client)

    @Provides
    @Singleton
    fun steam250Api(client: OkHttpClient): Steam250Api = createSteam250Api(client)
}
