import Foundation

/// Optional push alert to a phone via ntfy (https://ntfy.sh, free, or
/// self-hosted). Install the ntfy app, subscribe to a hard-to-guess topic,
/// and paste the topic URL (e.g. https://ntfy.sh/my-secret-topic-123) into
/// PlugGuard.
enum PhoneAlert {
    private static var url: URL? {
        let s = Settings.shared.phoneAlertURL
        guard !s.isEmpty, let url = URL(string: s), url.scheme == "https" || url.scheme == "http" else { return nil }
        return url
    }

    static var isConfigured: Bool { url != nil }

    static func send(title: String, message: String) {
        guard let url else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(title, forHTTPHeaderField: "Title")
        request.setValue("urgent", forHTTPHeaderField: "Priority")
        request.setValue("rotating_light", forHTTPHeaderField: "Tags")
        request.httpBody = Data(message.utf8)
        URLSession.shared.dataTask(with: request) { _, _, error in
            if let error { NSLog("PlugGuard: phone alert failed: \(error)") }
        }.resume()
    }

    static func sendPhoto(_ jpeg: Data, filename: String) {
        guard let url else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue(filename, forHTTPHeaderField: "Filename")
        request.setValue("Photo from your Mac's camera", forHTTPHeaderField: "Message")
        request.setValue("urgent", forHTTPHeaderField: "Priority")
        request.httpBody = jpeg
        URLSession.shared.dataTask(with: request) { _, _, error in
            if let error { NSLog("PlugGuard: photo alert failed: \(error)") }
        }.resume()
    }
}
