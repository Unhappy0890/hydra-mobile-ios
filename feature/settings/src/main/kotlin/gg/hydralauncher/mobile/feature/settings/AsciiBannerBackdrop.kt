package gg.hydralauncher.mobile.feature.settings

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.min
import gg.hydralauncher.mobile.core.designsystem.theme.NotoSansMono

/** Glyphs per row of the art; Noto Sans Mono advances 0.6em, so the row width sets the font size. */
private const val ART_COLUMNS = 88
private const val MONO_ADVANCE_EM = 0.6f
private const val LINE_ALPHA = 0.28f
private const val SHADE_ALPHA = 0.15f

/** Keeps the art from towering over the list on tablets. */
private val MaxArtWidth = 560.dp

/**
 * The Hydra banner, mirrored, as ASCII art pinned to the bottom of the screen behind the
 * settings list. Sized from the width in dp rather than sp, so font scaling never breaks the rows.
 */
@Composable
internal fun AsciiBannerBackdrop(modifier: Modifier = Modifier) {
    BoxWithConstraints(
        modifier = modifier.fillMaxWidth().clearAndSetSemantics {},
        contentAlignment = Alignment.BottomCenter,
    ) {
        val artWidth = min(maxWidth, MaxArtWidth)
        val fontSize = with(LocalDensity.current) { (artWidth / (ART_COLUMNS * MONO_ADVANCE_EM)).toSp() }
        val style = TextStyle(
            fontFamily = NotoSansMono,
            fontWeight = FontWeight.SemiBold,
            fontSize = fontSize,
            lineHeight = fontSize,
            lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
        )
        Box(Modifier.width(artWidth).fadeTowardsTop(), contentAlignment = Alignment.BottomStart) {
            Text(BannerShade, style = style, color = Color.White.copy(alpha = SHADE_ALPHA), softWrap = false)
            Text(BannerLines, style = style, color = Color.White.copy(alpha = LINE_ALPHA), softWrap = false)
        }
    }
}

/** Solid across the bottom, fading out over the top 45% so the art melts into the background. */
private fun Modifier.fadeTowardsTop(): Modifier = this
    .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
    .drawWithContent {
        drawContent()
        drawRect(
            Brush.verticalGradient(0f to Color.Transparent, 0.45f to Color.Black),
            blendMode = BlendMode.DstIn,
        )
    }

/** The banner's cyan outlines, one glyph per 12×20 px cell of the mirrored 1500×500 source. */
private val BannerLines = """
    |                                )\
    |                                )\\\
    |                                / '\-\                        --//\
    |                               ,/  /'\\-                  _--',/`  \-
    |                               (-\\(  '\\-              ,/`  /'     '\
    |                            -(, `-'\)-  ''-.           ,/   /'       '\.
    |                         ,-'/'\--'''\\-\.`')           \-\./'          \\
    |                         / ,//'        '\--_'           \\\(.           '\
    |            ,--_         .-/,/               ``````````'\\\)(\         --'
    |          ,/'  `\--      \`,/                            '|/\\(-     .''
    |        ,/'      \'--,   ,/'                             //  \'\),  //
    |       // ,-,    '\  '')-'                              ,/'  )\ \\\.`
    |      //--' '-,   |   /                                 /\.,/' \\ ''
    |     /'/`     '   |                                    (, \'    '\- \
    |    /'//      '   (   (                                 \. `--    '\.\
    |   /`,/       '   )   (                                  \   ``-    `),
    |   / `\     -..   (  /'                                  `\    `-,   /'-------,
    |  /   \-_,-\/'(  ,' //                                    )`    /,\-''        \\.
    |  \      `,/  /  / //                                   ,/'    /''             '\\
    |  '--_ ,-'`  .' ,/,/                                   ,/    .'                 `\'.
    |     `'\-,   '-_/,/                                  ,/'   ,''                    |\\.
    |         ``--. '`/                                  ,/    /'      ,\----'`'\,     |`\\\
    |--'----_     '--/                                   /   ./      ,/'``-      \.    |  \\\
""".trimMargin()

/** Shading for the faces between the outlines, darkest faces densest; same grid as [BannerLines]. */
private val BannerShade = """
    |
    |
    |                                 :
    |                                 ::                              .
    |                                    ::                     ::  ....
    |                                      ::                 ;::  :......
    |                                                             ::::.....
    |                          :    ........                      :::::......
    |                              .............                   ;:::::...
    |             ..              ...............                    :::::
    |           .....            .................              :.     ::
    |         :   ....         ::..................             ::  .
    |           :   ...     ::::::..................               :  .
    |         ::::. ... .  :::::::...................            ;:::   .
    |        :::::: ... ... :::::::..................              ::::
    |       ;;::::: :.. ... ::::::::...................              ::::
    |    ;  ;;;;:   ::. ..  :::::::::...................               :::
    |   ;;;         ::  .  :::::::::::..................                   ...
    |   ;;;;;;   ;: :: :  :::::::::::::..................              .........
    |      ;    ;;  :    :::::::::::::::..................          :............
    |          ;;;      :;:::::::::::::::.................         ::::............
    |              ;   ;;;;:::::::::::::::...............  .     ::::::           ..
    |                 ;;;;;;:::::::::::::::.............. ...  ::::::      ......  ...
""".trimMargin()
