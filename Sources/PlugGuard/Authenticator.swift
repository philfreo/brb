import Foundation
import LocalAuthentication

enum Authenticator {
    /// Asks for Touch ID (or the account password as a fallback).
    /// `reason` completes the sentence "PlugGuard is trying to …".
    static func authenticate(reason: String, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No way to authenticate at all (shouldn't happen on a Mac with a
            // login password). Don't lock the owner out of their own alarm.
            NSLog("PlugGuard: authentication unavailable: \(String(describing: error))")
            Task { @MainActor in completion(true) }
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            Task { @MainActor in completion(ok) }
        }
    }
}
