import SwiftUI

extension View {
    /// Android's bottom sheets wrap their content; an iOS sheet takes fixed detents. This measures
    /// the content and offers that height as the sheet's only detent, so the sheet fits what it
    /// shows at every text size. Content taller than the screen stops at the large detent and
    /// scrolls.
    func fittedSheet() -> some View {
        modifier(FittedSheet())
    }
}

private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat?

    func body(content: Content) -> some View {
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(height.map { [.height($0)] } ?? [.medium])
    }
}
