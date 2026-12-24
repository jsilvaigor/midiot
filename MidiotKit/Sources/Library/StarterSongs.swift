import Foundation

/// The pieces bundled with the app. Each is copied into the library once: one the player
/// deleted stays deleted, and pieces added in a later version still arrive.
public enum StarterSongs {
    /// Those of the first version, which did not record what it had copied.
    public static let firstSet = ["Au clair de la lune", "Frère Jacques", "Ode to Joy"]

    public static func title(of url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    /// The bundled files to copy now, by title from last to first.
    /// - Parameter offered: titles copied before, whether or not they are still in the library.
    public static func toImport(from bundled: [URL], offered: [String], library: [SongEntry]) -> [URL] {
        let known = Set(offered).union(library.map(\.title))
        return bundled.filter { !known.contains(title(of: $0)) }.sorted { title(of: $0) > title(of: $1) }
    }
}
