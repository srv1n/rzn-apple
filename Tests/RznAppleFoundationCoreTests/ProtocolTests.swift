import Foundation
import Testing
@testable import RznAppleFoundationCore

@Test func snapshotDeltaReturnsOnlySuffixForPrefixSnapshots() {
    #expect(snapshotDelta(previous: "hello", current: "hello world") == " world")
}

@Test func snapshotDeltaFallsBackToFullContentOnRewrite() {
    #expect(snapshotDelta(previous: "hello world", current: "hola") == "hola")
}

@Test func requestDecodesSnakeCaseOptions() throws {
    let json = #"{"id":"1","type":"generate","prompt":"hi","options":{"maximum_response_tokens":32,"temperature":0.2}}"#
    let request = try jsonDecoder().decode(SidecarRequest.self, from: Data(json.utf8))
    #expect(request.id == "1")
    #expect(request.options?.maximumResponseTokens == 32)
    #expect(request.options?.temperature == 0.2)
}

@Test func cosineSimilarityIdenticalVectorsIsOne() {
    #expect(abs(cosineSimilarity([1, 2, 3], [1, 2, 3]) - 1.0) < 0.000001)
}

@Test func cosineSimilarityOrthogonalVectorsIsZero() {
    #expect(abs(cosineSimilarity([1, 0], [0, 1])) < 0.000001)
}

@Test func normalizationLeavesZeroVectorSafe() {
    #expect(normalizedVector([0, 0, 0]) == [0, 0, 0])
}

@Test func requestDecodesEmbeddingFields() throws {
    let json = #"{"id":"e1","type":"embed","text":"hello","language":"en-US","embedding_options":{"pooling":"mean_sentence","normalize":false}}"#
    let request = try jsonDecoder().decode(SidecarRequest.self, from: Data(json.utf8))
    #expect(request.type == "embed")
    #expect(request.text == "hello")
    #expect(request.language == "en-US")
    #expect(request.embeddingOptions?.pooling == "mean_sentence")
    #expect(request.embeddingOptions?.normalize == false)
}

@Test func requestDecodesStructuredSchemaFields() throws {
    let json = #"{"id":"s1","type":"structured","prompt":"Classify this","schema_name":"Ticket","include_schema_in_prompt":false,"schema":{"type":"object","properties":{"title":{"type":"string"},"urgent":{"type":"boolean"}},"required":["title"]}}"#
    let request = try jsonDecoder().decode(SidecarRequest.self, from: Data(json.utf8))
    #expect(request.id == "s1")
    #expect(request.type == "structured")
    #expect(request.schemaName == "Ticket")
    #expect(request.includeSchemaInPrompt == false)

    guard case .object(let schema)? = request.schema,
          case .object(let properties)? = schema["properties"] else {
        Issue.record("expected object schema")
        return
    }
    #expect(properties.keys.contains("title"))
    #expect(properties.keys.contains("urgent"))
}

@Test func structuredResponseEventEncodesStructuredContent() throws {
    let event = StructuredResponseEvent(
        requestId: "s1",
        schemaName: "Ticket",
        content: .object([
            "title": .string("Save crash"),
            "urgent": .bool(false)
        ]),
        durationMs: 12,
        tsMs: 100
    )
    let data = try jsonEncoder().encode(event)
    let decoded = try jsonDecoder().decode(StructuredResponseEvent.self, from: data)
    #expect(decoded.type == "structured_response")
    #expect(decoded.requestId == "s1")
    #expect(decoded.schemaName == "Ticket")
    #expect(decoded.content == event.content)
}

@Test func requestDecodesAdapterFields() throws {
    let json = #"{"id":"a1","type":"generate","prompt":"hi","adapter_file":"/tmp/demo.fmadapter","compile_adapter":true}"#
    let request = try jsonDecoder().decode(SidecarRequest.self, from: Data(json.utf8))
    #expect(request.id == "a1")
    #expect(request.adapterFile == "/tmp/demo.fmadapter")
    #expect(request.compileAdapter == true)
}

@Test func adapterEventsRoundTrip() throws {
    let info = AdapterInfoEvent(
        requestId: "a1",
        source: "file",
        adapterFile: "/tmp/demo.fmadapter",
        loaded: true,
        metadata: .object(["task": .string("classification")]),
        compatibleIdentifiers: ["demo"]
    )
    let decodedInfo = try jsonDecoder().decode(AdapterInfoEvent.self, from: jsonEncoder().encode(info))
    #expect(decodedInfo.type == "adapter_info")
    #expect(decodedInfo.adapterFile == "/tmp/demo.fmadapter")
    #expect(decodedInfo.metadata == info.metadata)

    let compiled = AdapterCompileEvent(
        requestId: "a1",
        source: "file",
        adapterFile: "/tmp/demo.fmadapter",
        compiled: true,
        durationMs: 10
    )
    let decodedCompile = try jsonDecoder().decode(AdapterCompileEvent.self, from: jsonEncoder().encode(compiled))
    #expect(decodedCompile.type == "adapter_compile")
    #expect(decodedCompile.compiled == true)
}
