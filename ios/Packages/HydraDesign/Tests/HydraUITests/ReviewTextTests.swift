import Foundation
import Testing
@testable import HydraUI

@Suite struct HTMLTextTests {
    private func text(_ html: String) -> String {
        String(AttributedString.fromHtml(html).characters)
    }

    @Test func paragraphsAndBreaksAreLinesWithoutBlankLines() {
        #expect(text("<p>One</p><p>Two</p>") == "One\nTwo\n")
        #expect(text("One<br>Two<br/>Three") == "One\nTwo\nThree")
        #expect(text("<div>A</div>B") == "A\nB")
        #expect(text("<p>A</p><br><p>B</p>") == "A\n\nB\n")
    }

    @Test func whitespaceCollapsesLikeABrowser() {
        #expect(text("  Lots   of\n\n  space  ") == "Lots of space ")
        #expect(text("<p>  Indented</p>") == "Indented\n")
        #expect(text("a <b> bold </b> c") == "a bold c")
    }

    @Test func entitiesDecode() {
        #expect(text("Tom &amp; Jerry &lt;3 &quot;hi&quot; &#39;yo&#39; &#x2014; &mdash; &unknown;") == "Tom & Jerry <3 \"hi\" 'yo' \u{2014} \u{2014} &unknown;")
        #expect(text("a&nbsp;&nbsp;b") == "a\u{00A0}\u{00A0}b")
    }

    @Test func listsGetBullets() {
        #expect(text("<ul><li>One</li><li>Two</li></ul>After") == "• One\n• Two\nAfter")
    }

    @Test func inlineStylesBecomeIntents() {
        let rich = AttributedString.fromHtml("<b>B</b><i>I</i><u>U</u><s>S</s><strong><em>BI</em></strong>")
        let runs = rich.runs.map { (String(rich[$0.range].characters), $0.inlinePresentationIntent, $0.underlineStyle) }
        #expect(runs[0].0 == "B" && runs[0].1 == .stronglyEmphasized)
        #expect(runs[1].0 == "I" && runs[1].1 == .emphasized)
        #expect(runs[2].0 == "U" && runs[2].2 == .single)
        #expect(runs[3].0 == "S" && runs[3].1 == .strikethrough)
        #expect(runs[4].0 == "BI" && runs[4].1 == [.stronglyEmphasized, .emphasized])
    }

    @Test func linksKeepTheirURL() {
        let rich = AttributedString.fromHtml(#"See <a href="https://hydralauncher.gg/?a=1&amp;b=2">the site</a>."#)
        let link = rich.runs.first { $0.link != nil }
        #expect(link.map { String(rich[$0.range].characters) } == "the site")
        #expect(link?.link == URL(string: "https://hydralauncher.gg/?a=1&b=2"))
    }

    @Test func commentsScriptsAndStrayBracketsAreHandled() {
        #expect(text("a<!-- hidden -->b") == "ab")
        #expect(text("a<script>alert(1)</script>b") == "ab")
        #expect(text("1 < 2 and 3 > 2") == "1 < 2 and 3 > 2")
        #expect(text("<img src=x>pic") == "pic")
    }

    @Test func trimmingDropsOuterWhitespace() {
        #expect(String(AttributedString("  \n hi there \u{00A0}\n").trimmingWhitespace().characters) == "hi there")
        #expect(String(AttributedString(" \n ").trimmingWhitespace().characters) == "")
    }

    @Test func reviewBodiesAreTrimmed() {
        #expect(String(reviewBody("  <p>Great game.</p>\n<p>Loved it.</p>  ").characters) == "Great game.\nLoved it.")
    }

    @Test func originalsAreTaggedWithTheirLanguage() {
        let original = originalBody("<p>Ótimo</p>", language: "pt")
        #expect(original.runs.allSatisfy { $0.languageIdentifier == "pt" })
    }

    @Test func toggleLabels() {
        let english = Locale(identifier: "en_US")
        #expect(originalToggleLabel(language: "pt", showOriginal: false, displayLocale: english) == "Show original (translated from Portuguese)")
        #expect(originalToggleLabel(language: "pt", showOriginal: true, displayLocale: english) == "Hide original")
    }
}
