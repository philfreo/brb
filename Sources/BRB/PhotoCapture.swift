@preconcurrency import AVFoundation
import AppKit

/// Takes a single photo with the default camera and saves it to
/// iCloud Drive > BRB (so it syncs off the Mac and survives if the Mac
/// is taken), falling back to ~/Pictures/BRB when iCloud Drive is off.
/// Only one capture runs at a time; state is handed between the main thread
/// and AVFoundation's callback queue sequentially.
final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private var session: AVCaptureSession?
    private var output: AVCapturePhotoOutput?
    private var completion: ((URL, Data) -> Void)?

    /// ~/Library/Mobile Documents/com~apple~CloudDocs, if iCloud Drive is enabled.
    static var iCloudDrive: URL? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue ? url : nil
    }

    static var usesICloud: Bool { iCloudDrive != nil }

    static var folder: URL {
        let base = iCloudDrive
            ?? FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("BRB", isDirectory: true)
    }

    static var isAuthorized: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    /// Creates the photos folder ahead of time, so the first alarm doesn't have
    /// to (and any iCloud Drive access prompt shows up now, not mid-theft).
    static func ensureFolder() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    static func requestAccess(_ done: @escaping @MainActor @Sendable (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { ok in
            Task { @MainActor in done(ok) }
        }
    }

    func capture(completion: @escaping (URL, Data) -> Void) {
        guard session == nil, Self.isAuthorized,
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device)
        else { return }
        let session = AVCaptureSession()
        session.sessionPreset = .photo
        let output = AVCapturePhotoOutput()
        guard session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        self.session = session
        self.output = output
        self.completion = completion

        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
            // Give auto-exposure a moment so the photo isn't black.
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) {
                output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let session = self.session
        let completion = self.completion
        self.session = nil
        self.output = nil
        self.completion = nil
        DispatchQueue.global().async { session?.stopRunning() }

        guard error == nil, let data = photo.fileDataRepresentation() else {
            NSLog("BRB: photo failed: \(String(describing: error))")
            return
        }
        let jpeg = NSBitmapImageRep(data: data)?.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) ?? data
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let url = Self.folder.appendingPathComponent("alarm-\(stamp).jpg")
            try jpeg.write(to: url)
            completion?(url, jpeg)
        } catch {
            NSLog("BRB: could not save photo: \(error)")
        }
    }
}
