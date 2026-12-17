import Testing
import HydraModel
@testable import FriendsFeature

/// Port of Android's `ChatImagesTest`.
@Suite struct ChatImagesTests {
    private func image(_ width: Int?, _ height: Int?) -> ChatImage {
        ChatImage(id: "id", url: nil, width: width, height: height, spoiler: false)
    }

    @Test func oneImageKeepsItsShapeWithinTheBubble() {
        let wide = chatImageLayout([image(1568, 784)])
        #expect(wide.width == 280)
        #expect(wide.cells.map(\.height) == [140])

        let tall = chatImageLayout([image(400, 4000)])
        #expect(tall.width == 96)
        #expect(tall.cells.map(\.height) == [280])
    }

    @Test func anImageNotCheckedYetGetsAWideFrame() {
        let layout = chatImageLayout([image(nil, nil)])
        #expect(layout.width == 280)
        #expect(layout.cells.map(\.height) == [158])
    }

    @Test func severalImagesShareAGridWithTheFirstOfThreeOnTop() {
        let three = chatImageLayout(Array(repeating: image(800, 600), count: 3))
        #expect(three.columns == 2)
        #expect(three.cells.map(\.wide) == [true, false, false])

        let four = chatImageLayout(Array(repeating: image(800, 600), count: 4))
        #expect(four.cells.map(\.height) == [120, 120, 120, 120])
    }

    @Test func twoImagesSitSideBySide() {
        let two = chatImageLayout([image(800, 600), image(600, 800)])
        #expect(two.width == 280)
        #expect(two.columns == 2)
        #expect(two.cells.map(\.height) == [160, 160])
    }

    @Test func smallImagesAreNotScaledUp() {
        let small = chatImageLayout([image(200, 100)])
        #expect(small.width == 200)
        #expect(small.cells.map(\.height) == [100])
    }

    @Test func imageErrorsReadAsOnAndroid() {
        #expect(imageErrorText(.tooMany) == "Up to 4 images per message.")
        #expect(imageErrorText(.unsupported) == "Only images can be sent.")
        #expect(imageErrorText(.gifTooLarge) == "GIFs can be up to 8 MB.")
        #expect(imageErrorText(.tooLarge) == "Too large to send. Images in one message can add up to 16 MB.")
        #expect(imageErrorText(.unreadable) == "Couldn't read that image. Try another one.")
    }

    @Test func preparedImagePathsLoadAsFiles() {
        #expect(chatImageSource("/tmp/a.jpg") == "file:///tmp/a.jpg")
        #expect(chatImageSource("https://cdn.example.com/a.jpg") == "https://cdn.example.com/a.jpg")
        #expect(chatImageSource(nil) == nil)
        #expect(chatImageSource("") == nil)
    }
}
