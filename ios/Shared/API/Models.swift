import Foundation

// What MatFamily answers (docs/APP-API.md there, `AppRecords.cs`). The names are those of the JSON.

struct ServerInfo: Decodable, Sendable { let app: String }

struct Me: Codable, Equatable, Sendable {
    struct Person: Codable, Equatable, Sendable {
        let id: Int64
        let name: String
        let email: String
        let language: String
        let timeZone: String
    }

    let person: Person
    let circles: [CircleEntry]
    let current: Int64?
    let colors: [String]
    let aisles: [Aisle]
    let features: [String]
}

struct Aisle: Codable, Hashable, Sendable, Identifiable {
    let id: Int
    let name: String
}

struct CircleEntry: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let name: String
    let color: String
    let role: Role
    let members: Int
}

enum Role: String, Codable, CaseIterable, Sendable, Identifiable {
    case admin, adult, child, guest
    var id: String { rawValue }
}

struct Member: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let name: String
    let initials: String
    let color: String
    let role: Role
    let birthday: Day?
    let hasAccount: Bool
    let isMe: Bool
}

struct CircleDetail: Codable, Equatable, Sendable {
    let id: Int64
    let name: String
    let color: String
    let role: Role
    let memberId: Int64
    let members: [Member]

    var canEdit: Bool { role != .guest }
    var isAdmin: Bool { role == .admin }
    func member(_ id: Int64?) -> Member? { members.first { $0.id == id } }
}

struct Invitation: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let url: String
    let role: Role
    let memberId: Int64?
    let expires: Date
}

/// What an invitation is for, before somebody accepts it.
struct InvitationLook: Decodable, Sendable { let circleName: String }

/// One time an event takes place; a birthday has no event.
struct Occurrence: Codable, Hashable, Sendable, Identifiable {
    let eventId: Int64?
    /// The day the series names: with the event it names this one time.
    let date: Day
    let title: String
    let start: Day
    let startTime: ClockTime?
    let end: Day
    let endTime: ClockTime?
    let location: String?
    let repeats: Bool
    let isPrivate: Bool
    let members: [Int64]
    let reminder: Int?

    var id: String { "\(eventId.map(String.init) ?? "b\(members.first ?? 0)")@\(date.text)" }
    var isBirthday: Bool { eventId == nil }
    func isOn(_ day: Day) -> Bool { start <= day && end >= day }
}

struct EventDetail: Codable, Equatable, Sendable, Identifiable {
    let id: Int64
    let title: String
    let start: Day
    let startTime: ClockTime?
    let end: Day
    let endTime: ClockTime?
    let location: String?
    let notes: String?
    let rule: String?
    let ruleText: String?
    let isPrivate: Bool
    let reminder: Int?
    let members: [Int64]
    let canDelete: Bool
}

/// Which times of a series a change is for.
enum SeriesScope: String, CaseIterable, Sendable, Identifiable {
    case one, following, all
    var id: String { rawValue }
}

enum ListKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case shopping, tasks, other
    var id: String { rawValue }
}

struct FamilyList: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let name: String
    let kind: ListKind
    let color: String
    var open: Int
    var done: Int
}

struct ListItem: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let listId: Int64
    let text: String
    let quantity: String?
    let aisle: Int
    let aisleName: String?
    let notes: String?
    let assignee: Int64?
    let due: Day?
    let dueTime: ClockTime?
    let rule: String?
    let ruleText: String?
    var done: Bool
    let doneAt: Date?
}

struct ListDetail: Codable, Equatable, Sendable {
    var list: FamilyList
    var items: [ListItem]
    /// After adding: the entries that are new or were raised.
    var added: [Int64]?
}

struct Recipe: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let name: String
    let servings: Int
    let minutes: Int?
    let favorite: Bool
    let photo: Int64?
}

struct RecipeDetail: Codable, Equatable, Sendable, Identifiable {
    let id: Int64
    let name: String
    let servings: Int
    let minutes: Int?
    let favorite: Bool
    let photo: Int64?
    /// As they were typed, for `servings`.
    let ingredients: String
    let steps: String
    let source: String?
    /// For how many the `lines` are.
    let `for`: Int
    let lines: [String]

    var stepLines: [String] { steps.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
}

enum MealKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case breakfast, lunch, dinner, snack
    var id: String { rawValue }
}

struct Meal: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let date: Day
    let kind: MealKind
    let text: String
    let recipeId: Int64?
    let title: String
}

struct Photo: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let width: Int
    let height: Int
}

struct Comment: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let author: Int64
    let authorName: String
    let text: String
    let created: Date
    let canDelete: Bool
}

struct Post: Codable, Hashable, Sendable, Identifiable {
    let id: Int64
    let author: Int64
    let authorName: String
    let authorColor: String
    let text: String
    let created: Date
    let photos: [Photo]
    let likes: Int
    let liked: Bool
    let comments: [Comment]
    let canDelete: Bool
}

struct PostPage: Codable, Equatable, Sendable {
    let posts: [Post]
    let more: Bool
}

/// The start page: what is today, what comes, what is to do.
struct Home: Codable, Equatable, Sendable {
    let today: Day
    let now: [Occurrence]
    let soon: [Occurrence]
    let tasks: [ListItem]
    let lists: [FamilyList]
    let meals: [Meal]
    let posts: [Post]
}
