import SwiftUI
import UIKit

struct HoldToTalkGesture: UIGestureRecognizerRepresentable {
    let onBegin: () -> Void
    let onMove: (Bool) -> Void
    let onEnd: (Bool) -> Void

    final class Coordinator {
        var startY: CGFloat?
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.12
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        // Window coordinates stay fixed when the composer moves to dismiss the keyboard.
        let y = recognizer.location(in: recognizer.view?.window).y
        let coordinator = context.coordinator
        let draggedUp = coordinator.startY.map { y < $0 - 56 } ?? false
        switch recognizer.state {
        case .began:
            coordinator.startY = y
            onBegin()
        case .changed:
            onMove(draggedUp)
        case .ended, .cancelled, .failed:
            guard coordinator.startY != nil else { return }
            coordinator.startY = nil
            onEnd(recognizer.state != .ended || draggedUp)
        default:
            break
        }
    }
}
