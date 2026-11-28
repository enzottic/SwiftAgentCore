import Foundation

public enum ToolSafetyLevel: Sendable, Equatable {
    case safe
    case needsConfirmation
}

public protocol AgentTool {
    var name: String { get }
    var description: String { get }
    var inputSchema: JSONObject { get }
    var safetyLevel: ToolSafetyLevel { get }

    func execute(input: JSONObject) async throws -> String
    func humanReadableSummary(for input: JSONObject) -> String
    /// Whether this particular call needs the user's approval. Defaults to `safetyLevel == .needsConfirmation`;
    /// override it to let harmless calls of an otherwise gated tool through.
    func needsConfirmation(for input: JSONObject) -> Bool
}

public extension AgentTool {
    func needsConfirmation(for input: JSONObject) -> Bool { safetyLevel == .needsConfirmation }
}
