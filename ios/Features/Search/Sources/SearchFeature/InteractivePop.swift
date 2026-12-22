import SwiftUI
import UIKit

struct InteractivePopObserver: UIViewControllerRepresentable {
    let onStart: @MainActor () -> Void
    let onCancel: @MainActor (UISearchController?) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onStart = onStart
        controller.onCancel = onCancel
    }

    final class Controller: UIViewController {
        var onStart: @MainActor () -> Void = {}
        var onCancel: @MainActor (UISearchController?) -> Void = { _ in }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard let coordinator = transitionCoordinator, coordinator.isInteractive else { return }
            onStart()
            coordinator.animate(alongsideTransition: nil) { [weak self] context in
                MainActor.assumeIsolated {
                    guard let self, context.isCancelled else { return }
                    self.onCancel(self.navigationController?.topViewController?.navigationItem.searchController)
                }
            }
        }
    }
}
