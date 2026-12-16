import Foundation

extension String {
    /// The length Kotlin's `String.length` gives, and the API counts: UTF-16 code units. An emoji
    /// is one `Character` but two or more units, so `count` would let past what the server refuses.
    var kotlinLength: Int { utf16.count }

    /// Kotlin's `take(max)` in UTF-16 units, without cutting a character in half: the longest
    /// prefix whose `kotlinLength` is at most `max`.
    func kotlinPrefix(_ max: Int) -> String {
        guard utf16.count > max else { return self }
        var units = 0
        var end = startIndex
        for index in indices {
            let next = self.index(after: index)
            let width = self[index..<next].utf16.count
            guard units + width <= max else { break }
            units += width
            end = next
        }
        return String(self[..<end])
    }
}
