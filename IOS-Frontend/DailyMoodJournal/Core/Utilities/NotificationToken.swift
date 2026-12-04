import Foundation

/// RAII wrapper for a `NotificationCenter` observer token that automatically
/// unregisters on deallocation without requiring non-isolated access in `@MainActor` classes.
final class NotificationToken: @unchecked Sendable {
    private let token: NSObjectProtocol
    private let notificationCenter: NotificationCenter

    init(
        notificationCenter: NotificationCenter = .default,
        name: Notification.Name,
        queue: OperationQueue? = .main,
        using block: @escaping @Sendable (Notification) -> Void
    ) {
        self.notificationCenter = notificationCenter
        self.token = notificationCenter.addObserver(
            forName: name,
            object: nil,
            queue: queue,
            using: block
        )
    }

    deinit {
        notificationCenter.removeObserver(token)
    }
}
