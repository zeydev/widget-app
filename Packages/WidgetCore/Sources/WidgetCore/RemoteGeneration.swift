import Foundation

// MARK: - Bridge event

/// One event from the generation stream. The bridge wraps the pipeline's
/// events in a `render-request` envelope; `done`, `error`, `checked`,
/// `repair`, `revise`, and `judge` pass through untouched.
public enum RemoteGenerationEvent: Sendable, Equatable {
    case delta(String)
    case partial(Data)
    case checked(Bool)
    case repair
    case revise(images: Int)
    case judge(pick: Int, count: Int)
    /// `web` holds the live values the server already has for this design.
    case renderRequest(id: String, design: Data, sizes: [WidgetSize], web: [String: JSONValue]?)
    /// Code to run, measure and photograph on this iPhone.
    case penRequest(id: String, job: PenJob)
    /// Live values for the design as it streams in.
    case values([String: JSONValue])
    case step(id: String, label: String, status: BuildStep.Status)
    case tool(id: String, name: String, detail: String?, status: BuildStep.Status)
    /// Sill is not sure what the user means. The stream ends after this.
    case ask(question: String, options: [String], connectorID: String? = nil)
    /// A real picture from the web that goes where the design says "attached".
    case picture(url: URL, credit: String)
    case done(design: Data, ok: Bool)
    case error(String)
    case other(type: String)

    /// Parses one SSE `data:` payload. Returns nil for malformed input so a
    /// garbled line never stalls the chat.
    public static func parse(_ text: String) -> RemoteGenerationEvent? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any],
              let type = dictionary["type"] as? String
        else { return nil }

        switch type {
        case "delta":
            return .delta(dictionary["text"] as? String ?? "")
        case "partial":
            guard let design = dictionary["design"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: design)
            else { return nil }
            return .partial(data)
        case "checked":
            let result = dictionary["result"] as? [String: Any]
            return .checked(result?["ok"] as? Bool ?? false)
        case "repair":
            return .repair
        case "revise":
            return .revise(images: dictionary["images"] as? Int ?? 0)
        case "judge":
            return .judge(
                pick: dictionary["pick"] as? Int ?? 0,
                count: dictionary["count"] as? Int ?? 0
            )
        case "render-request":
            guard let id = dictionary["id"] as? String,
                  let design = dictionary["design"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: design),
                  let rawSizes = dictionary["sizes"] as? [String]
            else { return nil }
            let sizes = rawSizes.compactMap(WidgetSize.init(rawValue:))
            guard !sizes.isEmpty else { return nil }
            return .renderRequest(id: id, design: data, sizes: sizes, web: webValues(dictionary))
        case "pen-request":
            guard let id = dictionary["id"] as? String,
                  let pen = dictionary["pen"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: pen),
                  let job = try? JSONDecoder().decode(PenJob.self, from: data)
            else { return nil }
            return .penRequest(id: id, job: job)
        case "values":
            return webValues(dictionary).map { .values($0) }
        case "step":
            guard let id = dictionary["id"] as? String, let label = dictionary["label"] as? String,
                  let status = (dictionary["state"] as? String).flatMap(BuildStep.Status.init(rawValue:))
            else { return nil }
            return .step(id: id, label: label, status: status)
        case "tool":
            guard let id = dictionary["id"] as? String, let name = dictionary["name"] as? String,
                  let status = (dictionary["state"] as? String).flatMap(BuildStep.Status.init(rawValue:))
            else { return nil }
            return .tool(id: id, name: name, detail: dictionary["detail"] as? String, status: status)
        case "ask":
            guard let question = dictionary["question"] as? String, !question.isEmpty else { return nil }
            return .ask(question: question, options: dictionary["options"] as? [String] ?? [],
                        connectorID: dictionary["connectorId"] as? String)
        case "picture":
            guard let url = (dictionary["url"] as? String).flatMap(URL.init(string:)), url.scheme == "https"
            else { return nil }
            return .picture(url: url, credit: dictionary["credit"] as? String ?? url.host ?? "")
        case "done":
            guard let design = dictionary["design"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: design)
            else { return nil }
            return .done(design: data, ok: dictionary["ok"] as? Bool ?? true)
        case "error":
            return .error(dictionary["message"] as? String ?? "Generation failed.")
        default:
            return .other(type: type)
        }
    }
}

private func webValues(_ event: [String: Any]) -> [String: JSONValue]? {
    (event["web"] as? [String: Any])
        .flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        .flatMap { try? JSONDecoder().decode([String: JSONValue].self, from: $0) }
}

// MARK: - SSE line splitting

/// Splits a byte stream into SSE event payloads. `\r\n\r\n` also ends an
/// event, matching the HTTP transport the bridge runs on.
public struct SSEEventSplitter: Sendable {
    private var buffer = Data()

    public init() {}

    public mutating func append(_ chunk: Data) -> [String] {
        buffer.append(chunk)
        var events: [String] = []
        while let range = Self.eventRange(in: buffer) {
            let block = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
            buffer = buffer.subdata(in: range.upperBound..<buffer.endIndex)
            if let payload = Self.payload(in: block) {
                events.append(payload)
            }
        }
        return events
    }

    private static func eventRange(in data: Data) -> Range<Data.Index>? {
        let doubleLF = Data([0x0A, 0x0A])
        let crlfCrlf = Data([0x0D, 0x0A, 0x0D, 0x0A])
        // `\n\n` also matches inside `\r\n\r\n`, so take whichever boundary
        // starts first rather than preferring one kind outright.
        switch (data.range(of: doubleLF), data.range(of: crlfCrlf)) {
        case let (lf?, crlf?):
            return lf.lowerBound <= crlf.lowerBound ? lf : crlf
        case let (lf?, nil):
            return lf
        case let (nil, crlf?):
            return crlf
        case (nil, nil):
            return nil
        }
    }

    private static func payload(in block: Data) -> String? {
        guard let text = String(data: block, encoding: .utf8) else { return nil }
        var lines: [String] = []
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine)
            if line.hasSuffix("\r") { line.removeLast() }
            if line.hasPrefix("data:") {
                var value = String(line.dropFirst(5))
                if value.hasPrefix(" ") { value.removeFirst() }
                lines.append(value)
            }
        }
        let joined = lines.joined()
        return joined.isEmpty ? nil : joined
    }
}

// MARK: - Request and render-back bodies

public struct RemoteGenerationRequest: Encodable, Sendable {
    public let mode: String
    public let prompt: String
    public let sizes: [String]
    public let model: String?

    public init(mode: String, prompt: String, sizes: [WidgetSize], model: String?) {
        self.mode = mode
        self.prompt = prompt
        self.sizes = sizes.map(\.rawValue)
        self.model = model
    }
}

/// One rendered appearance handed back to the bridge for a render request.
public struct RemoteRenderImage: Encodable, Sendable {
    public enum Preview: String, Encodable, Sendable { case tinted, accessories }
    public let preview: Preview?
    public let size: String
    public let dark: Bool
    public let mediaType: String
    public let data: String

    public init(size: WidgetSize, dark: Bool, data: Data, preview: Preview? = nil, mediaType: String = "image/png") {
        self.preview = preview
        self.size = size.rawValue
        self.dark = dark
        self.mediaType = mediaType
        self.data = data.base64EncodedString()
    }
}

public struct RemoteRenderBack: Encodable, Sendable {
    public let id: String
    public let images: [RemoteRenderImage]
    /// Set when the pictures answer a pen-request.
    public let report: PenReport?

    public init(id: String, images: [RemoteRenderImage], report: PenReport? = nil) {
        self.id = id
        self.report = report
        // Match ai/render-images.ts. Keep ordinary renders first and reserve
        // space for the request ID and JSON keys in the 8 MiB request.
        var remaining = 8 * 1024 * 1024 - 4096
        var accepted: [RemoteRenderImage] = []
        for image in images.filter({ $0.preview == nil }) + images.filter({ $0.preview != nil }) {
            let count = image.data.utf8.count
            guard count > 0, count <= 2 * 1024 * 1024, count <= remaining else { continue }
            accepted.append(image)
            remaining -= count
            if accepted.count == 12 { break }
        }
        self.images = accepted
    }
}
