package gg.hydralauncher.mobile.feature.friends.chat

import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.model.ChatImage
import org.junit.Assert.assertEquals
import org.junit.Test

class ChatImagesTest {

    private fun image(width: Int?, height: Int?) = ChatImage("id", url = null, width = width, height = height, spoiler = false)

    @Test
    fun oneImageKeepsItsShapeWithinTheBubble() {
        val wide = chatImageLayout(listOf(image(1568, 784)))
        assertEquals(280.dp, wide.width)
        assertEquals(140.dp, wide.cells.single().height)

        val tall = chatImageLayout(listOf(image(400, 4000)))
        assertEquals(96.dp, tall.width)
        assertEquals(280.dp, tall.cells.single().height)
    }

    @Test
    fun anImageNotCheckedYetGetsAWideFrame() {
        val layout = chatImageLayout(listOf(image(null, null)))
        assertEquals(280.dp, layout.width)
        assertEquals(158.dp, layout.cells.single().height)
    }

    @Test
    fun severalImagesShareAGridWithTheFirstOfThreeOnTop() {
        val three = chatImageLayout(List(3) { image(800, 600) })
        assertEquals(2, three.columns)
        assertEquals(listOf(true, false, false), three.cells.map { it.wide })

        val four = chatImageLayout(List(4) { image(800, 600) })
        assertEquals(List(4) { 120.dp }, four.cells.map { it.height })
    }
}
