import Foundation

public protocol LLMProvider {
    var providerType: LLMProviderType { get }
    var displayName: String { get }

    func checkAvailability() async -> Bool
    func availableModels() async throws -> [LLMModelInfo]

    func sendMessage(
        system: String,
        messages: [LLMMessage],
        tools: [ToolDefinition],
        onTextDelta: @escaping (String) -> Void
    ) async throws -> LLMResponse

    func sendMessage(
        system: String,
        messages: [LLMMessage],
        tools: [ToolDefinition],
        onTextDelta: @escaping (String) -> Void,
        onReasoningDelta: @escaping (String) -> Void
    ) async throws -> LLMResponse
}

public extension LLMProvider {
    func sendMessage(
        system: String,
        messages: [LLMMessage],
        tools: [ToolDefinition],
        onTextDelta: @escaping (String) -> Void,
        onReasoningDelta: @escaping (String) -> Void
    ) async throws -> LLMResponse {
        try await sendMessage(system: system, messages: messages, tools: tools, onTextDelta: onTextDelta)
    }
}
