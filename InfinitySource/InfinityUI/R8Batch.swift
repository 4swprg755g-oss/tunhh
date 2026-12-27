import Foundation

/// R8 never assumes that a file extension or a reference match proves a valid layout.
struct R8File: Identifiable {
    let id: Int
    let url: URL
    let matches: Int
    let error: String?
    static func load(_ url:URL) throws -> R8Scan.Snapshot {
        let input = try InfinityInput.decode(AssetRead.read(url),name:url.lastPathComponent)
        return try R8Scan.Snapshot(input.bytes,name:input.name)
    }
    static func inspect(_ url:URL,index:Int) -> R8File {
        do {
            let snapshot = try load(url)
            return R8File(id:index,url:url,matches:snapshot.matches,error:nil)
        } catch {
            return R8File(id:index,url:url,matches:0,error:error.localizedDescription)
        }
    }
}
