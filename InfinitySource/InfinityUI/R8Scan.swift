import Foundation

/// The reference omits rotation.z/w and scale.x/y in the Unity transform.
/// Names and identifiers in the reference are metadata, never editable floats.
enum R8Scan {
  // User-provided little-endian bytes. Reference only. Never used to choose the head or neck.
  static let hex = """
    74 54 6F 65 55 17 F9 B4 31 69 74 EB 4C 7B 5A BD
    0A 57 66 BB 1E 21 48 BA 2A C2 CF 3B 96 FB 28 3D
    FC FF 7F 3F 10 00 00 00 62 6F 6E 65 5F 4C 65 66
    74 5F 57 65 61 70 6F 6E 23 AA A6 B8 46 0A CD 70
    """
  static let signature = Data(hex.split(whereSeparator: { $0.isWhitespace }).map { UInt8($0,radix:16)! })
  static let labels = [
    "position.x", "position.y", "position.z",
    "rotation.x", "rotation.y", "rotation.z", "rotation.w",
    "scale.x", "scale.y", "scale.z",
  ]

  static func display(_ value: Float) -> String {
    String(format:"%.9g",locale:Locale(identifier:"en_US_POSIX"),Double(value))
  }
  static func littleHex(_ f:Float) -> String {
    var bits = f.bitPattern.littleEndian
    return withUnsafeBytes(of:&bits) { buf in
      buf.map { String(format:"%02X",$0) }.joined(separator:" ")
    }
  }
  enum Sex: String, CaseIterable, Identifiable {
    case male = "Nam", female = "Nữ"
    var id: String { rawValue }
    var rig: String { self == .male ? "BaseBoneMale_Mesh" : "BaseBoneFemale_Mesh" }
  }
  enum Part: String, CaseIterable, Identifiable {
    case head = "Đầu", neck = "Cổ"
    var id: String { rawValue }
  }
  struct Joint {
    let name: String
    let start: Int
    let values: [Float]
    func index(_ slot:Int) -> Int { start + 4 * slot }
  }
  struct Rig {
    let head, neck: Joint
    let renamed, attached, matchesR8: Bool
    func joint(_ part:Part) -> Joint { part == .head ? head : neck }
  }
  struct Failure: LocalizedError {
    let reason: String
    init(_ message:String) { reason = message }
    var errorDescription: String? { reason }
  }
  static let editable = [0,1,2,7,8,9]
  struct Snapshot {
    let bytes: Data
    let name: String
    let rigs: [Sex:Rig]
    var matches: Int { rigs.values.filter { $0.matchesR8 }.count }
    init(_ data:Data,name:String) throws {
      guard data.count <= 32*1024*1024, let layout = BodyLayout.match(data) else {
        throw Failure("Không nhận diện được bộ xương. Hãy chọn tệp assetindexer UnityFS chưa nén, tối đa 32 MB.")
      }
      var found: [Sex:Rig] = [:]
      for sex in Sex.allCases {
        let bones = layout.bones.filter { $0.rig == sex.rig }
        if bones.isEmpty { continue }
        func bone(_ key:Int) -> BodyLayout.Bone? { bones.first { $0.key == key } }
        guard let h = bone(0x8221786e), let n = bone(0x05c358a1), let c = bone(0xa41ff7b2),
              h.name == "bone_Head", (h.parent == n.key || h.parent == c.key),
              n.parent == c.key, c.parent == 0xc159af71, bone(c.parent) != nil else {
          throw Failure("Không xác minh được liên kết đầu, cổ và thân của mẫu " + sex.rawValue + ".")
        }
        let renamed = n.name == "bone_Head" && c.name == "bone_" && h.parent == n.key
        guard renamed || (n.name == "bone_Neck" && c.name == "bone_Spine1") else {
          throw Failure("Tên xương cổ hoặc thân không khớp cấu trúc đã biết của mẫu " + sex.rawValue + ".")
        }
        func read(_ b: BodyLayout.Bone) -> Joint {
          Joint(name:b.name,start:b.offset,values:(0..<10).map { UnityFSEngine.readFloat32(data,at:b.offset+4*$0) })
        }
        var match = false
        if let slot = bone(0xb8a6aa23), slot.name == "bone_Left_Weapon" {
          let p = slot.offset
          match = p >= 12 && p+68 <= data.count &&
            data[p-12..<p+20].elementsEqual(signature.prefix(32)) &&
            data[p+36..<p+68].elementsEqual(signature.suffix(32))
        }
        found[sex] = Rig(head:read(h),neck:read(n),renamed:renamed,attached:h.parent == c.key,matchesR8:match)
      }
      guard !found.isEmpty else { throw Failure("Thiếu cả hai bộ xương.") }
      self.rigs = found
      self.bytes = data
      self.name = name
    }
    func changes(_ draft:[Int:String]) throws -> [Int:Float] {
      var result: [Int:Float] = [:]
      for (key,text) in draft {
        let slot = rigs.values.lazy.flatMap { [$0.head,$0.neck] }.compactMap { joint in
          editable.first { joint.index($0) == key }
        }.first
        guard let i = slot, let number = BodyLayout.number(text),
              i < 7 || (number != 0 && abs(number) <= 100) else {
          throw Failure("Kiểm tra lại số Float32. Tỉ lệ phải khác 0 và có độ lớn tối đa 100.")
        }
        if UnityFSEngine.readFloat32(bytes,at:key).bitPattern != number.bitPattern { result[key] = number }
      }
      return result
    }
    func export(_ draft:[Int:String]) throws -> Data {
      let writes = try changes(draft)
      guard !writes.isEmpty else { throw Failure("Chưa thay đổi giá trị đầu hoặc cổ.") }
      guard let copy = BodyLayout.apply(writes,to:bytes), copy.count == bytes.count else {
        throw Failure("Không thể xác minh bản xuất.")
      }
      let check = try Snapshot(copy,name:name)
      let permitted = Set(writes.keys.flatMap { $0..<($0+4) })
      for i in bytes.indices where copy[i] != bytes[i] && !permitted.contains(i) {
        throw Failure("Có thay đổi ngoài vùng đã chọn. Đã dừng ghi.")
      }
      guard check.rigs.count == rigs.count, writes.allSatisfy({
        UnityFSEngine.readFloat32(copy,at:$0.key).bitPattern == $0.value.bitPattern
      }) else { throw Failure("Đọc lại Float32 không khớp. Đã dừng ghi.") }
      return copy
    }
  }
}
