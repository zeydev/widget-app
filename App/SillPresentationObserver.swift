import SwiftUI
import UIKit

/// SwiftUI onAppear precedes native sheet and navigation transitions. Observe
/// their completion without holding up any content or intercepting touches.
struct SillPresentationObserver: UIViewControllerRepresentable {
    let completion: (Bool) -> Void

    func makeUIViewController(context: Context) -> Observer {
        let observer = Observer()
        observer.view.backgroundColor = .clear
        observer.view.isUserInteractionEnabled = false
        observer.view.accessibilityElementsHidden = true
        observer.completion = completion
        return observer
    }

    func updateUIViewController(_ observer: Observer, context: Context) {
        observer.completion = completion
    }

    static func dismantleUIViewController(_ observer: Observer, coordinator: ()) {
        observer.completion = nil
    }

    final class Observer: UIViewController {
        var completion: ((Bool) -> Void)?
        private var finished = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            // A child inserted on return can appear while its parent is
            // still navigating. A cancelled transition never grants focus.
            if let transitionCoordinator,
               transitionCoordinator.animate(alongsideTransition: nil, completion: { [weak self] context in
                   self?.finish(cancelled: context.isCancelled)
               }) { return }
            finish(cancelled: transitionCoordinator?.isCancelled == true)
        }

        private func finish(cancelled: Bool) {
            guard !finished else { return }
            finished = true
            // In an already visible host UIKit can call back during a SwiftUI
            // update. Let that update finish and recheck for a new presentation.
            Task { @MainActor [weak self] in
                guard let self else { return }
                completion?(!cancelled && viewIfLoaded?.window != nil && presentedViewController == nil)
            }
        }
    }
}
