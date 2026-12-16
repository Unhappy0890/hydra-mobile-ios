import SwiftUI
import HydraDesign
import HydraUI

/// Android's snackbar as a glass toast over the tab bar. Holds 4 s, swipe down to dismiss,
/// announced to VoiceOver. See the "Sheets, dialogs & toasts" artboard.
struct ToastHost: View {
    @Binding var toast: Toast?
    /// From the bottom of the safe area: over the tab bar, and over the offline banner while it shows.
    var bottomInset: CGFloat

    var body: some View {
        ZStack {
            if let toast {
                ToastView(toast: toast) { self.toast = nil }
                    .id(toast.id)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: toast.id) {
                        AccessibilityNotification.Announcement(toast.message).post()
                        try? await Task.sleep(for: .seconds(4))
                        if self.toast?.id == toast.id { self.toast = nil }
                    }
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.25), value: toast?.id)
        .padding(.horizontal, 16)
        .padding(.bottom, bottomInset)
    }
}

private struct ToastView: View {
    let toast: Toast
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            switch toast.style {
            case .success: Image(systemName: "checkmark").foregroundStyle(HydraColors.brandTeal)
            case .failure: Image(systemName: "exclamationmark.circle").foregroundStyle(HydraColors.errorText)
            case .info: EmptyView()
            }
            Text(toast.message)
                .font(HydraFont.bodyLarge)
                .foregroundStyle(HydraColors.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action = toast.action {
                Button(action.title) {
                    action.perform()
                    dismiss()
                }
                .hydraButton(.outline, size: .regular)
            }
        }
        .fontWeight(.semibold)
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 52)
        .hydraGlass()
        .gesture(DragGesture(minimumDistance: 10).onEnded { if $0.translation.height > 20 { dismiss() } })
    }
}
