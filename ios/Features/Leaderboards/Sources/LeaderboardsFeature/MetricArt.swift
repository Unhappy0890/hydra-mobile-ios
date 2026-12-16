import SwiftUI
import UIKit
import HydraModel

// The four metric rows' pixel art: a 44 pt icon and a dithered diagonal strip in the corner,
// both ported byte for byte from Android's `leaderboards_icon_*` / `leaderboards_dither_*`
// drawables. They're a few hundred bytes each, so they live in code instead of a resource bundle.

struct MetricArt {
    let icon: UIImage
    let dither: UIImage

    static func of(_ metricId: String) -> MetricArt? {
        switch metricId {
        case LeaderboardMetric.playtime: playtime
        case LeaderboardMetric.games: games
        case LeaderboardMetric.achievements: achievements
        case LeaderboardMetric.streak: streak
        default: nil
        }
    }

    private static func image(_ base64: String) -> UIImage {
        UIImage(data: Data(base64Encoded: base64) ?? Data()) ?? UIImage()
    }

    private static let playtime = MetricArt(
        icon: image("iVBORw0KGgoAAAANSUhEUgAAAFgAAABYCAYAAABxlTA0AAABYklEQVR4Xu3aMU7EMBAF0IBoKCKoqOD+B4OKilUKSqgoYlYMXudbIL3Xx3K+RpPR7C4LAAAAAAAAkHSVPPwSb6f3j0ue+3J/d/un3ul65GWoCThMwGE34fO/qXps20PXde3qyb3np6ngMAGHCTgsPjO2PbG3xz6/vO4i6J1z2x4+el4vFRwm4DABh02fg9ueuG1b9R3YzcG9z585f+i8Xio4TMBhAg47vAePzr1p7Rx95r6HXkEFhwk4TMBhh/fgVu/cWml3Ccuyn2tbo7uLX8zpP1LBYQIOE3BYvAeP6t0fV9+Aah/c+xtgRQWHCThMwGHVLnZYtZuYrb3P0+PD7gqjc29LBYcJOEzAYdPn4KN3E5XqG3D03KsHT6ZFhAk4LD4Ht9L/363OT8+9evBkWkSYgMOmz8HVfrfqoZXq/NlUcJiAwwQcNn0O7jW6Kzh6v9tLBYcJOEzAAAAAAAAAwL/2Cb9Ob5/z+4rJAAAAAElFTkSuQmCC"),
        dither: image("iVBORw0KGgoAAAANSUhEUgAAAGQAAAAQCAYAAADgUdqDAAAAf0lEQVR4Xu3VwQmAMBBEUWMP2oS9WKy92ERswqvsZZBk4xfmXZfAwrCZsh7nNf1I3bfluW7cnzZX4v6zemBjORAYBwJTsjuE9qe3dk42XwiMA4FxIDDpHfKW6hxFve89V1RnRb4QGAcC40Bgmjuk95+s/tzs+dd8ITAOBMaBwNyFQWqldtew5gAAAABJRU5ErkJggg==")
    )

    private static let games = MetricArt(
        icon: image("iVBORw0KGgoAAAANSUhEUgAAAFgAAABYCAYAAABxlTA0AAABEElEQVR4Xu3ZsW4CMRAEUILSpDiRKlX4/w+DioroipRJzVL4jD3QvNezx41Wg2V2OwAAAAAAAAAAAJjrbe64ftef37/+T233efh46Tvut39VHiHgMAGHxfsp3bGj0h1tg8MEHCbgsOkd3Orc4/fXzSudzpeprzg6f3Yn2+AwAYcJOOw9PP+uE6vaea0Or1qd2zt/WZabu5F1XYd+p2xwmIDDBBwW7+B6zu3txJb0/FE2OEzAYQIOi3dw1XvO7ZWe38sGhwk4TMBhT+/glnq30Gv2/fIoGxwm4DABhw3ddW7ROpe2Onf0PvbVz7fBYQIOE3BYvIOr+p9XNdq5Lc9+vg0OE3CYgAEAAAAAAAAAeMg/2Y1Pq8lBGQ8AAAAASUVORK5CYII="),
        dither: image("iVBORw0KGgoAAAANSUhEUgAAAGQAAAAQCAYAAADgUdqDAAAAfklEQVR4Xu3VwQmAQAxEUWMPVunVMrxulRahV8llkN3oF+Zdw0JgyE6s+3lMP9K2WO7r5v1pcyXvP6sH9i4HAuNAYKK6Q2h/em/nVPOFwDgQGAcCU94hT6nOUdT70XNFdVbmC4FxIDAOBKa7Q0b/yerPrZ5/zRcC40BgHAjMBeKxav5gPiLYAAAAAElFTkSuQmCC")
    )

    private static let achievements = MetricArt(
        icon: image("iVBORw0KGgoAAAANSUhEUgAAAFgAAABYCAYAAABxlTA0AAABJ0lEQVR4Xu3aMU7DQBQE0IBoKCyoqOD+B4OKisgFJdT5zSfaHdtE7x0gWY9Wk5GV0wkAAAAAAAAA4DbdpR/r6/z9k/6OEc9Pj9EM7kcOR0/AYQIOe5j9+bVza8ft3clvry8Xj9ydd5QbHCbgMAGHTe/galmWQ+/g7rzrug7tZDc4TMBhAg4b6pe/6HZmehfX3fv+8Xlx7LrT62+GDj44FREm4LD4Du46bmvdeUY7t3KDwwQcJuCw+A6+1ugurru3mt2xHTc4TMBhAg47XAdXXScfrXPt4I2piDABh8XfRWxt653bcYPDBBwm4LDdd3C3c0el///bcYPDBBwm4LCb28HV7P85XMsNDhNwmIDDdt/BXWfOtvW7Cjc4TMBhAgYAAAAAAAD+tV/na0b7KfvK9wAAAABJRU5ErkJggg=="),
        dither: image("iVBORw0KGgoAAAANSUhEUgAAAGQAAAAQCAYAAADgUdqDAAAAf0lEQVR4Xu3VwQmAQAxEUWMP1mUDlmcDW5dF6FVyGWQ3+oV517AQGLITbTuP6UfWPZb7unl/2lzJ+8/qgb3LgcA4EJio7hDan97bOdV8ITAOBMaBwJR3yFOqcxT1fvRcUZ2V+UJgHAiMA4Hp7pDRf7L6c6vnX/OFwDgQGAcCcwEzmGsU/2NHjAAAAABJRU5ErkJggg==")
    )

    private static let streak = MetricArt(
        icon: image("iVBORw0KGgoAAAANSUhEUgAAAFgAAABYCAYAAABxlTA0AAABFUlEQVR4Xu3aMU7DQBAF0ATR+iBUpKKC04eKCioO4gME0SXTrCz43gG9dwDL/hp9j9Y+HAAAAAAAAAAAAACA/+LY/UHePz4v1/d4enxof8/X7roH/NcJOEzAYe37rHZw1b2TTXCYgMMEHHYfvv5mo86tlmW52ZPXdW31XjHBYQIOE3BYq776trWDu+/FJjhMwGECDpu+B/+0c7vvxSY4TMBhAg6bvgePOvjl+ekmgvPr26ZIZp8Xm+AwAYcJOGz6HlzVzh2dNYw6fPZ5sQkOE3CYgMOm78HV6F+0UeeOOnzvb3YmOEzAYQIOa9fBo07eujfv3bmVCQ4TcJiAw9p3cFXPFqrZnauDd6YiwgQMAAAAAAC/4AuGy0DtLxSrcAAAAABJRU5ErkJggg=="),
        dither: image("iVBORw0KGgoAAAANSUhEUgAAAGQAAAAQCAYAAADgUdqDAAAAf0lEQVR4Xu3VsQnAMAxE0Tg7ZIh03n8KdxnCS6QNao5gK/6Be60wCA75SmtX336k1vN4rhv3p82VuP+uHti3HAiMA4Ep2R1C+9NHOyebLwTGgcA4EJj0DnlLdY6i3s+eK6qzIl8IjAOBcSAwwx0y+09Wf272fDVfCIwDgXEgMDd1/mt/o/f1cwAAAABJRU5ErkJggg==")
    )

}
