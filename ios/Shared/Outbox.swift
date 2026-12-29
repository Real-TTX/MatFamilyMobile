import Foundation

/// Something done on a list that the server has not heard yet. In the supermarket there is often no network: what is checked off or added there is kept and sent later, in order.
struct PendingChange: Codable, Equatable, Identifiable, Sendable {
    enum Kind: Codable, Equatable, Sendable {
        case check(item: Int64, done: Bool)
        /// `done`: added and checked off before the server heard of it.
        case add(text: String, done: Bool)
    }

    let id: UUID
    let circle: Int64
    let list: Int64
    var kind: Kind

    init(circle: Int64, list: Int64, _ kind: Kind) { (id, self.circle, self.list, self.kind) = (UUID(), circle, list, kind) }

    /// The id its entry has in the list as long as the server gave it none: below zero, the same as long as the app runs.
    var placeholder: Int64 { -Int64(UInt32(truncatingIfNeeded: id.hashValue)) - 1 }
}

extension [PendingChange] {
    /// A list as the person left it: what the server said last, and on it what waits.
    func on(_ detail: ListDetail) -> ListDetail {
        var result = detail
        for change in self where change.list == detail.list.id {
            switch change.kind {
            case .check(let item, let done):
                if let index = result.items.firstIndex(where: { $0.id == item }) { result.items[index].done = done }
            case .add(let text, let done):
                for line in text.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !line.isEmpty {
                    result.items.append(ListItem(id: change.placeholder, listId: detail.list.id, text: line, quantity: nil, aisle: 0, aisleName: nil, notes: nil, assignee: nil,
                                                 due: nil, dueTime: nil, rule: nil, ruleText: nil, done: done, doneAt: nil))
                }
            }
        }
        result.list.open = result.items.count { !$0.done }
        result.list.done = result.items.count - result.list.open
        return result
    }

    /// Whether an entry was checked off or put back and the server has not heard it.
    func done(_ item: Int64) -> Bool? {
        for change in reversed() { if case .check(item, let done) = change.kind { return done } }
        return nil
    }

    /// Checking the same entry twice leaves one change; an entry the server does not know yet is changed where it waits.
    mutating func check(_ item: ListItem, done: Bool, circle: Int64) {
        if let index = firstIndex(where: { $0.placeholder == item.id }) {
            if case .add(let text, _) = self[index].kind { self[index].kind = .add(text: text, done: done) }
            return
        }
        removeAll { if case .check(item.id, _) = $0.kind { true } else { false } }
        append(PendingChange(circle: circle, list: item.listId, .check(item: item.id, done: done)))
    }
}
