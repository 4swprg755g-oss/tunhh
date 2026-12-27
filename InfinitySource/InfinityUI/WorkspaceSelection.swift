import Foundation

struct WorkspaceSelection {
    enum Page: Equatable { case original, editor }
    private(set) var active = Page.original
    private(set) var hasOpenedEditor = false
    mutating func select(_ next:Page) {
        if next == .editor { hasOpenedEditor = true }
        active = next
    }
}

enum InfinityWorkspaceFiles {
    static let folderName = "Infinity"
    private static let reserve = "Infinity-" + UUID().uuidString
    static var documents: URL {
        let root = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
        return location(in:root)
    }
    static func location(in root:URL) -> URL {
        let fm = FileManager.default
        let dir = root.appendingPathComponent(folderName,isDirectory:true)
        // A preexisting link must never redirect the editor to a host directory.
        if let attrs = try? fm.attributesOfItem(atPath:dir.path) {
            if attrs[.type] as? FileAttributeType == .typeDirectory { return dir }
            let alternate = root.appendingPathComponent(reserve,isDirectory:true)
            try? fm.createDirectory(at:alternate,withIntermediateDirectories:false)
            return alternate
        }
        try? fm.createDirectory(at:dir,withIntermediateDirectories:false)
        return dir
    }
}
