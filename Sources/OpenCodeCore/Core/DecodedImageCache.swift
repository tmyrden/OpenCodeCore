nonisolated struct RecencyMap<Key: Hashable, Value> {
  fileprivate struct Node {
    var key: Key
    var value: Value
    var newer: Int
    var older: Int
  }

  private static var none: Int { -1 }
  private var nodes: [Node?] = []
  private var indexes: [Key: Int] = [:]
  private var free: [Int] = []
  private var newest = -1
  private var oldest = -1

  init() {}

  var count: Int { indexes.count }
  var isEmpty: Bool { indexes.isEmpty }

  /// Reads without counting as a use.
  func peek(_ key: Key) -> Value? {
    indexes[key].flatMap { nodes[$0]?.value }
  }

  /// Reads and makes `key` the most recently used.
  mutating func value(forKey key: Key) -> Value? {
    guard let index = indexes[key] else { return nil }
    touch(index)
    return nodes[index]?.value
  }

  /// Stores `value` as the most recently used, returning what it replaced.
  @discardableResult
  mutating func set(_ value: Value, forKey key: Key) -> Value? {
    if let index = indexes[key] {
      let old = nodes[index]?.value
      nodes[index]?.value = value
      touch(index)
      return old
    }
    let node = Node(key: key, value: value, newer: Self.none, older: Self.none)
    let index: Int
    if let reused = free.popLast() {
      nodes[reused] = node
      index = reused
    } else {
      nodes.append(node)
      index = nodes.count - 1
    }
    indexes[key] = index
    link(index)
    return nil
  }

  @discardableResult
  mutating func remove(_ key: Key) -> Value? {
    guard let index = indexes.removeValue(forKey: key) else { return nil }
    unlink(index)
    let old = nodes[index]?.value
    nodes[index] = nil
    free.append(index)
    return old
  }

  @discardableResult
  mutating func removeOldest() -> (key: Key, value: Value)? {
    guard oldest != Self.none, let node = nodes[oldest] else { return nil }
    remove(node.key)
    return (node.key, node.value)
  }

  mutating func removeAll() { self = Self() }

  /// Every key, least recently used first.
  var keysOldestFirst: [Key] {
    var keys: [Key] = []
    keys.reserveCapacity(count)
    var index = oldest
    while index != Self.none, let node = nodes[index] {
      keys.append(node.key)
      index = node.newer
    }
    return keys
  }

  private mutating func touch(_ index: Int) {
    guard index != newest else { return }
    unlink(index)
    link(index)
  }

  private mutating func link(_ index: Int) {
    nodes[index]?.older = newest
    nodes[index]?.newer = Self.none
    if newest != Self.none { nodes[newest]?.newer = index }
    newest = index
    if oldest == Self.none { oldest = index }
  }

  private mutating func unlink(_ index: Int) {
    guard let node = nodes[index] else { return }
    if node.newer != Self.none { nodes[node.newer]?.older = node.older } else { newest = node.older }
    if node.older != Self.none { nodes[node.older]?.newer = node.newer } else { oldest = node.newer }
  }
}

nonisolated extension RecencyMap.Node: Sendable where Key: Sendable, Value: Sendable {}
nonisolated extension RecencyMap: Sendable where Key: Sendable, Value: Sendable {}

