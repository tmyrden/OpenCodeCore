import Foundation
nonisolated enum ModelProviderGroup {
  static func title(for providerID: String) -> String {
    switch providerID {
    case "opencode": "OpenCode"
    case "opencode-go": "OpenCode Go"
    case "openai": "OpenAI"
    case "anthropic": "Anthropic"
    case "google": "Google"
    case "openrouter": "OpenRouter"
    case "github-copilot": "GitHub Copilot"
    case "xai": "xAI"
    case "deepseek": "DeepSeek"
    case "mistral": "Mistral"
    case "groq": "Groq"
    case "amazon-bedrock": "Amazon Bedrock"
    case "google-vertex": "Google Vertex"
    case "azure": "Azure"
    default:
      providerID.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
  }

  /// The vendor's name for the Fused + Stack picker (OC-397): drops a
  /// `console-` connection prefix and names a few more vendors
  /// (`"console-google"` → `"Google"`, `"fireworks-ai"` → `"Fireworks AI"`).
  static func canonicalVendorTitle(for providerID: String) -> String {
    let cleaned = providerID.hasPrefix("console-") ? String(providerID.dropFirst(8)) : providerID
    return switch cleaned {
    case "meta": "Meta"
    case "fireworks-ai": "Fireworks AI"
    case "nvidia": "NVIDIA"
    case "novita", "novita-chat-completion": "Novita"
    default: title(for: cleaned)
    }
  }
}

