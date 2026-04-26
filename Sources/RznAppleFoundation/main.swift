import Foundation
import FoundationModels
import NaturalLanguage
import RznAppleFoundationCore

enum SidecarFailure: Error, CustomStringConvertible {
    case usage(String)
    case unavailable(String)
    case unsupportedRequest(String)
    case missingPrompt
    case missingText
    case missingSchema
    case invalidSchema(String)
    case missingAdapter
    case invalidAdapter(String)
    case embeddingUnavailable(String)
    case vectorUnavailable(String)

    var description: String {
        switch self {
        case .usage(let message), .unavailable(let message), .unsupportedRequest(let message):
            return message
        case .missingPrompt:
            return "prompt is required"
        case .missingText:
            return "text is required"
        case .missingSchema:
            return "schema is required"
        case .invalidSchema(let message):
            return "invalid schema: \(message)"
        case .missingAdapter:
            return "adapter file or adapter name is required"
        case .invalidAdapter(let message):
            return "invalid adapter: \(message)"
        case .embeddingUnavailable(let language):
            return "No sentence embedding is available for language \(language)."
        case .vectorUnavailable(let language):
            return "Could not produce a sentence embedding vector for language \(language)."
        }
    }

    var code: String {
        switch self {
        case .usage:
            return "usage"
        case .unavailable:
            return "unavailable"
        case .unsupportedRequest:
            return "unsupported_request"
        case .missingPrompt:
            return "missing_prompt"
        case .missingText:
            return "missing_text"
        case .missingSchema:
            return "missing_schema"
        case .invalidSchema:
            return "invalid_schema"
        case .missingAdapter:
            return "missing_adapter"
        case .invalidAdapter:
            return "invalid_adapter"
        case .embeddingUnavailable:
            return "embedding_unavailable"
        case .vectorUnavailable:
            return "vector_unavailable"
        }
    }
}

struct CLIFlags {
    var command: String
    var values: [String: String]
    var bools: Set<String>
    var positionals: [String]
}

@main
struct RznAppleFoundationCLI {
    static func main() async {
        do {
            try await run()
        } catch let failure as SidecarFailure {
            emitBestEffort(ErrorEvent(code: failure.code, message: failure.description), toStdErr: false)
            exit(failure.code == "usage" ? 64 : 1)
        } catch {
            emitBestEffort(ErrorEvent(code: "runtime_error", message: String(describing: error)), toStdErr: false)
            exit(1)
        }
    }

    static func run() async throws {
        let flags = try parseFlags(normalizeArgs(Array(CommandLine.arguments.dropFirst())))
        switch flags.command {
        case "availability":
            emit(availabilityEvent(requestId: nil))
        case "ask":
            let request = try requestFromFlags(flags, type: "generate")
            try await ask(request)
        case "generate":
            let request = try requestFromFlags(flags, type: "generate")
            try await generate(request)
        case "structured", "generate-structured":
            let request = try structuredRequestFromFlags(flags)
            try await structured(request)
        case "adapter-info":
            let request = try adapterRequestFromFlags(flags)
            emit(try adapterInfoEvent(request))
        case "adapter-compile":
            let request = try adapterRequestFromFlags(flags)
            emit(try await adapterCompileEvent(request))
        case "adapter-clean":
            try SystemLanguageModel.Adapter.removeObsoleteAdapters()
            emit(AdapterCompileEvent(source: "cleanup", compiled: true, durationMs: 0))
        case "stream":
            let request = try requestFromFlags(flags, type: "stream")
            try await stream(request)
        case "embed-info":
            emit(embeddingInfoEvent(requestId: nil))
        case "embed":
            try embedCLI(flags)
        case "embed-batch":
            try embedBatchCLI(flags)
        case "similarity":
            try similarityCLI(flags)
        case "serve":
            try await serve()
        case "mcp":
            try await mcp()
        case "chat":
            try await chat(flags)
        case "version", "--version":
            print("rzn-apple-foundation \(rznAppleVersion)")
        case "help", "--help", "-h":
            printUsage()
        default:
            throw SidecarFailure.usage("unknown command '\(flags.command)'. Run `rzn-apple-foundation help`.")
        }
    }

    static func normalizeArgs(_ args: [String]) throws -> [String] {
        guard let first = args.first else {
            throw SidecarFailure.usage("missing command or prompt. Run `rzn-apple-foundation help`.")
        }

        let knownCommands: Set<String> = [
            "availability", "ask", "generate", "structured", "generate-structured", "adapter-info", "adapter-compile", "adapter-clean", "stream", "embed-info", "embed", "embed-batch", "similarity", "serve", "mcp", "chat",
            "help", "--help", "-h", "version", "--version"
        ]
        if knownCommands.contains(first) {
            return args
        }
        if first.hasPrefix("--") {
            return ["ask"] + args
        }
        let optionStart = args.firstIndex { $0.hasPrefix("--") } ?? args.endIndex
        let prompt = args[..<optionStart].joined(separator: " ")
        return ["ask", "--prompt", prompt] + Array(args[optionStart...])
    }

    static func parseFlags(_ args: [String]) throws -> CLIFlags {
        guard let command = args.first else {
            throw SidecarFailure.usage("missing command. Run `rzn-apple-foundation help`.")
        }

        var values: [String: String] = [:]
        var bools = Set<String>()
        var positionals: [String] = []
        var index = 1
        while index < args.count {
            let arg = args[index]
            guard arg.hasPrefix("--") else {
                positionals.append(arg)
                index += 1
                continue
            }
            let key = String(arg.dropFirst(2))
            if key == "stdin" || key == "json" || key == "normalize" || key == "no-normalize" || key == "return-embedding" || key == "no-schema-in-prompt" || key == "compile-adapter" {
                bools.insert(key)
                index += 1
                continue
            }
            let nextIndex = index + 1
            guard nextIndex < args.count else {
                throw SidecarFailure.usage("missing value for --\(key)")
            }
            values[key] = args[nextIndex]
            index += 2
        }
        return CLIFlags(command: command, values: values, bools: bools, positionals: positionals)
    }

    static func requestFromFlags(_ flags: CLIFlags, type: String) throws -> SidecarRequest {
        let prompt: String?
        if flags.bools.contains("stdin") {
            prompt = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)
        } else {
            prompt = flags.values["prompt"] ?? (flags.positionals.isEmpty ? nil : flags.positionals.joined(separator: " "))
        }

        return SidecarRequest(
            id: flags.values["id"],
            type: type,
            prompt: prompt,
            instructions: flags.values["instructions"],
            options: try optionsFromFlags(flags),
            adapterFile: flags.values["adapter-file"],
            adapterName: flags.values["adapter-name"],
            compileAdapter: flags.bools.contains("compile-adapter") ? true : nil
        )
    }

    static func adapterRequestFromFlags(_ flags: CLIFlags) throws -> SidecarRequest {
        let request = SidecarRequest(
            id: flags.values["id"],
            type: flags.command,
            adapterFile: flags.values["adapter-file"] ?? flags.values["file"],
            adapterName: flags.values["adapter-name"] ?? flags.values["name"],
            compileAdapter: flags.bools.contains("compile-adapter") ? true : nil
        )
        if request.adapterFile == nil, request.adapterName == nil, flags.command != "adapter-clean" {
            throw SidecarFailure.missingAdapter
        }
        return request
    }

    static func structuredRequestFromFlags(_ flags: CLIFlags) throws -> SidecarRequest {
        var request = try requestFromFlags(flags, type: "structured")
        request.schema = try schemaFromFlags(flags)
        request.schemaName = flags.values["schema-name"] ?? schemaTitle(request.schema)
        request.includeSchemaInPrompt = !flags.bools.contains("no-schema-in-prompt")
        return request
    }

    static func schemaFromFlags(_ flags: CLIFlags) throws -> JSONValue {
        if let schema = flags.values["schema"] {
            return try decodeJSONValue(schema, context: "--schema")
        }
        if let schemaFile = flags.values["schema-file"] {
            let contents = try String(contentsOfFile: schemaFile, encoding: .utf8)
            return try decodeJSONValue(contents, context: "--schema-file")
        }
        throw SidecarFailure.missingSchema
    }

    static func decodeJSONValue(_ source: String, context: String) throws -> JSONValue {
        do {
            return try jsonDecoder().decode(JSONValue.self, from: Data(source.utf8))
        } catch {
            throw SidecarFailure.invalidSchema("\(context) must contain valid JSON")
        }
    }

    static func optionsFromFlags(_ flags: CLIFlags) throws -> GenerationOptionsWire {
        var options = GenerationOptionsWire()
        if let temperature = flags.values["temperature"] {
            guard let parsed = Double(temperature) else {
                throw SidecarFailure.usage("--temperature must be a number")
            }
            options.temperature = parsed
        }
        if let maxTokens = flags.values["max-tokens"] ?? flags.values["maximum-response-tokens"] {
            guard let parsed = Int(maxTokens), parsed > 0 else {
                throw SidecarFailure.usage("--max-tokens must be a positive integer")
            }
            options.maximumResponseTokens = parsed
        }
        return options
    }

    static func availabilityEvent(requestId: String?) -> AvailabilityEvent {
        let model = SystemLanguageModel.default
        let supportedLanguagesCount = model.supportedLanguages.count
        switch model.availability {
        case .available:
            return AvailabilityEvent(
                requestId: requestId,
                ok: true,
                availability: "available",
                supportedLanguagesCount: supportedLanguagesCount
            )
        case .unavailable(let reason):
            return AvailabilityEvent(
                requestId: requestId,
                ok: false,
                availability: "unavailable",
                reason: unavailableReasonString(reason),
                supportedLanguagesCount: supportedLanguagesCount
            )
        @unknown default:
            return AvailabilityEvent(
                requestId: requestId,
                ok: false,
                availability: "unknown",
                reason: "unknown",
                supportedLanguagesCount: supportedLanguagesCount
            )
        }
    }

    static func unavailableReasonString(_ reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "device_not_eligible"
        case .appleIntelligenceNotEnabled:
            return "apple_intelligence_not_enabled"
        case .modelNotReady:
            return "model_not_ready"
        @unknown default:
            return "unknown"
        }
    }

    static func ensureAvailable(requestId: String?) throws {
        try ensureAvailable(SystemLanguageModel.default, requestId: requestId)
    }

    static func ensureAvailable(_ model: SystemLanguageModel, requestId: String?) throws {
        switch model.availability {
        case .available:
            return
        case .unavailable(let reason):
            throw SidecarFailure.unavailable(unavailableReasonString(reason))
        @unknown default:
            throw SidecarFailure.unavailable("unknown")
        }
    }

    static func generationOptions(_ options: GenerationOptionsWire?) -> GenerationOptions {
        GenerationOptions(
            temperature: options?.temperature,
            maximumResponseTokens: options?.maximumResponseTokens
        )
    }

    static func adapterSource(_ request: SidecarRequest) throws -> (source: String, adapter: SystemLanguageModel.Adapter) {
        let hasFile = request.adapterFile?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let hasName = request.adapterName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        if hasFile && hasName {
            throw SidecarFailure.invalidAdapter("use either adapter_file or adapter_name, not both")
        }
        if let adapterFile = request.adapterFile?.trimmingCharacters(in: .whitespacesAndNewlines), !adapterFile.isEmpty {
            do {
                let url = URL(fileURLWithPath: adapterFile).standardizedFileURL
                return ("file", try SystemLanguageModel.Adapter(fileURL: url))
            } catch {
                throw SidecarFailure.invalidAdapter(String(describing: error))
            }
        }
        if let adapterName = request.adapterName?.trimmingCharacters(in: .whitespacesAndNewlines), !adapterName.isEmpty {
            do {
                return ("name", try SystemLanguageModel.Adapter(name: adapterName))
            } catch {
                throw SidecarFailure.invalidAdapter(String(describing: error))
            }
        }
        throw SidecarFailure.missingAdapter
    }

    static func model(for request: SidecarRequest) async throws -> SystemLanguageModel {
        guard request.adapterFile != nil || request.adapterName != nil else {
            return .default
        }

        let source = try adapterSource(request)
        if request.compileAdapter == true {
            do {
                try await source.adapter.compile()
            } catch {
                throw SidecarFailure.invalidAdapter(String(describing: error))
            }
        }
        return SystemLanguageModel(adapter: source.adapter)
    }

    static func session(for request: SidecarRequest, model: SystemLanguageModel) -> LanguageModelSession {
        let trimmedInstructions = request.instructions?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmedInstructions.isEmpty {
            return LanguageModelSession(model: model)
        }
        return LanguageModelSession(model: model, instructions: trimmedInstructions)
    }

    static func requirePrompt(_ request: SidecarRequest) throws -> String {
        let prompt = request.prompt?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let prompt, !prompt.isEmpty else {
            throw SidecarFailure.missingPrompt
        }
        return prompt
    }

    static func embeddingOptionsFromFlags(_ flags: CLIFlags) throws -> EmbeddingOptionsWire {
        let normalize: Bool?
        if flags.bools.contains("no-normalize") {
            normalize = false
        } else if flags.bools.contains("normalize") {
            normalize = true
        } else {
            normalize = nil
        }

        return EmbeddingOptionsWire(
            language: flags.values["language"],
            model: flags.values["model"],
            pooling: flags.values["pooling"],
            format: flags.values["format"],
            precision: flags.values["precision"],
            normalize: normalize
        )
    }

    static func textFromFlags(_ flags: CLIFlags) throws -> String {
        let text: String?
        if flags.bools.contains("stdin") {
            text = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8)
        } else {
            text = flags.values["text"] ?? (flags.positionals.isEmpty ? nil : flags.positionals.joined(separator: " "))
        }

        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let trimmed, !trimmed.isEmpty else {
            throw SidecarFailure.missingText
        }
        return trimmed
    }

    static func languageFromString(_ value: String?) -> NLLanguage? {
        guard let value else {
            return nil
        }
        let normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard !normalized.isEmpty else {
            return nil
        }
        let base = normalized.split(separator: "-").first.map(String.init) ?? normalized
        return NLLanguage(base)
    }

    static func resolvedLanguage(text: String, preferred: String?) -> NLLanguage {
        languageFromString(preferred) ?? NLLanguageRecognizer.dominantLanguage(for: text) ?? .english
    }

    static func sentenceModelId(language: NLLanguage, revision: Int) -> String {
        "apple-nl-sentence-\(language.rawValue)-rev\(revision)"
    }

    static func embeddingInfoEvent(requestId: String?) -> EmbeddingInfoEvent {
        let sentenceLanguages: [NLLanguage] = [.english, .spanish, .french, .german, .italian, .portuguese]
        let contextualLanguages: [NLLanguage] = sentenceLanguages + [
            .russian,
            .simplifiedChinese,
            .traditionalChinese,
            .japanese,
            .korean,
            .arabic,
            .hindi
        ]

        let providers = sentenceLanguages.map { language in
            let model = NLEmbedding.sentenceEmbedding(for: language)
            return EmbeddingProviderInfo(
                id: sentenceModelId(language: language, revision: Int(model?.revision ?? 1)),
                kind: "sentence",
                language: language.rawValue,
                dimension: model.map { Int($0.dimension) },
                revision: model.map { Int($0.revision) },
                available: model != nil
            )
        }

        var seen = Set<String>()
        let contextual = contextualLanguages.compactMap { language -> ContextualEmbeddingInfo? in
            guard let model = NLContextualEmbedding(language: language), !seen.contains(model.modelIdentifier) else {
                return nil
            }
            seen.insert(model.modelIdentifier)
            return ContextualEmbeddingInfo(
                id: model.modelIdentifier,
                languages: model.languages.map(\.rawValue).sorted(),
                scripts: model.scripts.map(\.rawValue).sorted(),
                dimension: Int(model.dimension),
                maximumSequenceLength: Int(model.maximumSequenceLength),
                revision: Int(model.revision),
                hasAssets: model.hasAvailableAssets
            )
        }

        return EmbeddingInfoEvent(requestId: requestId, providers: providers, contextual: contextual)
    }

    static func embeddingEvent(
        requestId: String?,
        text: String,
        language languageOverride: String?,
        options: EmbeddingOptionsWire? = nil
    ) throws -> EmbeddingEvent {
        let modelKind = options?.model ?? "sentence"
        guard modelKind == "sentence" else {
            throw SidecarFailure.usage("only --model sentence is supported in this release")
        }

        let pooling = options?.pooling ?? "direct"
        guard pooling == "direct" || pooling == "mean_sentence" else {
            throw SidecarFailure.usage("unsupported pooling '\(pooling)'")
        }

        let language = resolvedLanguage(text: text, preferred: languageOverride ?? options?.language)
        let normalized = options?.normalize ?? true
        guard let model = NLEmbedding.sentenceEmbedding(for: language) else {
            throw SidecarFailure.embeddingUnavailable(language.rawValue)
        }

        let rawVector: [Double]
        if pooling == "mean_sentence" {
            rawVector = try meanSentenceVector(text: text, language: language, model: model)
        } else {
            guard let vector = model.vector(for: text) else {
                throw SidecarFailure.vectorUnavailable(language.rawValue)
            }
            rawVector = vector
        }

        let vector = normalized ? normalizedVector(rawVector) : rawVector
        let precision = options?.precision ?? "float32"
        let outputVector: [Double]
        switch precision {
        case "float32":
            outputVector = vector.map { Double(Float($0)) }
        case "float64":
            outputVector = vector
        default:
            throw SidecarFailure.usage("--precision must be float32 or float64")
        }

        return EmbeddingEvent(
            requestId: requestId,
            modelId: sentenceModelId(language: language, revision: Int(model.revision)),
            language: language.rawValue,
            dimension: outputVector.count,
            normalized: normalized,
            textLength: text.count,
            embedding: outputVector
        )
    }

    static func meanSentenceVector(text: String, language: NLLanguage, model: NLEmbedding) throws -> [Double] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var vectors: [[Double]] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let sentence = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty, let vector = model.vector(for: sentence) {
                vectors.append(vector)
            }
            return true
        }

        if vectors.isEmpty {
            guard let vector = model.vector(for: text) else {
                throw SidecarFailure.vectorUnavailable(language.rawValue)
            }
            return vector
        }

        var mean = Array(repeating: 0.0, count: vectors[0].count)
        for vector in vectors where vector.count == mean.count {
            for index in mean.indices {
                mean[index] += vector[index]
            }
        }
        return mean.map { $0 / Double(vectors.count) }
    }

    static func embedCLI(_ flags: CLIFlags) throws {
        let options = try embeddingOptionsFromFlags(flags)
        let event = try embeddingEvent(
            requestId: flags.values["id"],
            text: try textFromFlags(flags),
            language: flags.values["language"],
            options: options
        )
        try emitEmbeddingCLI(event, format: options.format ?? "json", precision: options.precision ?? "float32")
    }

    static func embedBatchCLI(_ flags: CLIFlags) throws {
        let options = try embeddingOptionsFromFlags(flags)
        while let line = readLine(strippingNewline: true) {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            do {
                let item = try jsonDecoder().decode(EmbeddingBatchItemRequest.self, from: Data(line.utf8))
                let event = try embeddingEvent(
                    requestId: nil,
                    text: item.text,
                    language: item.language ?? options.language,
                    options: options
                )
                emit(EmbeddingBatchItemEvent(
                    id: item.id,
                    modelId: event.modelId,
                    language: event.language,
                    dimension: event.dimension,
                    normalized: event.normalized,
                    embedding: event.embedding
                ))
            } catch let failure as SidecarFailure {
                emit(ErrorEvent(id: batchItemId(from: line), code: failure.code, message: failure.description))
            } catch {
                emit(ErrorEvent(id: batchItemId(from: line), code: "decode_error", message: String(describing: error)))
            }
        }
    }

    static func similarityCLI(_ flags: CLIFlags) throws {
        let options = try embeddingOptionsFromFlags(flags)
        let left = flags.values["left"] ?? flags.positionals.first
        let right = flags.values["right"] ?? flags.positionals.dropFirst().first
        guard let left, let right else {
            throw SidecarFailure.usage("similarity requires two text arguments")
        }
        emit(try similarityEvent(
            requestId: flags.values["id"],
            left: left,
            right: right,
            language: flags.values["language"],
            options: options
        ))
    }

    static func similarityEvent(
        requestId: String?,
        left: String,
        right: String,
        language: String?,
        options: EmbeddingOptionsWire? = nil
    ) throws -> SimilarityEvent {
        let leftEvent = try embeddingEvent(requestId: nil, text: left, language: language, options: options)
        let rightEvent = try embeddingEvent(requestId: nil, text: right, language: leftEvent.language, options: options)
        let score = cosineSimilarity(leftEvent.embedding, rightEvent.embedding)
        return SimilarityEvent(requestId: requestId, score: score, modelId: leftEvent.modelId, language: leftEvent.language)
    }

    static func emitEmbeddingCLI(_ event: EmbeddingEvent, format: String, precision: String) throws {
        switch format {
        case "json":
            emit(event)
        case "vector":
            print(event.embedding.map { String($0) }.joined(separator: " "))
        case "base64":
            print(try base64Vector(event.embedding, precision: precision))
        default:
            throw SidecarFailure.usage("--format must be json, vector, or base64")
        }
    }

    static func base64Vector(_ vector: [Double], precision: String) throws -> String {
        var data = Data()
        switch precision {
        case "float32":
            for value in vector {
                var raw = Float(value).bitPattern.littleEndian
                withUnsafeBytes(of: &raw) { data.append(contentsOf: $0) }
            }
        case "float64":
            for value in vector {
                var raw = value.bitPattern.littleEndian
                withUnsafeBytes(of: &raw) { data.append(contentsOf: $0) }
            }
        default:
            throw SidecarFailure.usage("--precision must be float32 or float64")
        }
        return data.base64EncodedString()
    }

    static func batchItemId(from line: String) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
            return nil
        }
        return object["id"] as? String
    }

    static func adapterInfoEvent(_ request: SidecarRequest) throws -> AdapterInfoEvent {
        let source = try adapterSource(request)
        let compatibleIdentifiers: [String]
        if let adapterName = request.adapterName, !adapterName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            compatibleIdentifiers = SystemLanguageModel.Adapter.compatibleAdapterIdentifiers(name: adapterName)
        } else {
            compatibleIdentifiers = []
        }

        return AdapterInfoEvent(
            requestId: request.id,
            source: source.source,
            adapterFile: request.adapterFile,
            adapterName: request.adapterName,
            loaded: true,
            metadata: jsonValue(from: source.adapter.creatorDefinedMetadata),
            compatibleIdentifiers: compatibleIdentifiers
        )
    }

    static func adapterCompileEvent(_ request: SidecarRequest) async throws -> AdapterCompileEvent {
        let source = try adapterSource(request)
        let start = ContinuousClock.now
        do {
            try await source.adapter.compile()
        } catch {
            throw SidecarFailure.invalidAdapter(String(describing: error))
        }
        return AdapterCompileEvent(
            requestId: request.id,
            source: source.source,
            adapterFile: request.adapterFile,
            adapterName: request.adapterName,
            compiled: true,
            durationMs: monotonicDurationMs(since: start)
        )
    }

    static func jsonValue(from any: Any) -> JSONValue? {
        switch any {
        case is NSNull:
            return .null
        case let value as Bool:
            return .bool(value)
        case let value as Int:
            return .number(Double(value))
        case let value as Int64:
            return .number(Double(value))
        case let value as Double:
            return value.isFinite ? .number(value) : .string(String(describing: value))
        case let value as Float:
            return value.isFinite ? .number(Double(value)) : .string(String(describing: value))
        case let value as String:
            return .string(value)
        case let value as [Any]:
            return .array(value.map { jsonValue(from: $0) ?? .string(String(describing: $0)) })
        case let value as [String: Any]:
            return .object(value.mapValues { jsonValue(from: $0) ?? .string(String(describing: $0)) })
        default:
            return .string(String(describing: any))
        }
    }

    static func structuredResponse(_ request: SidecarRequest) async throws -> StructuredResponseEvent {
        let prompt = try requirePrompt(request)
        guard let schemaValue = request.schema else {
            throw SidecarFailure.missingSchema
        }

        let model = try await model(for: request)
        try ensureAvailable(model, requestId: request.id)
        let builtSchema = try generationSchema(from: schemaValue, schemaName: request.schemaName)
        let start = ContinuousClock.now
        let response = try await session(for: request, model: model).respond(
            to: prompt,
            schema: builtSchema.schema,
            includeSchemaInPrompt: request.includeSchemaInPrompt ?? true,
            options: generationOptions(request.options)
        )
        let content = try jsonDecoder().decode(JSONValue.self, from: Data(response.content.jsonString.utf8))
        return StructuredResponseEvent(
            requestId: request.id,
            schemaName: builtSchema.schemaName,
            content: content,
            durationMs: monotonicDurationMs(since: start)
        )
    }

    static func generationSchema(from schemaValue: JSONValue, schemaName: String?) throws -> (schemaName: String, schema: GenerationSchema) {
        let resolvedName = sanitizedTypeName(schemaName ?? schemaTitle(schemaValue) ?? "StructuredOutput", fallback: "StructuredOutput")
        let root = try dynamicSchema(from: schemaValue, name: resolvedName)
        do {
            return (resolvedName, try GenerationSchema(root: root, dependencies: []))
        } catch {
            throw SidecarFailure.invalidSchema(String(describing: error))
        }
    }

    static func dynamicSchema(from schemaValue: JSONValue, name: String) throws -> DynamicGenerationSchema {
        guard let object = objectValue(schemaValue) else {
            throw SidecarFailure.invalidSchema("\(name) must be a JSON object schema")
        }

        if let constant = stringValue(object["const"]) {
            return DynamicGenerationSchema(name: name, description: schemaDescription(object), anyOf: [constant])
        }
        if let enumValues = try stringArrayValue(object["enum"], field: "enum") {
            guard !enumValues.isEmpty else {
                throw SidecarFailure.invalidSchema("\(name).enum must not be empty")
            }
            return DynamicGenerationSchema(name: name, description: schemaDescription(object), anyOf: enumValues)
        }
        if object["anyOf"] != nil || object["oneOf"] != nil || object["allOf"] != nil {
            throw SidecarFailure.invalidSchema("\(name) uses anyOf/oneOf/allOf, which is not supported; use a concrete type or string enum")
        }

        let type = try schemaType(object) ?? inferredSchemaType(object)
        guard let type else {
            throw SidecarFailure.invalidSchema("\(name) must declare type, properties, items, enum, or const")
        }

        switch type {
        case "object":
            return try objectSchema(from: object, name: name)
        case "array":
            return try arraySchema(from: object, name: name)
        case "string":
            return DynamicGenerationSchema(type: String.self)
        case "integer":
            return DynamicGenerationSchema(type: Int.self)
        case "number":
            return DynamicGenerationSchema(type: Double.self)
        case "boolean", "bool":
            return DynamicGenerationSchema(type: Bool.self)
        case "null":
            throw SidecarFailure.invalidSchema("\(name) cannot be only null")
        default:
            throw SidecarFailure.invalidSchema("\(name) has unsupported type '\(type)'")
        }
    }

    static func objectSchema(from object: [String: JSONValue], name: String) throws -> DynamicGenerationSchema {
        guard let rawProperties = objectValue(object["properties"]) else {
            throw SidecarFailure.invalidSchema("\(name) object schema requires properties")
        }

        let required = Set(try stringArrayValue(object["required"], field: "required") ?? [])
        let propertyNames = Set(rawProperties.keys)
        let unknownRequired = required.subtracting(propertyNames)
        if !unknownRequired.isEmpty {
            let joined = unknownRequired.sorted().joined(separator: ", ")
            throw SidecarFailure.invalidSchema("\(name).required references unknown properties: \(joined)")
        }

        let properties = try rawProperties.keys.sorted().map { propertyName in
            let propertySchema = rawProperties[propertyName]!
            let propertyTypeName = sanitizedTypeName("\(name) \(propertyName)", fallback: "\(name)Property")
            let schema = try dynamicSchema(from: propertySchema, name: propertyTypeName)
            let isOptional = !required.contains(propertyName) || schemaAllowsNull(propertySchema)
            return DynamicGenerationSchema.Property(
                name: propertyName,
                description: schemaDescription(propertySchema),
                schema: schema,
                isOptional: isOptional
            )
        }

        return DynamicGenerationSchema(name: name, description: schemaDescription(object), properties: properties)
    }

    static func arraySchema(from object: [String: JSONValue], name: String) throws -> DynamicGenerationSchema {
        guard let items = object["items"] else {
            throw SidecarFailure.invalidSchema("\(name) array schema requires items")
        }
        let itemName = sanitizedTypeName("\(name) item", fallback: "\(name)Item")
        let itemSchema = try dynamicSchema(from: items, name: itemName)
        let minimumElements = try intValue(object["minItems"], field: "minItems")
        let maximumElements = try intValue(object["maxItems"], field: "maxItems")
        if let minimumElements, let maximumElements, minimumElements > maximumElements {
            throw SidecarFailure.invalidSchema("\(name).minItems must be <= maxItems")
        }
        return DynamicGenerationSchema(
            arrayOf: itemSchema,
            minimumElements: minimumElements,
            maximumElements: maximumElements
        )
    }

    static func schemaType(_ object: [String: JSONValue]) throws -> String? {
        guard let value = object["type"] else {
            return nil
        }
        switch value {
        case .string(let type):
            return type
        case .array(let values):
            let concreteTypes = values.compactMap { value -> String? in
                guard case .string(let type) = value, type != "null" else {
                    return nil
                }
                return type
            }
            let unique = Set(concreteTypes)
            guard unique.count <= 1 else {
                throw SidecarFailure.invalidSchema("union types are not supported except nullable single types")
            }
            return unique.first ?? "null"
        default:
            throw SidecarFailure.invalidSchema("type must be a string or nullable type array")
        }
    }

    static func inferredSchemaType(_ object: [String: JSONValue]) -> String? {
        if object["properties"] != nil {
            return "object"
        }
        if object["items"] != nil {
            return "array"
        }
        return nil
    }

    static func schemaAllowsNull(_ schemaValue: JSONValue) -> Bool {
        guard let object = objectValue(schemaValue), let type = object["type"] else {
            return false
        }
        switch type {
        case .string(let value):
            return value == "null"
        case .array(let values):
            return values.contains { value in
                if case .string("null") = value {
                    return true
                }
                return false
            }
        default:
            return false
        }
    }

    static func schemaTitle(_ schemaValue: JSONValue?) -> String? {
        guard let object = objectValue(schemaValue),
              let title = stringValue(object["title"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else {
            return nil
        }
        return title
    }

    static func schemaDescription(_ schemaValue: JSONValue) -> String? {
        guard let object = objectValue(schemaValue) else {
            return nil
        }
        return schemaDescription(object)
    }

    static func schemaDescription(_ object: [String: JSONValue]) -> String? {
        stringValue(object["description"])?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func objectValue(_ value: JSONValue?) -> [String: JSONValue]? {
        guard case .object(let object)? = value else {
            return nil
        }
        return object
    }

    static func stringValue(_ value: JSONValue?) -> String? {
        guard case .string(let string)? = value else {
            return nil
        }
        return string
    }

    static func stringArrayValue(_ value: JSONValue?, field: String) throws -> [String]? {
        guard let value else {
            return nil
        }
        guard case .array(let values) = value else {
            throw SidecarFailure.invalidSchema("\(field) must be an array of strings")
        }
        return try values.map { value in
            guard case .string(let string) = value else {
                throw SidecarFailure.invalidSchema("\(field) must be an array of strings")
            }
            return string
        }
    }

    static func intValue(_ value: JSONValue?, field: String) throws -> Int? {
        guard let value else {
            return nil
        }
        guard case .number(let number) = value, number.isFinite, number.rounded() == number, number >= 0 else {
            throw SidecarFailure.invalidSchema("\(field) must be a non-negative integer")
        }
        return Int(number)
    }

    static func sanitizedTypeName(_ raw: String, fallback: String) -> String {
        let parts = raw.components(separatedBy: CharacterSet.alphanumerics.inverted)
        let candidate = parts.map { part in
            part.filter { character in
                character.unicodeScalars.allSatisfy { scalar in
                    (65...90).contains(Int(scalar.value))
                        || (97...122).contains(Int(scalar.value))
                        || (48...57).contains(Int(scalar.value))
                }
            }
        }
        .filter { !$0.isEmpty }
        .map { part -> String in
            part.prefix(1).uppercased() + part.dropFirst()
        }
        .joined()

        let resolved = candidate.isEmpty ? fallback : candidate
        guard let first = resolved.unicodeScalars.first else {
            return "StructuredOutput"
        }
        if (48...57).contains(Int(first.value)) {
            return "Schema\(resolved)"
        }
        return resolved
    }

    static func generateResponse(_ request: SidecarRequest) async throws -> ResponseEvent {
        let model = try await model(for: request)
        try ensureAvailable(model, requestId: request.id)
        let prompt = try requirePrompt(request)
        let start = ContinuousClock.now
        let response = try await session(for: request, model: model).respond(
            to: prompt,
            options: generationOptions(request.options)
        )
        return ResponseEvent(
            requestId: request.id,
            content: response.content,
            durationMs: monotonicDurationMs(since: start)
        )
    }

    static func ask(_ request: SidecarRequest) async throws {
        let response = try await generateResponse(request)
        print(response.content)
    }

    static func generate(_ request: SidecarRequest) async throws {
        emit(try await generateResponse(request))
    }

    static func structured(_ request: SidecarRequest) async throws {
        emit(try await structuredResponse(request))
    }

    static func stream(_ request: SidecarRequest) async throws {
        let model = try await model(for: request)
        try ensureAvailable(model, requestId: request.id)
        let prompt = try requirePrompt(request)
        let start = ContinuousClock.now
        emit(StreamStartEvent(requestId: request.id))

        let responseStream = session(for: request, model: model).streamResponse(
            to: prompt,
            options: generationOptions(request.options)
        )

        var previous = ""
        var sequence: UInt64 = 0
        for try await snapshot in responseStream {
            let content = snapshot.content
            let delta = snapshotDelta(previous: previous, current: content)
            if !delta.isEmpty || content != previous {
                emit(SnapshotEvent(
                    requestId: request.id,
                    sequence: sequence,
                    content: content,
                    delta: delta,
                    accumulatedLength: content.count
                ))
                sequence += 1
            }
            previous = content
        }

        emit(StreamEndEvent(
            requestId: request.id,
            content: previous,
            durationMs: monotonicDurationMs(since: start)
        ))
    }

    static func serve() async throws {
        while let line = readLine(strippingNewline: true) {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            let request: SidecarRequest
            do {
                request = try jsonDecoder().decode(SidecarRequest.self, from: Data(line.utf8))
            } catch {
                emit(ErrorEvent(code: "decode_error", message: String(describing: error)))
                continue
            }

            do {
                switch request.type {
                case "availability":
                    emit(availabilityEvent(requestId: request.id))
                case "generate":
                    try await generate(request)
                case "structured", "generate_structured":
                    try await structured(request)
                case "adapter_info":
                    emit(try adapterInfoEvent(request))
                case "adapter_compile":
                    emit(try await adapterCompileEvent(request))
                case "adapter_clean":
                    try SystemLanguageModel.Adapter.removeObsoleteAdapters()
                    emit(AdapterCompileEvent(requestId: request.id, source: "cleanup", compiled: true, durationMs: 0))
                case "stream":
                    try await stream(request)
                case "embed_info":
                    emit(embeddingInfoEvent(requestId: request.id))
                case "embed":
                    let text = request.text ?? request.prompt
                    guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw SidecarFailure.missingText
                    }
                    emit(try embeddingEvent(
                        requestId: request.id,
                        text: text,
                        language: request.language,
                        options: request.embeddingOptions
                    ))
                case "embed_batch":
                    for item in request.items ?? [] {
                        do {
                            let event = try embeddingEvent(
                                requestId: nil,
                                text: item.text,
                                language: item.language ?? request.language,
                                options: request.embeddingOptions
                            )
                            emit(EmbeddingBatchItemEvent(
                                id: item.id,
                                modelId: event.modelId,
                                language: event.language,
                                dimension: event.dimension,
                                normalized: event.normalized,
                                embedding: event.embedding
                            ))
                        } catch let failure as SidecarFailure {
                            emit(ErrorEvent(id: item.id, requestId: request.id, code: failure.code, message: failure.description))
                        } catch {
                            emit(ErrorEvent(id: item.id, requestId: request.id, code: "runtime_error", message: String(describing: error)))
                        }
                    }
                case "similarity":
                    guard let left = request.left, let right = request.right else {
                        throw SidecarFailure.usage("similarity requires left and right")
                    }
                    emit(try similarityEvent(
                        requestId: request.id,
                        left: left,
                        right: right,
                        language: request.language,
                        options: request.embeddingOptions
                    ))
                default:
                    throw SidecarFailure.unsupportedRequest("unsupported request type '\(request.type)'")
                }
            } catch let failure as SidecarFailure {
                emit(ErrorEvent(requestId: request.id, code: failure.code, message: failure.description))
            } catch {
                emit(ErrorEvent(requestId: request.id, code: "runtime_error", message: String(describing: error)))
            }
        }
    }

    static func chat(_ flags: CLIFlags) async throws {
        let options = try optionsFromFlags(flags)
        let seedRequest = SidecarRequest(
            type: "generate",
            instructions: flags.values["instructions"],
            options: options,
            adapterFile: flags.values["adapter-file"],
            adapterName: flags.values["adapter-name"],
            compileAdapter: flags.bools.contains("compile-adapter") ? true : nil
        )
        let model = try await model(for: seedRequest)
        try ensureAvailable(model, requestId: nil)
        writeStandardError("rzn-apple chat. Send an empty line, /quit, or /exit to stop.\n")

        while true {
            writeStandardError("> ")
            guard let line = readLine(strippingNewline: true) else {
                break
            }
            let prompt = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if prompt.isEmpty || prompt == "/quit" || prompt == "/exit" {
                break
            }

            let request = SidecarRequest(
                type: "generate",
                prompt: prompt,
                instructions: flags.values["instructions"],
                options: options,
                adapterFile: flags.values["adapter-file"],
                adapterName: flags.values["adapter-name"]
            )
            do {
                let response = try await generateResponse(request)
                print(response.content)
            } catch let failure as SidecarFailure {
                writeStandardError("error: \(failure.description)\n")
            } catch {
                writeStandardError("error: \(String(describing: error))\n")
            }
        }
    }

    static func mcp() async throws {
        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                continue
            }

            let request: [String: Any]
            do {
                let value = try JSONSerialization.jsonObject(with: Data(trimmed.utf8))
                guard let object = value as? [String: Any] else {
                    mcpWriteError(id: nil, code: -32600, message: "Invalid JSON-RPC request.")
                    continue
                }
                request = object
            } catch {
                mcpWriteError(id: nil, code: -32700, message: "Parse error.")
                continue
            }

            let id = request["id"]
            guard let method = request["method"] as? String else {
                mcpWriteError(id: id, code: -32600, message: "Missing JSON-RPC method.")
                continue
            }

            if id == nil {
                continue
            }

            switch method {
            case "initialize":
                mcpWriteResult(id: id, result: mcpInitializeResult(request))
            case "ping":
                mcpWriteResult(id: id, result: [:])
            case "tools/list":
                mcpWriteResult(id: id, result: ["tools": mcpTools()])
            case "tools/call":
                do {
                    mcpWriteResult(id: id, result: try await mcpCallTool(request))
                } catch let failure as SidecarFailure {
                    mcpWriteResult(
                        id: id,
                        result: mcpToolResult(
                            text: failure.description,
                            structuredContent: [
                                "code": failure.code,
                                "provider_id": providerID,
                                "model_id": modelID
                            ],
                            isError: true
                        )
                    )
                } catch {
                    mcpWriteResult(
                        id: id,
                        result: mcpToolResult(
                            text: String(describing: error),
                            structuredContent: [
                                "code": "runtime_error",
                                "provider_id": providerID,
                                "model_id": modelID
                            ],
                            isError: true
                        )
                    )
                }
            default:
                mcpWriteError(id: id, code: -32601, message: "Method not found.")
            }
        }
    }

    static func mcpInitializeResult(_ request: [String: Any]) -> [String: Any] {
        let params = request["params"] as? [String: Any]
        let requestedProtocol = params?["protocolVersion"] as? String
        return [
            "protocolVersion": requestedProtocol?.isEmpty == false ? requestedProtocol as Any : "2025-06-18",
            "capabilities": [
                "tools": [
                    "listChanged": false
                ]
            ],
            "serverInfo": [
                "name": "rzn-apple-foundation",
                "version": rznAppleVersion
            ]
        ]
    }

    static func mcpTools() -> [[String: Any]] {
        [
            [
                "name": "apple_availability",
                "description": "Check whether Apple's on-device SystemLanguageModel is available.",
                "inputSchema": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ],
            [
                "name": "apple_generate",
                "description": "Generate a short response with Apple's on-device SystemLanguageModel.",
                "inputSchema": [
                    "type": "object",
                    "required": ["prompt"],
                    "properties": [
                        "prompt": [
                            "type": "string",
                            "description": "The user prompt."
                        ],
                        "instructions": [
                            "type": "string",
                            "description": "Optional system-style instructions for the session."
                        ],
                        "temperature": [
                            "type": "number",
                            "description": "Optional sampling temperature."
                        ],
                        "maximum_response_tokens": [
                            "type": "integer",
                            "description": "Optional response token limit."
                        ],
                        "adapter_file": [
                            "type": "string",
                            "description": "Optional local .fmadapter path."
                        ],
                        "adapter_name": [
                            "type": "string",
                            "description": "Optional installed Apple Foundation Models adapter name."
                        ],
                        "compile_adapter": [
                            "type": "boolean",
                            "description": "Compile the adapter before use. Defaults to false."
                        ]
                    ]
                ]
            ],
            [
                "name": "apple_generate_structured",
                "description": "Generate JSON that matches a small JSON Schema with Apple's on-device SystemLanguageModel.",
                "inputSchema": [
                    "type": "object",
                    "required": ["prompt", "schema"],
                    "properties": [
                        "prompt": [
                            "type": "string",
                            "description": "The user prompt."
                        ],
                        "schema": [
                            "type": "object",
                            "description": "A supported JSON Schema object."
                        ],
                        "schema_name": [
                            "type": "string",
                            "description": "Optional schema/type name."
                        ],
                        "include_schema_in_prompt": [
                            "type": "boolean",
                            "description": "Whether Apple's runtime should include the schema in the prompt. Defaults to true."
                        ],
                        "instructions": [
                            "type": "string",
                            "description": "Optional system-style instructions for the session."
                        ],
                        "temperature": [
                            "type": "number",
                            "description": "Optional sampling temperature."
                        ],
                        "maximum_response_tokens": [
                            "type": "integer",
                            "description": "Optional response token limit."
                        ],
                        "adapter_file": [
                            "type": "string",
                            "description": "Optional local .fmadapter path."
                        ],
                        "adapter_name": [
                            "type": "string",
                            "description": "Optional installed Apple Foundation Models adapter name."
                        ],
                        "compile_adapter": [
                            "type": "boolean",
                            "description": "Compile the adapter before use. Defaults to false."
                        ]
                    ]
                ]
            ],
            [
                "name": "apple_adapter_info",
                "description": "Load an Apple Foundation Models adapter and return metadata.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "adapter_file": [
                            "type": "string",
                            "description": "Local .fmadapter path."
                        ],
                        "adapter_name": [
                            "type": "string",
                            "description": "Installed Apple Foundation Models adapter name."
                        ]
                    ]
                ]
            ],
            [
                "name": "apple_adapter_compile",
                "description": "Compile a local or installed Apple Foundation Models adapter for this device.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "adapter_file": [
                            "type": "string",
                            "description": "Local .fmadapter path."
                        ],
                        "adapter_name": [
                            "type": "string",
                            "description": "Installed Apple Foundation Models adapter name."
                        ]
                    ]
                ]
            ],
            [
                "name": "apple_embedding_info",
                "description": "List Apple NaturalLanguage embedding models available on this Mac.",
                "inputSchema": [
                    "type": "object",
                    "properties": [:] as [String: Any]
                ]
            ],
            [
                "name": "apple_embed",
                "description": "Generate a local semantic vector with Apple's NaturalLanguage sentence embedding.",
                "inputSchema": [
                    "type": "object",
                    "required": ["text"],
                    "properties": [
                        "text": [
                            "type": "string",
                            "description": "Text to embed."
                        ],
                        "language": [
                            "type": "string",
                            "description": "Optional BCP-47-ish language code such as en or en-US."
                        ],
                        "return_embedding": [
                            "type": "boolean",
                            "description": "Return the full vector. Defaults to false."
                        ]
                    ]
                ]
            ],
            [
                "name": "apple_similarity",
                "description": "Compare two texts with cosine similarity over Apple NaturalLanguage sentence embeddings.",
                "inputSchema": [
                    "type": "object",
                    "required": ["left", "right"],
                    "properties": [
                        "left": [
                            "type": "string",
                            "description": "First text."
                        ],
                        "right": [
                            "type": "string",
                            "description": "Second text."
                        ],
                        "language": [
                            "type": "string",
                            "description": "Optional language code."
                        ]
                    ]
                ]
            ]
        ]
    }

    static func mcpCallTool(_ request: [String: Any]) async throws -> [String: Any] {
        guard let params = request["params"] as? [String: Any],
              let name = params["name"] as? String else {
            throw SidecarFailure.usage("tools/call requires params.name")
        }

        let arguments = params["arguments"] as? [String: Any] ?? [:]
        switch name {
        case "apple_availability":
            let event = availabilityEvent(requestId: nil)
            return try mcpToolResult(
                text: jsonString(event),
                structuredContent: objectFromEncodable(event)
            )
        case "apple_generate":
            let request = SidecarRequest(
                type: "generate",
                prompt: stringArgument(arguments, "prompt"),
                instructions: stringArgument(arguments, "instructions"),
                options: GenerationOptionsWire(
                    temperature: doubleArgument(arguments, "temperature"),
                    maximumResponseTokens: intArgument(
                        arguments,
                        "maximum_response_tokens",
                        fallback: "max_tokens"
                    )
                ),
                adapterFile: stringArgument(arguments, "adapter_file"),
                adapterName: stringArgument(arguments, "adapter_name"),
                compileAdapter: boolArgument(arguments, "compile_adapter")
            )
            let response = try await generateResponse(request)
            return try mcpToolResult(
                text: response.content,
                structuredContent: objectFromEncodable(response)
            )
        case "apple_generate_structured":
            guard let schema = try jsonValueArgument(arguments, "schema") else {
                throw SidecarFailure.missingSchema
            }
            let request = SidecarRequest(
                type: "structured",
                prompt: stringArgument(arguments, "prompt"),
                instructions: stringArgument(arguments, "instructions"),
                options: GenerationOptionsWire(
                    temperature: doubleArgument(arguments, "temperature"),
                    maximumResponseTokens: intArgument(
                        arguments,
                        "maximum_response_tokens",
                        fallback: "max_tokens"
                    )
                ),
                schema: schema,
                schemaName: stringArgument(arguments, "schema_name"),
                includeSchemaInPrompt: boolArgument(arguments, "include_schema_in_prompt"),
                adapterFile: stringArgument(arguments, "adapter_file"),
                adapterName: stringArgument(arguments, "adapter_name"),
                compileAdapter: boolArgument(arguments, "compile_adapter")
            )
            let response = try await structuredResponse(request)
            return try mcpToolResult(
                text: jsonString(response.content),
                structuredContent: objectFromEncodable(response)
            )
        case "apple_adapter_info":
            let request = SidecarRequest(
                type: "adapter_info",
                adapterFile: stringArgument(arguments, "adapter_file"),
                adapterName: stringArgument(arguments, "adapter_name")
            )
            let event = try adapterInfoEvent(request)
            return try mcpToolResult(
                text: jsonString(event),
                structuredContent: objectFromEncodable(event)
            )
        case "apple_adapter_compile":
            let request = SidecarRequest(
                type: "adapter_compile",
                adapterFile: stringArgument(arguments, "adapter_file"),
                adapterName: stringArgument(arguments, "adapter_name")
            )
            let event = try await adapterCompileEvent(request)
            return try mcpToolResult(
                text: jsonString(event),
                structuredContent: objectFromEncodable(event)
            )
        case "apple_embedding_info":
            let event = embeddingInfoEvent(requestId: nil)
            return try mcpToolResult(
                text: jsonString(event),
                structuredContent: objectFromEncodable(event)
            )
        case "apple_embed":
            guard let text = stringArgument(arguments, "text") else {
                throw SidecarFailure.missingText
            }
            let returnEmbedding = boolArgument(arguments, "return_embedding") ?? false
            let event = try embeddingEvent(
                requestId: nil,
                text: text,
                language: stringArgument(arguments, "language"),
                options: EmbeddingOptionsWire(returnEmbedding: returnEmbedding)
            )
            var structured = try objectFromEncodable(event)
            if !returnEmbedding {
                structured.removeValue(forKey: "embedding")
                structured["embedding_sample"] = Array(event.embedding.prefix(8))
                structured["embedding_sample_count"] = min(8, event.embedding.count)
                structured["embedding_omitted"] = true
            }
            return mcpToolResult(
                text: try jsonStringFromObject(structured),
                structuredContent: structured
            )
        case "apple_similarity":
            guard let left = stringArgument(arguments, "left"),
                  let right = stringArgument(arguments, "right") else {
                throw SidecarFailure.usage("apple_similarity requires left and right")
            }
            let event = try similarityEvent(
                requestId: nil,
                left: left,
                right: right,
                language: stringArgument(arguments, "language")
            )
            return try mcpToolResult(
                text: try jsonString(event),
                structuredContent: objectFromEncodable(event)
            )
        default:
            throw SidecarFailure.unsupportedRequest("unsupported MCP tool '\(name)'")
        }
    }

    static func mcpToolResult(
        text: String,
        structuredContent: [String: Any]? = nil,
        isError: Bool = false
    ) -> [String: Any] {
        var result: [String: Any] = [
            "content": [
                [
                    "type": "text",
                    "text": text
                ]
            ],
            "isError": isError
        ]
        if let structuredContent {
            result["structuredContent"] = structuredContent
        }
        return result
    }

    static func mcpWriteResult(id: Any?, result: [String: Any]) {
        mcpWrite([
            "jsonrpc": "2.0",
            "id": id ?? NSNull(),
            "result": result
        ])
    }

    static func mcpWriteError(id: Any?, code: Int, message: String) {
        mcpWrite([
            "jsonrpc": "2.0",
            "id": id ?? NSNull(),
            "error": [
                "code": code,
                "message": message
            ]
        ])
    }

    static func mcpWrite(_ object: [String: Any]) {
        do {
            let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        } catch {
            let fallback = #"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error."}}"# + "\n"
            FileHandle.standardOutput.write(Data(fallback.utf8))
        }
    }

    static func jsonString<T: Encodable>(_ value: T) throws -> String {
        let data = try jsonEncoder().encode(value)
        return String(decoding: data, as: UTF8.self)
    }

    static func objectFromEncodable<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try jsonEncoder().encode(value)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    static func jsonStringFromObject(_ value: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    static func stringArgument(_ arguments: [String: Any], _ key: String) -> String? {
        arguments[key] as? String
    }

    static func doubleArgument(_ arguments: [String: Any], _ key: String) -> Double? {
        switch arguments[key] {
        case let value as Double:
            return value
        case let value as Int:
            return Double(value)
        case let value as String:
            return Double(value)
        default:
            return nil
        }
    }

    static func intArgument(_ arguments: [String: Any], _ key: String, fallback: String? = nil) -> Int? {
        let value = arguments[key] ?? fallback.flatMap { arguments[$0] }
        switch value {
        case let value as Int:
            return value > 0 ? value : nil
        case let value as Double:
            return value > 0 ? Int(value) : nil
        case let value as String:
            return Int(value).flatMap { $0 > 0 ? $0 : nil }
        default:
            return nil
        }
    }

    static func boolArgument(_ arguments: [String: Any], _ key: String) -> Bool? {
        switch arguments[key] {
        case let value as Bool:
            return value
        case let value as String:
            switch value.lowercased() {
            case "true", "1", "yes":
                return true
            case "false", "0", "no":
                return false
            default:
                return nil
            }
        default:
            return nil
        }
    }

    static func jsonValueArgument(_ arguments: [String: Any], _ key: String) throws -> JSONValue? {
        guard let value = arguments[key] else {
            return nil
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys])
            return try jsonDecoder().decode(JSONValue.self, from: data)
        } catch {
            throw SidecarFailure.invalidSchema("\(key) must be valid JSON")
        }
    }

    static func emit<T: Encodable>(_ value: T) {
        do {
            let line = try encodeJSONLine(value)
            FileHandle.standardOutput.write(Data(line.utf8))
        } catch {
            let fallback = #"{"type":"error","code":"encode_error","message":"failed to encode sidecar event"}"# + "\n"
            FileHandle.standardOutput.write(Data(fallback.utf8))
        }
    }

    static func emitBestEffort<T: Encodable>(_ value: T, toStdErr: Bool) {
        do {
            let line = try encodeJSONLine(value)
            let data = Data(line.utf8)
            if toStdErr {
                FileHandle.standardError.write(data)
            } else {
                FileHandle.standardOutput.write(data)
            }
        } catch {
            let fallback = "sidecar error\n"
            FileHandle.standardError.write(Data(fallback.utf8))
        }
    }

    static func writeStandardError(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }

    static func printUsage() {
        let usage = """
        rzn-apple-foundation

        Direct prompt:
          rzn-apple-foundation "Write one sentence about local AI."
          rzn-apple-foundation ask --prompt <text> [--instructions <text>] [--temperature <n>] [--max-tokens <n>]
          rzn-apple-foundation chat

        Commands:
          availability
          ask --prompt <text> [--instructions <text>] [--temperature <n>] [--max-tokens <n>]
          generate --prompt <text> [--instructions <text>] [--temperature <n>] [--max-tokens <n>] [--adapter-file <path>]
          structured --prompt <text> --schema <json> [--schema-name <name>] [--temperature <n>] [--max-tokens <n>] [--adapter-file <path>]
          structured --prompt <text> --schema-file schema.json
          adapter-info --adapter-file <path.fmadapter>
          adapter-compile --adapter-file <path.fmadapter>
          adapter-clean
          stream --prompt <text> [--instructions <text>] [--temperature <n>] [--max-tokens <n>]
          embed-info
          embed <text> [--language en] [--format json|vector|base64] [--precision float32|float64]
          embed --stdin [--language en]
          embed-batch < chunks.jsonl
          similarity <left> <right> [--language en]
          serve      JSONL sidecar mode for RZN host adapters
          mcp        MCP stdio mode exposing Apple generation and embedding tools
          version

        JSONL serve requests:
          {"id":"req-1","type":"availability"}
          {"id":"req-2","type":"generate","prompt":"Say hello"}
          {"id":"req-3","type":"structured","prompt":"Classify this","schema":{"type":"object","properties":{"category":{"type":"string","enum":["bug","feature"]}},"required":["category"]}}
          {"id":"req-4","type":"generate","prompt":"Say hello","adapter_file":"./task.fmadapter","compile_adapter":true}
          {"id":"req-5","type":"adapter_info","adapter_file":"./task.fmadapter"}
          {"id":"req-6","type":"stream","prompt":"Write one sentence"}
          {"id":"req-7","type":"embed","text":"A private model runs on-device.","language":"en"}
          {"id":"req-8","type":"similarity","left":"local AI","right":"on-device intelligence"}

        Use --stdin with ask/generate/stream/embed to read stdin.
        """
        print(usage)
    }
}
