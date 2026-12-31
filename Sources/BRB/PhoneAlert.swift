import Foundation
import Network

/// Optional push alert to a phone via ntfy (https://ntfy.sh, free, or
/// self-hosted). Install the ntfy app, subscribe to a hard-to-guess topic,
/// and paste the topic URL (e.g. https://ntfy.sh/my-secret-topic-123) into
/// BRB.
enum PhoneAlert {
    /// Why an alert can't be or wasn't sent, in words for the user. Never
    /// contains the topic URL, which works like a password.
    struct Failure: Error {
        let message: String
        static let httpBlocked = Failure(message: "macOS blocks http:// to this address. Use an https:// address, or a .local name for a server on your own network.")
    }

    static var isConfigured: Bool { (try? address(from: Settings.shared.phoneAlertURL).get()) != nil }

    /// Set when the saved address may not work. Which IP addresses macOS lets
    /// an app reach over http:// depends on its version.
    static var warning: String? {
        guard let url = try? address(from: Settings.shared.phoneAlertURL).get(),
              url.scheme?.lowercased() == "http", let host = url.host, isIPAddress(host) else { return nil }
        return "macOS may block http:// to an IP address. Use Send test to check that alerts reach your phone."
    }

    /// Saves what the owner typed, or returns why it can't be used and keeps
    /// the old address. Saving an empty address turns phone alerts off.
    static func save(_ text: String, allowEmpty: Bool) -> Failure? {
        if allowEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Settings.shared.phoneAlertURL = ""
            return nil
        }
        switch address(from: text) {
        case .failure(let failure):
            return failure
        case .success(let url):
            Settings.shared.phoneAlertURL = url.absoluteString
            return nil
        }
    }

    /// Checks a topic address, adding or upgrading to https:// when that's the
    /// only way it can work.
    static func address(from text: String) -> Result<URL, Failure> {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Spaces are fine in the query, where URLComponents encodes them.
        let query = text.firstIndex(of: "?") ?? text.endIndex
        let mustBeSolid = text[..<query] + text[query...].replacingOccurrences(of: " ", with: "")
        let hasScheme = text.contains("://")
        guard mustBeSolid.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              var parts = URLComponents(string: hasScheme ? text : "https://" + text),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = parts.host, !host.isEmpty,
              // Without a scheme, a local server could be either.
              hasScheme || isPublicName(host),
              parts.path.contains(where: { $0 != "/" }),
              // https://https://ntfy.sh/topic
              !(["http", "https"].contains(host.lowercased()) && parts.path.hasPrefix("//")),
              // `port` is nil for a number too large to parse.
              parts.rangeOfPort?.isEmpty ?? true || (1...65535).contains(parts.port ?? 0)
        else {
            return .failure(Failure(message: "Enter the full topic address, starting with https:// and ending with the topic, like https://ntfy.sh/your-secret-topic."))
        }
        if scheme == "http", isPublicName(host) {
            guard parts.port == nil else { return .failure(.httpBlocked) }
            parts.scheme = "https"
        }
        guard let url = parts.url else { return .failure(Failure(message: "That address isn't valid.")) }
        return .success(url)
    }

    /// Names like ntfy.sh, which App Transport Security never lets an app
    /// reach over http://. It allows .local and single-word names. For IP
    /// addresses, see `warning`.
    private static func isPublicName(_ host: String) -> Bool {
        let name = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return name.contains(".") && !name.hasSuffix(".local") && !isIPAddress(name)
    }

    private static func isIPAddress(_ host: String) -> Bool { host.contains(":") || IPv4Address(host) != nil }

    /// `completion` gets nil once the server has accepted the alert.
    static func send(
        title: String, message: String, timeout: TimeInterval = 60,
        completion: @escaping @MainActor (Failure?) -> Void = { _ in }
    ) {
        post("phone alert", completion) { request in
            request.httpMethod = "POST"
            request.timeoutInterval = timeout
            request.setValue(title, forHTTPHeaderField: "Title")
            request.setValue("urgent", forHTTPHeaderField: "Priority")
            request.setValue("rotating_light", forHTTPHeaderField: "Tags")
            request.httpBody = Data(message.utf8)
        }
    }

    static func sendPhoto(
        _ jpeg: Data, filename: String,
        completion: @escaping @MainActor (Failure?) -> Void = { _ in }
    ) {
        post("photo alert", completion) { request in
            request.httpMethod = "PUT"
            request.setValue(filename, forHTTPHeaderField: "Filename")
            request.setValue("Photo from your Mac's camera", forHTTPHeaderField: "Message")
            request.setValue("urgent", forHTTPHeaderField: "Priority")
            request.httpBody = jpeg
        }
    }

    private static func post(
        _ name: String, _ completion: @escaping @MainActor (Failure?) -> Void, prepare: (inout URLRequest) -> Void
    ) {
        let saved = Settings.shared.phoneAlertURL
        let finish: @Sendable (Failure?) -> Void = { failure in
            if let failure, !saved.isEmpty { NSLog("%@", "BRB: \(name) failed: \(failure.message)") }
            Task { @MainActor in completion(failure) }
        }
        switch address(from: saved) {
        case .failure(let failure):
            finish(failure)
        case .success(let url):
            var request = URLRequest(url: url)
            prepare(&request)
            let task = URLSession.shared.dataTask(with: request) { _, response, error in
                finish(failure(response, error))
            }
            task.delegate = RedirectGuard()
            task.resume()
        }
    }

    private static func failure(_ response: URLResponse?, _ error: Error?) -> Failure? {
        if let error {
            if (error as? URLError)?.code == .appTransportSecurityRequiresSecureConnection { return .httpBlocked }
            // Not "\(error)", which includes the topic URL.
            return Failure(message: error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard !(200..<300).contains(status) else { return nil }
        return Failure(message: "The server answered with HTTP \(status) (\(HTTPURLResponse.localizedString(forStatusCode: status))).")
    }
}

/// Stops redirects that would turn the alert into an empty GET. The new page
/// (often a login form) can answer 200 although nothing was delivered.
private final class RedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(request.httpMethod == task.originalRequest?.httpMethod ? request : nil)
    }
}
