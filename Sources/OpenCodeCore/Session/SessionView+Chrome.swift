import Foundation
nonisolated enum ModelProviderGroup {
  /// The vendor's name for the Fused + Stack picker (OC-397): drops a
  /// `console-` connection prefix and keeps each known vendor's own casing
  /// (`"console-google"` → `"Google"`, `"fireworks-ai"` → `"Fireworks AI"`).
  static func canonicalVendorTitle(for providerID: String) -> String {
    let cleaned = providerID.hasPrefix("console-") ? String(providerID.dropFirst(8)) : providerID
    return switch cleaned {
    case "opencode": "OpenCode"
    case "opencode-go": "OpenCode Go"
    case "openai": "OpenAI"
    case "openrouter": "OpenRouter"
    case "github-copilot": "GitHub Copilot"
    case "xai": "xAI"
    case "deepseek": "DeepSeek"
    case "fireworks-ai": "Fireworks AI"
    case "nvidia": "NVIDIA"
    case "novita", "novita-chat-completion": "Novita"
    default: cleaned.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
  }
}
