#if DEBUG
import Foundation

/// A MatFamily in memory with the sample family (`DemoData`), its days moved to today: the pictures, the unit tests and trying the app without a server.
final class FakeFamily: FakeServer, @unchecked Sendable {
    typealias Object = [String: Any]

    let token = "mfa_demo"
    private let lock = NSRecursiveLock()
    private var answers: [String: Any]
    private var nextID: Int64 = 1000
    private var polls = 0
    /// Every request as "GET circles/1/home".
    private var log: [String] = []

    var isOffline = false
    var isSignedOut = false
    /// False: a MatCloud from before MatFamily.
    var knowsMatFamily = true
    /// Nil: nobody ever allows the device.
    var pollsUntilAllowed: Int? = 1

    init() {
        let shift = Day(DemoData.recorded)!.days(to: .today)
        let raw = DemoData.answers.replacing(/\d{4}-\d{2}-\d{2}/) { match in
            // the days around the recording move, a birthday stays
            guard let day = Day(String(match.output)), abs(Day(DemoData.recorded)!.days(to: day)) < 120 else { return String(match.output) }
            return day.adding(shift).text
        }
        answers = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? Object) ?? [:]
    }

    var requests: [String] { lock.withLock { log } }

    func change(_ path: String, _ work: (inout Object) -> Void) {
        lock.withLock {
            var one = answers[path] as? Object ?? [:]
            work(&one)
            answers[path] = one
        }
    }

    func empty() {
        lock.withLock {
            for path in ["events", "lists", "tasks", "recipes", "meals", "meals/needs"] { answers["circles/1/" + path] = [Object]() }
            answers["circles/1/posts"] = ["posts": [Object](), "more": false] as Object
            change("circles/1/home") { home in for key in ["now", "soon", "tasks", "lists", "meals", "posts"] { home[key] = [Object]() } }
        }
    }

    func noCircle() { change("me") { $0["circles"] = [Object](); $0["current"] = NSNull() } }

    // MARK: - answering

    func handle(_ request: URLRequest, body: Data) -> FakeReply {
        lock.withLock {
            guard !isOffline else { return .fail(.notConnectedToInternet) }
            let method = request.httpMethod ?? "GET"
            let path = String(request.url!.path.trimmingPrefix("/api/apps/v1/").trimmingPrefix("/api/v1/family/"))
            log.append("\(method) \(path)")
            let json = (try? JSONSerialization.jsonObject(with: body) as? Object) ?? [:]
            if let answer = signIn(path) ?? cloud(path, json) { return answer }
            guard !isSignedOut, request.value(forHTTPHeaderField: "Authorization") == "Bearer " + token else { return .error(401, "The token does not work.") }
            let query = Dictionary(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.map { ($0.name, $0.value ?? "") } ?? []) { $1 }
            return method == "GET" ? get(path, query) : change(method, path, json, query)
        }
    }

    private func signIn(_ path: String) -> FakeReply? {
        switch path {
        case "device/start":
            return .json(200, ["deviceCode": "device", "userCode": "KRTM-4821", "verificationUrl": "https://family.example.com/Account/Apps/Link?code=KRTM-4821", "interval": 1, "expiresIn": 600])
        case "device/poll":
            polls += 1
            guard let pollsUntilAllowed, polls >= pollsUntilAllowed else { return .json(428, ["error": "authorization_pending", "message": "waiting"]) }
            return .json(200, ["token": token, "accountName": "Anna"])
        case "device/logout": return .json(204, [:])
        default: return nil
        }
    }

    /// The sign-in of MatCloud, whose app MatFamily is.
    private func cloud(_ path: String, _ json: Object) -> FakeReply? {
        switch path {
        case "/api/v1/devices/link":
            guard knowsMatFamily, json["app"] as? String == FamilyClient.cloudApp else { return .error(422, "Diese Anwendung gibt es nicht.", field: "app") }
            return .json(200, ["code": "KRTM-4821", "verificationUrl": "https://matcloud.info/link?code=KRTM-4821", "pollToken": "poll", "expiresInSeconds": 600, "intervalSeconds": 1])
        case "/api/v1/devices/link/poll":
            polls += 1
            guard let pollsUntilAllowed, polls >= pollsUntilAllowed else { return .json(200, ["state": "Pending"]) }
            let account: Object = ["userName": "anna@example.com", "displayName": "Anna", "deviceName": "iPhone", "app": "family", "serverVersion": "0.1.300"]
            return .json(200, ["state": "Approved", "login": ["token": token, "deviceId": 7, "account": account] as Object])
        case "/api/v1/devices/logout": return .json(204, [:])
        default: return nil
        }
    }

    private func reply(_ value: Any, _ status: Int = 200) -> FakeReply { .answer(status, (try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed)) ?? Data()) }

    private func get(_ path: String, _ query: [String: String]) -> FakeReply {
        if path == "live" { return .answer(200, Data(": hello\n\n".utf8), type: "text/event-stream") }
        if path.hasPrefix("photos/") {
            guard let data = DemoData.photos[String(path.dropFirst(7))].flatMap({ Data(base64Encoded: $0) }) else { return .error(404, "Not found") }
            return .answer(200, data, type: "image/jpeg")
        }
        let rows = answers[path] as? [Object]
        func between(_ start: String, _ end: String) -> FakeReply {
            guard let from = query["from"], let to = query["to"] else { return reply(rows ?? []) }
            return reply((rows ?? []).filter { ($0[start] as! String) <= to && ($0[end] as! String) >= from })
        }
        if path.hasSuffix("/events") { return between("start", "end") }
        if path.hasSuffix("/meals") { return between("date", "date") }
        if path.hasSuffix("/tasks") { return reply(tasks(until: query["to"] ?? Day.today.text)) }
        if path.hasSuffix("/lists") { return reply(lists) }
        if path.hasSuffix("/home"), var home = answers[path] as? Object {
            (home["lists"], home["tasks"]) = (lists, tasks(until: Day.today.text))
            return reply(home)
        }
        if path.contains("/recipes/"), let servings = query["servings"].flatMap({ Int($0) }), var recipe = answers[path] as? Object {
            let factor = Double(servings) / Double(recipe["servings"] as! Int)
            recipe["lines"] = (recipe["lines"] as! [String]).map { line in
                line.replacing(/^\d+/) { (Double($0.output)! * factor).formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
            }
            recipe["for"] = servings
            return reply(recipe)
        }
        guard let answer = answers[path] else { return .error(404, "This does not exist (any more).") }
        return reply(answer)
    }

    private var lists: [Object] {
        ((answers["circles/1/lists"] as? [Object]) ?? []).map { list in
            guard let items = (answers["circles/1/lists/\(list["id"]!)"] as? Object)?["items"] as? [Object] else { return list }
            return list.merging(["open": items.count { !($0["done"] as! Bool) }, "done": items.count { $0["done"] as! Bool }]) { $1 }
        }
    }

    private func detail(_ id: Any) -> Object {
        var detail = answers["circles/1/lists/\(id)"] as? Object ?? [:]
        detail["list"] = lists.first { "\($0["id"]!)" == "\(id)" }
        return detail
    }

    private func tasks(until day: String) -> [Object] {
        lists.flatMap { (detail($0["id"]!)["items"] as? [Object]) ?? [] }
            .filter { !($0["done"] as! Bool) && (($0["due"] as? String).map { $0 <= day } ?? false) }
            .sorted { ($0["due"] as! String) < ($1["due"] as! String) }
    }

    private func new() -> Int64 {
        nextID += 1
        return nextID
    }

    private func item(_ text: String, _ list: Any) -> Object {
        ["id": new(), "listId": Int64("\(list)")!, "text": text, "quantity": NSNull(), "aisle": 0, "aisleName": "Sonstiges", "notes": NSNull(), "assignee": NSNull(), "due": NSNull(),
         "dueTime": NSNull(), "rule": NSNull(), "ruleText": NSNull(), "done": false, "doneAt": NSNull()]
    }

    /// The list an entry is on, and the entry changed; nil takes it away.
    private func changeItem(_ id: String, _ work: (Object) -> Object?) -> Object? {
        for list in lists {
            let path = "circles/1/lists/\(list["id"]!)"
            guard var detail = answers[path] as? Object, var items = detail["items"] as? [Object], let index = items.firstIndex(where: { "\($0["id"]!)" == id }) else { continue }
            let old = items[index]
            let new = work(old)
            if let new { items[index] = new } else { items.remove(at: index) }
            detail["items"] = items
            answers[path] = detail
            return new ?? old
        }
        return nil
    }

    private func change(_ method: String, _ path: String, _ json: Object, _ query: [String: String]) -> FakeReply {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count > 2 else {
            if path == "circles" {
                let made: Object = ["id": 1, "name": json["name"] ?? "", "color": json["color"] ?? "", "role": "admin", "memberId": 1,
                                    "members": (answers["circles/1"] as! Object)["members"]!]
                answers["circles/1"] = made
                change("me") { $0["circles"] = [["id": 1, "name": json["name"] ?? "", "color": json["color"] ?? "", "role": "admin", "members": 1] as Object]; $0["current"] = 1 }
                return reply(made, 201)
            }
            return reply(answers[path] ?? Object())
        }
        switch (method, parts[2], parts.count > 4 ? parts[4] : "") {
        case ("POST", "items", "check"):
            let done = json["done"] as? Bool ?? true
            guard let item = changeItem(parts[3], { old in
                // a repeating task moves on
                if done, old["rule"] is String, let due = (old["due"] as? String).flatMap({ Day($0) }) { return old.merging(["due": due.adding(7).text]) { $1 } }
                return old.merging(["done": done]) { $1 }
            }) else { return .error(404, "This does not exist (any more).") }
            return reply(item)
        case ("PUT", "items", _):
            guard let item = changeItem(parts[3], { $0.merging(json) { $1 } }) else { return .error(404, "This does not exist (any more).") }
            return reply(item)
        case ("DELETE", "items", _):
            _ = changeItem(parts[3]) { _ in nil }
            return .json(204, [:])
        case ("POST", "lists", "items"):
            var added: [Any] = []
            change("circles/1/lists/\(parts[3])") { detail in
                let lines = (json["text"] as? String ?? "").split(separator: "\n").map { item(String($0), parts[3]) }
                added = lines.map { $0["id"]! }
                detail["items"] = lines + (detail["items"] as? [Object] ?? [])
            }
            return reply(detail(parts[3]).merging(["added": added]) { $1 }, 201)
        case ("POST", "lists", "clear"):
            change("circles/1/lists/\(parts[3])") { detail in detail["items"] = (detail["items"] as! [Object]).filter { !($0["done"] as! Bool) } }
            return reply(detail(parts[3]))
        case ("POST", "lists", ""):
            let id = new()
            let list = json.merging(["id": id, "open": 0, "done": 0]) { $1 }
            answers["circles/1/lists"] = (answers["circles/1/lists"] as! [Object]) + [list]
            answers["circles/1/lists/\(id)"] = ["list": list, "items": [Object]()] as Object
            return reply(detail(id), 201)
        case ("POST", "shop", _):
            let list = json["listId"] as? Int64 ?? 1
            change("circles/1/lists/\(list)") { detail in detail["items"] = (json["lines"] as? [String] ?? []).map { item($0, list) } + (detail["items"] as! [Object]) }
            return reply(detail(list))
        case ("POST", "posts", "like"):
            return changePost(parts[3]) { post in
                let on = json["on"] as? Bool ?? true
                post["likes"] = max(0, (post["likes"] as! Int) + (on ? 1 : -1))
                post["liked"] = on
            }
        case ("POST", "posts", "comments"):
            return changePost(parts[3], 201) { post in
                let comment: Object = ["id": new(), "author": 1, "authorName": "Anna", "text": json["text"] ?? "", "created": Date().ISO8601Format(), "canDelete": true]
                post["comments"] = (post["comments"] as! [Object]) + [comment]
            }
        case ("POST", "posts", ""):
            let post: Object = ["id": new(), "author": 1, "authorName": "Anna", "authorColor": "#c2362b", "text": "", "created": Date().ISO8601Format(), "photos": [Object](), "likes": 0,
                                "liked": false, "comments": [Object](), "canDelete": true]
            change("circles/1/posts") { $0["posts"] = [post] + ($0["posts"] as! [Object]) }
            return reply(post, 201)
        case ("POST", "events", _), ("PUT", "events", _):
            guard let title = json["title"] as? String, !title.isEmpty else { return .error(422, "Bitte dieses Feld ausfüllen.", field: "title") }
            let id = parts.count > 3 ? Int64(parts[3])! : new()
            let event = json.merging(["id": id, "ruleText": NSNull(), "canDelete": true]) { $1 }
            answers["circles/1/events/\(id)"] = event
            let time = json.merging(["eventId": id, "date": json["start"]!, "repeats": json["rule"] is String]) { $1 }
            answers["circles/1/events"] = (answers["circles/1/events"] as! [Object]).filter { $0["eventId"] as? Int64 != id } + [time]
            return reply(event, parts.count > 3 ? 200 : 201)
        case ("DELETE", "events", _):
            answers["circles/1/events"] = (answers["circles/1/events"] as! [Object]).filter { "\($0["eventId"] ?? "")" != parts[3] || (query["scope"] == "one" && $0["date"] as? String != query["date"]) }
            return .json(204, [:])
        case ("POST", "meals", _):
            let recipe = (answers["circles/1/recipes"] as! [Object]).first { $0["id"] as? Int == json["recipeId"] as? Int }
            let meal = json.merging(["id": new(), "title": recipe?["name"] ?? json["text"] ?? ""]) { $1 }
            answers["circles/1/meals"] = (answers["circles/1/meals"] as! [Object]) + [meal]
            return reply(meal, 201)
        case ("POST", "invites", _):
            let invite: Object = ["id": new(), "url": "https://family.example.com/Join/7d9c2f1e-5b0a-4f2c-9f0e-2a6f0f1d9b31", "role": json["role"] ?? "adult", "memberId": json["memberId"] ?? NSNull(),
                                  "expires": Date().addingTimeInterval(7 * 86400).ISO8601Format()]
            answers["circles/1/invites"] = (answers["circles/1/invites"] as! [Object]) + [invite]
            return reply(invite, 201)
        case ("POST", "feed", _): return .json(200, ["url": "https://family.example.com/calendar/feed/0b6f2a44-6a0c-4c39-9f3c-0f5f5a7f1c11.ics"])
        case ("DELETE", _, _), ("POST", "select", _): return .json(204, [:])
        default: return reply(answers[path] ?? json, method == "POST" ? 201 : 200)
        }
    }

    private func changePost(_ id: String, _ status: Int = 200, _ work: (inout Object) -> Void) -> FakeReply {
        var changed: Object?
        change("circles/1/posts") { page in
            var posts = page["posts"] as! [Object]
            guard let index = posts.firstIndex(where: { "\($0["id"]!)" == id }) else { return }
            work(&posts[index])
            changed = posts[index]
            page["posts"] = posts
        }
        return changed.map { reply($0, status) } ?? .error(404, "This does not exist (any more).")
    }
}
#endif
