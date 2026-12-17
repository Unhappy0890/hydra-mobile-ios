#if DEBUG
import Foundation
import HydraUI

/// `-HydraOpen screenshots.<state>` / `screenshot.<state>` (Debug only): the taps the fakes can't
/// give. The data is the fake repository's own: your shots over four days, the community's with
/// spoilers and stats, comments on your `s-1`, and a game feed that pages four at a time, its first
/// page all spoilers. States are listed on the entry screens.
enum ScreenshotsDebug {
    static var state: String? { DebugOpen.states.first { $0.hasPrefix("screenshot") } }
}
#endif
