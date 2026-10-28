package gg.hydralauncher.mobile.core.data.local

import gg.hydralauncher.mobile.core.data.local.OfflineStore.Shelf
import java.io.File
import java.io.IOException
import java.nio.file.Files
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import retrofit2.HttpException
import retrofit2.Response

class OfflineStoreTest {

    private val root = Files.createTempDirectory("offline").toFile()
    private val browseDir = File(root, "browse")
    private val store = OfflineStore(File(root, "account"), browseDir, maxBrowseBytes = 100)

    private val names = ListSerializer(String.serializer())

    @Test
    fun offlineTheLastCopyStandsIn() = runTest {
        store.fetch(Shelf.Account, "names", names) { listOf("Ana", "Eva") }
        var fellBack = false

        val saved = store.fetch(Shelf.Account, "names", names, onFallback = { fellBack = true }) { throw IOException("offline") }

        assertEquals(listOf("Ana", "Eva"), saved)
        assertTrue(fellBack)
    }

    @Test
    fun offlineWithoutACopyStillFails() = runTest {
        val error = runCatching { store.fetch(Shelf.Browse, "names", names) { throw IOException("offline") } }.exceptionOrNull()

        assertTrue(error is IOException)
    }

    @Test
    fun anHttpErrorIsNeverMaskedByTheCopy() = runTest {
        store.fetch(Shelf.Browse, "names", names) { listOf("Ana") }
        val gone = HttpException(Response.error<Any>(404, "".toResponseBody()))

        val error = runCatching { store.fetch(Shelf.Browse, "names", names) { throw gone } }.exceptionOrNull()

        assertEquals(gone, error)
    }

    @Test
    fun clearingForgetsEverythingAndDropsAnswersStillInFlight() = runTest {
        store.write(Shelf.Account, "names", names, listOf("Ana"))
        store.write(Shelf.Browse, "names", names, listOf("Eva"))

        // Signing out while a request is out: its answer belongs to the old account.
        store.fetch(Shelf.Account, "late", names) {
            store.clear()
            listOf("Old account")
        }

        assertNull(store.read(Shelf.Account, "names", names))
        assertNull(store.read(Shelf.Browse, "names", names))
        assertNull(store.read(Shelf.Account, "late", names))
    }

    @Test
    fun aCopyThatNoLongerDecodesIsDropped() = runTest {
        store.write(Shelf.Account, "names", String.serializer(), "not a list")

        assertNull(store.read(Shelf.Account, "names", names))
        assertNull(store.read(Shelf.Account, "names", String.serializer()))
    }

    @Test
    fun browseCopiesAreTrimmedLeastRecentlyUsedFirst() = runTest {
        browseDir.mkdirs()
        val oldest = File(browseDir, "oldest.json").apply { writeText("x".repeat(70)) }
        oldest.setLastModified(1_000)
        val older = File(browseDir, "older.json").apply { writeText("x".repeat(30)) }
        older.setLastModified(2_000)

        store.write(Shelf.Browse, "new", names, listOf("Ana"))

        assertFalse(oldest.exists())
        assertTrue(older.exists())
        assertEquals(listOf("Ana"), store.read(Shelf.Browse, "new", names))
    }

    @Test
    fun keysWithSlashesAndSymbolsStayInTheirShelf() = runTest {
        store.write(Shelf.Browse, "game/steam/../1030300:*", names, listOf("Hades"))

        assertEquals(listOf("Hades"), store.read(Shelf.Browse, "game/steam/../1030300:*", names))
        assertEquals(1, browseDir.listFiles()?.size)
    }
}
