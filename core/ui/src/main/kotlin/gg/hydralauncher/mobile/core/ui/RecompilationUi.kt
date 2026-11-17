package gg.hydralauncher.mobile.core.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.model.TestedLevel

private const val INNER_RATIO = 0.73f
private const val RIM_WIDTH_RATIO = 0.03f
private const val MARK_WIDTH_RATIO = 0.085f
private val MedalMark = Color(0xB8000000)
private val MedalRim = Color(0x2E000000)

private fun TestedLevel.stops(): List<Color> = when (this) {
    TestedLevel.Platinum -> listOf(Color(0xFFEAF8FF), Color(0xFFA9D6E8), Color(0xFF5E9DB3))
    TestedLevel.Gold -> listOf(Color(0xFFFFF1C2), Color(0xFFF2C94C), Color(0xFFB7861F))
    TestedLevel.Silver -> listOf(Color(0xFFF5F5F5), Color(0xFFC9CCD1), Color(0xFF8A8F98))
    TestedLevel.Bronze -> listOf(Color(0xFFFFD9B8), Color(0xFFD98C4A), Color(0xFF8A4B1E))
    TestedLevel.Untested -> listOf(Color(0xFF4A4A4C), Color(0xFF3A3A3C), Color(0xFF2E2E30))
}

@Composable
fun TestedMedal(level: TestedLevel, modifier: Modifier = Modifier, size: Dp = 18.dp) {
    val stops = level.stops()
    Canvas(modifier.size(size)) {
        val diameter = this.size.minDimension
        val center = Offset(diameter / 2, diameter / 2)
        drawCircle(Brush.linearGradient(stops, start = Offset(diameter * 0.2f, 0f), end = Offset(diameter * 0.8f, diameter)), radius = diameter / 2, center = center)
        val inner = diameter / 2 * INNER_RATIO
        drawCircle(Brush.linearGradient(stops, start = Offset(diameter * 0.8f, diameter), end = Offset(diameter * 0.2f, 0f)), radius = inner, center = center)
        drawCircle(MedalRim, radius = inner, center = center, style = Stroke(width = diameter * RIM_WIDTH_RATIO))
        val mark = Path()
        if (level == TestedLevel.Untested) {
            mark.moveTo(diameter * 0.38f, diameter * 0.5f)
            mark.lineTo(diameter * 0.62f, diameter * 0.5f)
        } else {
            mark.moveTo(diameter * 0.35f, diameter * 0.51f)
            mark.lineTo(diameter * 0.455f, diameter * 0.615f)
            mark.lineTo(diameter * 0.65f, diameter * 0.41f)
        }
        drawPath(
            mark,
            color = if (level == TestedLevel.Untested) Color(0xFF8B8C92) else MedalMark,
            style = Stroke(width = diameter * MARK_WIDTH_RATIO, cap = StrokeCap.Round, join = StrokeJoin.Round),
        )
    }
}

@Composable
fun testedLevelLabel(level: TestedLevel): String = stringResource(
    when (level) {
        TestedLevel.Platinum -> R.string.core_ui_tested_platinum
        TestedLevel.Gold -> R.string.core_ui_tested_gold
        TestedLevel.Silver -> R.string.core_ui_tested_silver
        TestedLevel.Bronze -> R.string.core_ui_tested_bronze
        TestedLevel.Untested -> R.string.core_ui_tested_untested
    },
)
