nonisolated extension OpenCodeAutocompleteAgent {
  /// The agents a person can choose: primary (or all-mode) and not hidden.
  static func choosable(_ agents: [OpenCodeAutocompleteAgent]) -> [OpenCodeAutocompleteAgent] {
    agents.filter { !$0.hidden && ($0.mode == "primary" || $0.mode == "all") }
  }

}
