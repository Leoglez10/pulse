import Foundation

/// The fixed codes that a page may receive. None of them carries native error text.
public enum CallError: String, Error {
    case invalidArgument = "INVALID_ARGUMENT"
    case denied = "DENIED"
    case busy = "BUSY"
    case timeout = "TIMEOUT"
    case restarted = "BACKEND_RESTARTED"
    case unavailable = "UNAVAILABLE"
    case failed = "FAILED"
}

/// The peer broke the protocol, so its next frame cannot be trusted.
struct Violation: Error, Equatable {
    let rule: String
    init(_ rule: String) { self.rule = rule }
}

enum Wire {
    static let maxBody = 16384

    static func request(id: String, name: String) -> Data {
        let body = try! JSONEncoder().encode(Request(id: id, args: ["name": name]))
        return withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) } + body
    }

    private struct Request: Encodable {
        var v = 1
        let id: String
        var command = "greet"
        let args: [String: String]
    }
}

/// Splits a byte stream into frame bodies and never keeps more than one partial frame.
struct FrameReader {
    private var buffer = Data()

    var isEmpty: Bool { buffer.isEmpty }

    mutating func append(_ data: Data) throws -> [Data] {
        buffer.append(data)
        var bodies: [Data] = []
        while buffer.count >= 4 {
            let length = buffer.prefix(4).reduce(0) { $0 << 8 | Int($1) }
            if length > Wire.maxBody { throw Violation("oversized") }
            if buffer.count < 4 + length { break }
            bodies.append(Data(buffer.dropFirst(4).prefix(length)))
            buffer = Data(buffer.dropFirst(4 + length))
        }
        return bodies
    }
}

/// `{"v":1,"ready":true,"commands":["greet"]}` and nothing else.
struct Ready: Decodable {
    init(from decoder: Decoder) throws {
        let fields = try decoder.closed(["v", "ready", "commands"])
        guard try fields.decode(Int.self, forKey: "v") == 1,
              try fields.decode(Bool.self, forKey: "ready"),
              try fields.decode([String].self, forKey: "commands") == ["greet"]
        else { throw Violation("contract") }
    }
}

struct Reply: Decodable {
    let id: String
    let result: Result<String, CallError>

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: Key.self)
        let ok = try fields.decode(Bool.self, forKey: "ok")
        _ = try decoder.closed(["v", "id", "ok", ok ? "value" : "error"])
        guard try fields.decode(Int.self, forKey: "v") == 1 else { throw Violation("version") }
        id = try fields.decode(String.self, forKey: "id")
        if ok {
            result = .success(try fields.decode(String.self, forKey: "value"))
        } else {
            let code = try fields.decode(String.self, forKey: "error")
            result = .failure(code == CallError.invalidArgument.rawValue ? .invalidArgument : .failed)
        }
    }
}

struct Key: CodingKey, ExpressibleByStringLiteral {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init(stringLiteral value: String) { stringValue = value }
    init?(intValue: Int) { nil }
}

extension Decoder {
    /// Refuses an object with a missing or an extra key.
    func closed(_ keys: Set<String>) throws -> KeyedDecodingContainer<Key> {
        let fields = try container(keyedBy: Key.self)
        guard Set(fields.allKeys.map(\.stringValue)) == keys else { throw Violation("keys") }
        return fields
    }
}
