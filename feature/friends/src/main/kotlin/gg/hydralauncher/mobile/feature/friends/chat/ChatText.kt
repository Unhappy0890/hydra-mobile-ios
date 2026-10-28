package gg.hydralauncher.mobile.feature.friends.chat

/** The API's limit on a message, counted after trimming, in UTF-16 units like `String.length`. */
internal const val MESSAGE_MAX_LENGTH = 2_000

/** The counter shows from 90% of the limit, as on desktop. */
internal const val MESSAGE_COUNTER_FROM = 1_800

/** Desktop's quick reactions. */
internal val QuickReactions = listOf("👍", "❤️", "😂", "😮", "😢", "🔥")

/** A run of message text: plain, or an http(s) link. */
internal data class TextPart(val text: String, val url: String? = null)

/**
 * Splits [text] into plain runs and http(s) links, as desktop finds them: trailing punctuation
 * isn't part of a link, and a closing parenthesis only is when the link opened one.
 */
internal fun textParts(text: String): List<TextPart> {
    val parts = mutableListOf<TextPart>()
    var cursor = 0
    for (match in LinkPattern.findAll(text)) {
        val url = trimLink(match.value)
        if (url.length <= "https://".length) continue
        val start = match.range.first
        if (start > cursor) parts += TextPart(text.substring(cursor, start))
        parts += TextPart(url, url)
        cursor = start + url.length
    }
    if (cursor < text.length) parts += TextPart(text.substring(cursor))
    return parts
}

private fun trimLink(raw: String): String {
    var url = raw
    while (url.isNotEmpty()) {
        val last = url.last()
        url = when {
            last in TrailingPunctuation -> url.dropLast(1)
            last == ')' && url.count { it == ')' } > url.count { it == '(' } -> url.dropLast(1)
            else -> return url
        }
    }
    return url
}

private val LinkPattern = Regex("https?://[^\\s<>\"]+", RegexOption.IGNORE_CASE)
private const val TrailingPunctuation = ".,!?;:'\"]}*"

internal fun linkHost(url: String): String =
    url.substringAfter("://").substringBefore('/').substringBefore('?').substringBefore('#').substringAfter('@').lowercase()

/**
 * How many emoji [text] is made of, or 0 if it has anything else. Messages of only emoji drop the
 * bubble and grow, as on desktop.
 */
internal fun emojiOnlyCount(text: String): Int {
    val trimmed = text.trim()
    if (trimmed.isEmpty()) return 0
    var count = 0
    var joined = false
    var index = 0
    while (index < trimmed.length) {
        val point = trimmed.codePointAt(index)
        index += Character.charCount(point)
        when {
            point == ZWJ -> joined = true
            point == VS16 || point in SkinTones || point in Tags || point == KEYCAP || Character.isWhitespace(point) -> Unit
            isPictograph(point) -> {
                if (!joined) count++
                joined = false
            }
            else -> return 0
        }
    }
    return count
}

private fun isPictograph(point: Int) =
    point in 0x1F000..0x1FAFF || point in 0x2600..0x27BF || point in 0x2300..0x23FF || point in 0x2B00..0x2BFF ||
        point in 0x2190..0x21FF || point == 0x00A9 || point == 0x00AE || point == 0x203C || point == 0x2049 ||
        point == 0x2122 || point == 0x2139 || point == 0x3030 || point == 0x303D || point == 0x3297 || point == 0x3299

private const val ZWJ = 0x200D
private const val VS16 = 0xFE0F
private const val KEYCAP = 0x20E3
private val SkinTones = 0x1F3FB..0x1F3FF
private val Tags = 0xE0020..0xE007F

/** One picker entry; [name] is what search matches. */
internal data class EmojiEntry(val char: String, val name: String)

internal enum class EmojiCategory { Recent, People, Nature, Activity, Travel, Objects, Symbols }

/** The picker's emoji by category, a gaming-leaning cut of each Unicode group. */
internal val EmojiCatalog: Map<EmojiCategory, List<EmojiEntry>> = mapOf(
    EmojiCategory.People to entries(
        "😀 grinning|😃 smiley|😄 smile|😁 grin|😆 laughing|😅 sweat smile|🤣 rofl|😂 joy laughing tears|🙂 slight smile|" +
            "😉 wink|😊 blush|😇 innocent|🥰 hearts|😍 heart eyes|🤩 star struck|😘 kiss|😋 yum|😜 tongue wink|🤔 thinking|" +
            "🤨 raised eyebrow|😐 neutral|😏 smirk|😴 sleeping|😎 cool sunglasses|🥲 smile tear|😢 cry sad|😭 sob|😤 triumph|" +
            "😡 angry|🤯 mind blown|😱 scream|🥶 cold|💀 skull dead|👍 thumbs up like|👎 thumbs down|👏 clap|🙌 raised hands|" +
            "🤝 handshake|🙏 pray thanks|💪 muscle|👀 eyes|👋 wave hi",
    ),
    EmojiCategory.Nature to entries(
        "🐶 dog|🐱 cat|🦊 fox|🐻 bear|🐼 panda|🐸 frog|🐧 penguin|🐉 dragon|🦖 t-rex dinosaur|🐍 snake|🌵 cactus|🌲 tree|" +
            "🍀 clover luck|🌸 blossom flower|🌙 moon|⭐ star|🔥 fire lit|🌈 rainbow|❄️ snowflake|🍕 pizza|🍔 burger|🍟 fries|" +
            "🌮 taco|🍜 ramen noodles|🍩 donut|🍪 cookie|☕ coffee|🧋 bubble tea|🍺 beer|🍉 watermelon|🍓 strawberry|🥑 avocado",
    ),
    EmojiCategory.Activity to entries(
        "🎮 video game controller|🕹️ joystick|👾 alien monster|🎯 bullseye|🎲 dice|♟️ chess|🃏 joker card|🏆 trophy|" +
            "🥇 gold medal|🏅 medal|⚽ soccer football|🏀 basketball|🏈 american football|⚾ baseball|🎾 tennis|🏐 volleyball|" +
            "🎳 bowling|🏓 ping pong|🥊 boxing|🛹 skateboard|🎸 guitar|🎧 headphones|🎤 microphone|🎬 clapper movie|" +
            "🎨 art palette|🎉 party|🎊 confetti|🎁 gift|🎈 balloon|⚔️ swords|🛡️ shield|🏹 bow arrow",
    ),
    EmojiCategory.Travel to entries(
        "🚗 car|🏎️ race car|🚀 rocket|✈️ airplane|🚁 helicopter|🚂 train|🚢 ship|🛸 ufo|🗺️ map|🏝️ island|🏔️ mountain|" +
            "🌋 volcano|🏰 castle|🏯 japanese castle|🗼 tower|🌃 night city|🌅 sunrise|🎡 ferris wheel|🏠 house home|" +
            "⛺ tent camping|🌍 earth globe|🌌 milky way|🏁 checkered flag|⛽ fuel",
    ),
    EmojiCategory.Objects to entries(
        "💡 bulb idea|💻 laptop|🖥️ desktop computer|⌨️ keyboard|🖱️ mouse|📱 phone|🎙️ studio mic|📷 camera|🔋 battery|" +
            "🔌 plug|💾 floppy save|💿 disc|📦 package|🔑 key|🗝️ old key|🔒 lock|🧩 puzzle|🪄 wand magic|💎 gem|" +
            "💰 money bag|⏰ alarm clock|⌛ hourglass|📌 pin|✏️ pencil|📚 books|🧪 test tube|🔧 wrench|🔨 hammer",
    ),
    EmojiCategory.Symbols to entries(
        "❤️ red heart love|🧡 orange heart|💛 yellow heart|💚 green heart|💙 blue heart|💜 purple heart|🖤 black heart|" +
            "🤍 white heart|💔 broken heart|💯 hundred|✨ sparkles|💥 boom|💤 zzz sleep|💢 anger|❗ exclamation|❓ question|" +
            "✅ check yes|❌ cross no|⚠️ warning|🚫 no entry|♻️ recycle|🔁 repeat|➕ plus|🆗 ok|🆕 new|🔝 top|⬆️ up arrow|⬇️ down arrow",
    ),
)

internal val AllEmoji: List<EmojiEntry> = EmojiCatalog.values.flatten().distinctBy { it.char }

/** Recent picks start as these, like desktop's. */
internal val DefaultRecentEmoji = listOf("👍", "❤️", "😂", "😮", "😢", "🔥", "🎮", "💀", "😭", "🙏", "👀", "✨", "🤝", "💯", "😎", "🥲")

internal fun emojiEntry(char: String): EmojiEntry = AllEmoji.firstOrNull { it.char == char } ?: EmojiEntry(char, char)

private fun entries(spec: String): List<EmojiEntry> = spec.split('|').map { item ->
    val space = item.indexOf(' ')
    EmojiEntry(item.substring(0, space), item.substring(space + 1))
}
