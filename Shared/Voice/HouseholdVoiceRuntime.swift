import Foundation
import JavaScriptCore
import CryptoKit

/// One source of parsing/reducer rules: the same bundled JS is exercised by the Node acceptance runner.
/// The runtime has no ModelContext, file/network API or executable AI-generated code.
@MainActor
final class HouseholdVoiceRuntime {
    enum Failure: LocalizedError {
        case unavailable, invalidResponse(String)
        var errorDescription: String? {
            switch self {
            case .unavailable: return "The local voice interpreter is unavailable. Your data is unchanged."
            case .invalidResponse(let message): return message
            }
        }
    }
    private let context: JSContext
    init() throws {
        guard let context = JSContext(),
              let url = Bundle.main.url(forResource: "HouseholdVoice", withExtension: "js") else { throw Failure.unavailable }
        self.context = context
        context.evaluateScript(try String(contentsOf: url, encoding: .utf8))
        guard context.exception == nil, let v2 = Bundle.main.url(forResource: "VoicePlanV2", withExtension: "js") else { throw Failure.unavailable }
        context.evaluateScript(try String(contentsOf: v2, encoding: .utf8))
        guard context.exception == nil else { throw Failure.unavailable }
    }
    func call(_ method: String, arguments: [Any], namespace: String = "HouseholdVoice") throws -> [String: Any] {
        context.exception = nil
        guard let function = context.objectForKeyedSubscript(namespace)?.objectForKeyedSubscript(method),
              let value = function.call(withArguments: arguments), context.exception == nil,
              let object = value.toDictionary() as? [String: Any], JSONSerialization.isValidJSONObject(object)
        else { throw Failure.invalidResponse(context.exception?.toString() ?? "Invalid interpreter response") }
        return object
    }
    static func data(_ value: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }
    static func object(_ data: Data) throws -> [String: Any] {
        guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure.unavailable }
        return value
    }
    static func stableID(_ key: String) -> UUID {
        let b = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        return UUID(uuid: (b[0],b[1],b[2],b[3],b[4],b[5],b[6],b[7],b[8],b[9],b[10],b[11],b[12],b[13],b[14],b[15]))
    }
}
