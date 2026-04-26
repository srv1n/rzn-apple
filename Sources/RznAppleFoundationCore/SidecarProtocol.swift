import Foundation

public let providerID = "apple-foundation"
public let modelID = "system-language-model"
public let embeddingProviderID = "apple-naturallanguage"
public let protocolVersion = 1
public let rznAppleVersion = "0.1.0"

public struct GenerationOptionsWire: Codable, Sendable, Equatable {
    public var temperature: Double?
    public var maximumResponseTokens: Int?

    public init(temperature: Double? = nil, maximumResponseTokens: Int? = nil) {
        self.temperature = temperature
        self.maximumResponseTokens = maximumResponseTokens
    }
}

public struct SidecarRequest: Codable, Sendable, Equatable {
    public var id: String?
    public var type: String
    public var prompt: String?
    public var text: String?
    public var left: String?
    public var right: String?
    public var language: String?
    public var items: [EmbeddingBatchItemRequest]?
    public var instructions: String?
    public var options: GenerationOptionsWire?
    public var embeddingOptions: EmbeddingOptionsWire?
    public var schema: JSONValue?
    public var schemaName: String?
    public var includeSchemaInPrompt: Bool?
    public var adapterFile: String?
    public var adapterName: String?
    public var compileAdapter: Bool?

    public init(
        id: String? = nil,
        type: String,
        prompt: String? = nil,
        text: String? = nil,
        left: String? = nil,
        right: String? = nil,
        language: String? = nil,
        items: [EmbeddingBatchItemRequest]? = nil,
        instructions: String? = nil,
        options: GenerationOptionsWire? = nil,
        embeddingOptions: EmbeddingOptionsWire? = nil,
        schema: JSONValue? = nil,
        schemaName: String? = nil,
        includeSchemaInPrompt: Bool? = nil,
        adapterFile: String? = nil,
        adapterName: String? = nil,
        compileAdapter: Bool? = nil
    ) {
        self.id = id
        self.type = type
        self.prompt = prompt
        self.text = text
        self.left = left
        self.right = right
        self.language = language
        self.items = items
        self.instructions = instructions
        self.options = options
        self.embeddingOptions = embeddingOptions
        self.schema = schema
        self.schemaName = schemaName
        self.includeSchemaInPrompt = includeSchemaInPrompt
        self.adapterFile = adapterFile
        self.adapterName = adapterName
        self.compileAdapter = compileAdapter
    }
}

public enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let value):
            try container.encode(value)
        case .number(let value):
            try container.encode(value)
        case .string(let value):
            try container.encode(value)
        case .array(let value):
            try container.encode(value)
        case .object(let value):
            try container.encode(value)
        }
    }
}

public struct EmbeddingOptionsWire: Codable, Sendable, Equatable {
    public var language: String?
    public var model: String?
    public var pooling: String?
    public var format: String?
    public var precision: String?
    public var normalize: Bool?
    public var returnEmbedding: Bool?

    public init(
        language: String? = nil,
        model: String? = nil,
        pooling: String? = nil,
        format: String? = nil,
        precision: String? = nil,
        normalize: Bool? = nil,
        returnEmbedding: Bool? = nil
    ) {
        self.language = language
        self.model = model
        self.pooling = pooling
        self.format = format
        self.precision = precision
        self.normalize = normalize
        self.returnEmbedding = returnEmbedding
    }
}

public struct EmbeddingBatchItemRequest: Codable, Sendable, Equatable {
    public var id: String?
    public var text: String
    public var language: String?

    public init(id: String? = nil, text: String, language: String? = nil) {
        self.id = id
        self.text = text
        self.language = language
    }
}

public struct EmbeddingProviderInfo: Codable, Sendable, Equatable {
    public var id: String
    public var framework: String
    public var kind: String
    public var language: String
    public var dimension: Int?
    public var revision: Int?
    public var available: Bool

    public init(
        id: String,
        framework: String = "NaturalLanguage",
        kind: String,
        language: String,
        dimension: Int? = nil,
        revision: Int? = nil,
        available: Bool
    ) {
        self.id = id
        self.framework = framework
        self.kind = kind
        self.language = language
        self.dimension = dimension
        self.revision = revision
        self.available = available
    }
}

public struct ContextualEmbeddingInfo: Codable, Sendable, Equatable {
    public var id: String
    public var framework: String
    public var kind: String
    public var languages: [String]
    public var scripts: [String]
    public var dimension: Int
    public var maximumSequenceLength: Int
    public var revision: Int
    public var hasAssets: Bool

    public init(
        id: String,
        framework: String = "NaturalLanguage",
        kind: String = "contextual",
        languages: [String],
        scripts: [String],
        dimension: Int,
        maximumSequenceLength: Int,
        revision: Int,
        hasAssets: Bool
    ) {
        self.id = id
        self.framework = framework
        self.kind = kind
        self.languages = languages
        self.scripts = scripts
        self.dimension = dimension
        self.maximumSequenceLength = maximumSequenceLength
        self.revision = revision
        self.hasAssets = hasAssets
    }
}

public struct EmbeddingInfoEvent: Codable, Sendable, Equatable {
    public var type = "embedding_info"
    public var protocolVersion = RznAppleFoundationCore.protocolVersion
    public var providerId = embeddingProviderID
    public var requestId: String?
    public var providers: [EmbeddingProviderInfo]
    public var contextual: [ContextualEmbeddingInfo]
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        providers: [EmbeddingProviderInfo],
        contextual: [ContextualEmbeddingInfo] = [],
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.providers = providers
        self.contextual = contextual
        self.tsMs = tsMs
    }
}

public struct EmbeddingEvent: Codable, Sendable, Equatable {
    public var type = "embedding"
    public var providerId = embeddingProviderID
    public var modelId: String
    public var framework = "NaturalLanguage"
    public var kind: String
    public var requestId: String?
    public var language: String
    public var dimension: Int
    public var normalized: Bool
    public var textLength: Int
    public var embedding: [Double]
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        modelId: String,
        kind: String = "sentence",
        language: String,
        dimension: Int,
        normalized: Bool,
        textLength: Int,
        embedding: [Double],
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.modelId = modelId
        self.kind = kind
        self.language = language
        self.dimension = dimension
        self.normalized = normalized
        self.textLength = textLength
        self.embedding = embedding
        self.tsMs = tsMs
    }
}

public struct EmbeddingBatchItemEvent: Codable, Sendable, Equatable {
    public var type = "embedding_batch_item"
    public var providerId = embeddingProviderID
    public var id: String?
    public var modelId: String
    public var language: String
    public var dimension: Int
    public var normalized: Bool
    public var embedding: [Double]
    public var tsMs: Int64

    public init(
        id: String? = nil,
        modelId: String,
        language: String,
        dimension: Int,
        normalized: Bool,
        embedding: [Double],
        tsMs: Int64 = nowMs()
    ) {
        self.id = id
        self.modelId = modelId
        self.language = language
        self.dimension = dimension
        self.normalized = normalized
        self.embedding = embedding
        self.tsMs = tsMs
    }
}

public struct SimilarityEvent: Codable, Sendable, Equatable {
    public var type = "similarity"
    public var providerId = embeddingProviderID
    public var requestId: String?
    public var metric = "cosine"
    public var score: Double
    public var distance: Double
    public var modelId: String
    public var language: String
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        score: Double,
        modelId: String,
        language: String,
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.score = score
        self.distance = 1.0 - score
        self.modelId = modelId
        self.language = language
        self.tsMs = tsMs
    }
}

public struct AvailabilityEvent: Codable, Sendable, Equatable {
    public var type = "availability"
    public var protocolVersion = RznAppleFoundationCore.protocolVersion
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var ok: Bool
    public var availability: String
    public var reason: String?
    public var supportedLanguagesCount: Int?
    public var checkedAtMs: Int64

    public init(
        requestId: String? = nil,
        ok: Bool,
        availability: String,
        reason: String? = nil,
        supportedLanguagesCount: Int? = nil,
        checkedAtMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.ok = ok
        self.availability = availability
        self.reason = reason
        self.supportedLanguagesCount = supportedLanguagesCount
        self.checkedAtMs = checkedAtMs
    }
}

public struct StreamStartEvent: Codable, Sendable, Equatable {
    public var type = "stream_start"
    public var protocolVersion = RznAppleFoundationCore.protocolVersion
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var tsMs: Int64

    public init(requestId: String? = nil, tsMs: Int64 = nowMs()) {
        self.requestId = requestId
        self.tsMs = tsMs
    }
}

public struct SnapshotEvent: Codable, Sendable, Equatable {
    public var type = "snapshot"
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var sequence: UInt64
    public var content: String
    public var delta: String
    public var accumulatedLength: Int
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        sequence: UInt64,
        content: String,
        delta: String,
        accumulatedLength: Int,
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.sequence = sequence
        self.content = content
        self.delta = delta
        self.accumulatedLength = accumulatedLength
        self.tsMs = tsMs
    }
}

public struct StreamEndEvent: Codable, Sendable, Equatable {
    public var type = "stream_end"
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var content: String
    public var durationMs: UInt64
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        content: String,
        durationMs: UInt64,
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.content = content
        self.durationMs = durationMs
        self.tsMs = tsMs
    }
}

public struct ResponseEvent: Codable, Sendable, Equatable {
    public var type = "response"
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var content: String
    public var durationMs: UInt64
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        content: String,
        durationMs: UInt64,
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.content = content
        self.durationMs = durationMs
        self.tsMs = tsMs
    }
}

public struct StructuredResponseEvent: Codable, Sendable, Equatable {
    public var type = "structured_response"
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var schemaName: String
    public var content: JSONValue
    public var durationMs: UInt64
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        schemaName: String,
        content: JSONValue,
        durationMs: UInt64,
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.schemaName = schemaName
        self.content = content
        self.durationMs = durationMs
        self.tsMs = tsMs
    }
}

public struct AdapterInfoEvent: Codable, Sendable, Equatable {
    public var type = "adapter_info"
    public var protocolVersion = RznAppleFoundationCore.protocolVersion
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var source: String
    public var adapterFile: String?
    public var adapterName: String?
    public var loaded: Bool
    public var metadata: JSONValue?
    public var compatibleIdentifiers: [String]
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        source: String,
        adapterFile: String? = nil,
        adapterName: String? = nil,
        loaded: Bool,
        metadata: JSONValue? = nil,
        compatibleIdentifiers: [String] = [],
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.source = source
        self.adapterFile = adapterFile
        self.adapterName = adapterName
        self.loaded = loaded
        self.metadata = metadata
        self.compatibleIdentifiers = compatibleIdentifiers
        self.tsMs = tsMs
    }
}

public struct AdapterCompileEvent: Codable, Sendable, Equatable {
    public var type = "adapter_compile"
    public var protocolVersion = RznAppleFoundationCore.protocolVersion
    public var providerId = providerID
    public var modelId = modelID
    public var requestId: String?
    public var source: String
    public var adapterFile: String?
    public var adapterName: String?
    public var compiled: Bool
    public var durationMs: UInt64
    public var tsMs: Int64

    public init(
        requestId: String? = nil,
        source: String,
        adapterFile: String? = nil,
        adapterName: String? = nil,
        compiled: Bool,
        durationMs: UInt64,
        tsMs: Int64 = nowMs()
    ) {
        self.requestId = requestId
        self.source = source
        self.adapterFile = adapterFile
        self.adapterName = adapterName
        self.compiled = compiled
        self.durationMs = durationMs
        self.tsMs = tsMs
    }
}

public struct ErrorEvent: Codable, Sendable, Equatable {
    public var type = "error"
    public var providerId = providerID
    public var modelId = modelID
    public var id: String?
    public var requestId: String?
    public var code: String
    public var message: String
    public var tsMs: Int64

    public init(
        id: String? = nil,
        requestId: String? = nil,
        code: String,
        message: String,
        tsMs: Int64 = nowMs()
    ) {
        self.id = id
        self.requestId = requestId
        self.code = code
        self.message = message
        self.tsMs = tsMs
    }
}

public func jsonEncoder() -> JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return encoder
}

public func jsonDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}

public func encodeJSONLine<T: Encodable>(_ value: T) throws -> String {
    let data = try jsonEncoder().encode(value)
    return String(decoding: data, as: UTF8.self) + "\n"
}

public func nowMs() -> Int64 {
    Int64(Date().timeIntervalSince1970 * 1000)
}

public func monotonicDurationMs(since start: ContinuousClock.Instant) -> UInt64 {
    let elapsed = start.duration(to: ContinuousClock.now)
    let components = elapsed.components
    let seconds = UInt64(max(0, components.seconds))
    let attoseconds = UInt64(max(0, components.attoseconds))
    return seconds.saturatingMultiply(1000) + attoseconds / 1_000_000_000_000_000
}

public func snapshotDelta(previous: String, current: String) -> String {
    if current.hasPrefix(previous) {
        return String(current.dropFirst(previous.count))
    }
    return current
}

public func normalizedVector(_ vector: [Double]) -> [Double] {
    let magnitude = sqrt(vector.reduce(0.0) { $0 + $1 * $1 })
    guard magnitude > 0 else {
        return vector
    }
    return vector.map { $0 / magnitude }
}

public func cosineSimilarity(_ left: [Double], _ right: [Double]) -> Double {
    guard left.count == right.count, !left.isEmpty else {
        return 0.0
    }

    var dot = 0.0
    var leftNorm = 0.0
    var rightNorm = 0.0
    for index in left.indices {
        dot += left[index] * right[index]
        leftNorm += left[index] * left[index]
        rightNorm += right[index] * right[index]
    }

    let denominator = sqrt(leftNorm) * sqrt(rightNorm)
    guard denominator > 0 else {
        return 0.0
    }
    return dot / denominator
}

private extension UInt64 {
    func saturatingMultiply(_ rhs: UInt64) -> UInt64 {
        let (result, overflow) = multipliedReportingOverflow(by: rhs)
        return overflow ? UInt64.max : result
    }
}
