import Foundation

/// Stores user-added scenario photos inside the app's sandboxed container
/// (Application Support/UserPhotos). Only the downscaled JPEG is kept —
/// the original never leaves the picker.
enum UserPhotoStore {
    static var directory: URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("UserPhotos", isDirectory: true)
    }

    static func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    /// Saves the (already downscaled) JPEG and returns its file name.
    static func save(jpegData: Data, scenarioID: String) throws -> String {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)
        let fileName = "\(scenarioID).jpg"
        try jpegData.write(to: url(for: fileName), options: .atomic)
        return fileName
    }

    static func delete(fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }
}
