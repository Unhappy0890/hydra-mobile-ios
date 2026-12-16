import CoreTransferable
import Foundation
import Photos
import UniformTypeIdentifiers

/// Sharing and saving a screenshot's full image: Android's ScreenshotExport.kt.
enum ScreenshotExport {
    private static let maxImageBytes = 32 * 1024 * 1024
    private static let sharedFileMaxAge: TimeInterval = 24 * 60 * 60

    struct File: Sendable {
        let data: Data
        let fileExtension: String
    }

    enum Failure: Error { case badResponse, tooLarge, notAllowed }

    /// Android's `canSaveToGallery`. Adding to Photos needs `NSPhotoLibraryAddUsageDescription`;
    /// without it the app would crash asking, so the menu item stays hidden instead.
    static var canSaveToPhotos: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSPhotoLibraryAddUsageDescription") != nil
    }

    static func download(_ url: String) async throws -> File {
        guard let url = URL(string: url) else { throw Failure.badResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw Failure.badResponse }
        guard data.count <= maxImageBytes else { throw Failure.tooLarge }
        return File(data: data, fileExtension: fileExtension(of: data))
    }

    static func fileExtension(of data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count > 3, bytes[0] == 0x89, bytes[1] == UInt8(ascii: "P") { return "png" }
        if bytes.count > 11, String(decoding: bytes[8..<12], as: UTF8.self) == "WEBP" { return "webp" }
        return "jpg"
    }

    /// Writes the image where the share sheet can read it, sweeping files older than a day.
    static func shareFile(url: String, id: String) async throws -> URL {
        let file = try await download(url)
        let folder = FileManager.default.temporaryDirectory.appending(path: "shared", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let cutoff = Date.now.addingTimeInterval(-sharedFileMaxAge)
        for old in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            let modified = (try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified < cutoff { try? FileManager.default.removeItem(at: old) }
        }
        let target = folder.appending(path: "screenshot-\(id).\(file.fileExtension)")
        try file.data.write(to: target, options: .atomic)
        return target
    }

    static func saveToPhotos(url: String) async throws {
        guard canSaveToPhotos else { throw Failure.notAllowed }
        // Ask first, so the prompt follows the tap and a refusal costs no download. Restricted
        // (parental controls) can't add either.
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw Failure.notAllowed }
        let file = try await download(url)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: file.data, options: nil)
        }
    }
}

/// What `ShareLink` sends: the full image, downloaded when the person picks where to send it.
struct ScreenshotImage: Transferable {
    let url: String
    let id: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .image) { item in
            SentTransferredFile(try await ScreenshotExport.shareFile(url: item.url, id: item.id))
        }
    }
}
