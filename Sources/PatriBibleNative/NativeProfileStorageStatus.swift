import SwiftUI

struct NativeProfileStorageStatus: View {
    let code: String?
    let available: Bool
    let identifier: String

    var body: some View {
        if let message {
            Text(message).accessibilityIdentifier(identifier)
        }
    }

    private var message: String? {
        if code == "LOCAL_PROFILE_LIMIT" {
            return "This change would exceed the portable profile limit and was not saved. Remove some personal records before adding more."
        }
        return code == nil && available ? nil : "Local storage is unavailable. Changes have not been saved."
    }
}
