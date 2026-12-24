import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("pulse-host: \(message)\n".utf8))
    exit(1)
}

/// Writes each event as one JSON line on standard output, with a monotonic time in nanoseconds.
enum Events {
    private static let queue = DispatchQueue(label: "pulse.events")

    static func write(_ event: String, _ fields: [String: Any] = [:]) {
        let line = fields.merging(["event": event, "t": DispatchTime.now().uptimeNanoseconds]) { $1 }
        queue.async {
            let data = try! JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes])
            try? FileHandle.standardOutput.write(contentsOf: data + Data("\n".utf8))
        }
    }

    static func flush() { queue.sync {} }
}
