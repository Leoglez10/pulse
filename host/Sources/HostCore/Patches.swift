/// The two colors that `ui/src/patches.js` paints for a text.
public func patches(_ text: String) -> [[Int]] {
    var hash: UInt32 = 0x811c_9dc5
    for byte in text.utf8 { hash = (hash ^ UInt32(byte)) &* 0x0100_0193 }
    let level = { (index: UInt32) in Int((hash >> (index * 3)) & 7) * 32 + 16 }
    return [0, 3].map { [level($0), level($0 + 1), level($0 + 2)] }
}
