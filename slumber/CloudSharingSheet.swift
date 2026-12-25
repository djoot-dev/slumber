import CloudKit
import SwiftUI
import UIKit

/// Identifies an active `UICloudSharingController` presentation session.
struct ActiveCloudShareSession: Identifiable {
    let id = UUID()
    let share: CKShare
    let container: CKContainer
    let baby: Baby
}

/// SwiftUI wrapper around `UICloudSharingController` for inviting co-parents and caregivers
/// or managing access to an existing CloudKit zone-wide baby share.
struct CloudSharingSheet: UIViewControllerRepresentable {
    let share: CKShare
    let container: CKContainer
    let babyTitle: String
    let onDidSave: () -> Void
    let onDidStop: () -> Void
    let onError: (Error) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            babyTitle: babyTitle,
            onDidSave: onDidSave,
            onDidStop: onDidStop,
            onError: onError
        )
    }

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.delegate = context.coordinator
        controller.availablePermissions = [.allowReadWrite, .allowPrivate, .allowPublic]
        return controller
    }

    func updateUIViewController(_ uiViewController: UICloudSharingController, context: Context) {}

    final class Coordinator: NSObject, UICloudSharingControllerDelegate {
        let babyTitle: String
        let onDidSave: () -> Void
        let onDidStop: () -> Void
        let onError: (Error) -> Void

        init(
            babyTitle: String,
            onDidSave: @escaping () -> Void,
            onDidStop: @escaping () -> Void,
            onError: @escaping (Error) -> Void
        ) {
            self.babyTitle = babyTitle
            self.onDidSave = onDidSave
            self.onDidStop = onDidStop
            self.onError = onError
        }

        func itemTitle(for csc: UICloudSharingController) -> String? {
            babyTitle
        }

        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
            DispatchQueue.main.async {
                self.onError(error)
            }
        }

        func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
            DispatchQueue.main.async {
                self.onDidSave()
            }
        }

        func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
            DispatchQueue.main.async {
                self.onDidStop()
            }
        }
    }
}
