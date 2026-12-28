import Foundation
import UIKit

#if DEBUG
/// A made-up Support Slot, for looking at (and taking pictures of) real screens without
/// signing in or touching the live project. Launch with `-demoArtist` or `-demoPromoter`.
/// Everything here is invented sample data: fictional acts, venues and people. It lives only
/// in debug builds and never talks to the network: requests are answered in the app itself.
enum DemoServer {
    enum Persona { case artist, promoter }
    nonisolated(unsafe) static var persona: Persona = .artist

    static let meArtist = "11111111-1111-4111-8111-111111111111"
    static let mePromoter = "22222222-2222-4222-8222-222222222222"
    static let otherPromoter = "33333333-3333-4333-8333-333333333333"
    static let applicants = ["a2a2a2a2-0000-4000-8000-000000000002", "a3a3a3a3-0000-4000-8000-000000000003", "a4a4a4a4-0000-4000-8000-000000000004"]

    /// A store wired to the in-app server, or nil when the demo wasn't asked for.
    @MainActor static func makeStoreIfRequested() -> AppStore? {
        let args = CommandLine.arguments
        guard args.contains("-demoArtist") || args.contains("-demoPromoter") else { return nil }
        persona = args.contains("-demoPromoter") ? .promoter : .artist
        UserDefaults.standard.set(true, forKey: "hasLaunchedBefore")
        let uid = persona == .artist ? meArtist : mePromoter
        let session = AuthSession(accessToken: "demo.token.value", refreshToken: "demo-refresh",
                                  expiresAt: Date(timeIntervalSince1970: 4_000_000_000),
                                  user: AuthUser(id: uid, email: "demo@example.test", emailConfirmedAt: Date(), factors: nil, identities: nil,
                                                 userMetadata: AuthUserMetadata(role: persona == .artist ? "artist" : "promoter")))
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(session) { Keychain.set(data, for: "session") }
        let c = URLSessionConfiguration.ephemeral
        c.protocolClasses = [DemoURLProtocol.self]
        return AppStore(config: AppConfig(host: "demo.supportslot.test", anonKey: String(repeating: "d", count: 32)), session: URLSession(configuration: c))
    }

    // MARK: Dates and pictures

    static func day(_ offset: Int) -> String {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/London")!
        let d = cal.date(byAdding: .day, value: offset, to: Date())!
        let f = DateFormatter(); f.calendar = cal; f.timeZone = cal.timeZone; f.locale = Locale(identifier: "en_GB"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }
    static func stamp(_ dayOffset: Int, hour: Int = 10) -> String {
        let d = Date().addingTimeInterval(TimeInterval(dayOffset * 86_400 + (hour - 12) * 3600))
        return ISO8601DateFormatter().string(from: d)
    }
    static func tile(_ r: Double, _ g: Double, _ b: Double, mark: String) -> String? {
        let size = CGSize(width: 360, height: 360)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(red: r, green: g, blue: b, alpha: 1).setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            UIColor.black.withAlphaComponent(0.55).setFill()
            ctx.cgContext.move(to: CGPoint(x: 360, y: 0)); ctx.cgContext.addLine(to: CGPoint(x: 360, y: 360)); ctx.cgContext.addLine(to: CGPoint(x: 0, y: 360)); ctx.cgContext.fillPath()
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 150, weight: .heavy), .foregroundColor: UIColor.white.withAlphaComponent(0.9)]
            let s = NSAttributedString(string: mark, attributes: attrs)
            let sz = s.size(); s.draw(at: CGPoint(x: (360 - sz.width) / 2, y: (360 - sz.height) / 2 - 20))
        }
        return ImageProcessor.dataURL(from: img, maxDimension: 360, cropSquare: true)
    }

    // MARK: Fixtures

    static func venue(_ id: String, _ name: String, _ city: String, _ cap: Int, _ addr: String, _ region: String, _ lat: Double, _ lon: Double) -> [String: Any] {
        ["id": id, "name": name, "city": city, "capacity": cap, "address": addr, "image_url": NSNull(), "verification": "verified",
         "country": "England", "region": region, "lat": lat, "lon": lon]
    }
    static var venues: [[String: Any]] {
        [venue("v-copper", "The Copper Room", "Manchester", 350, "14 Canal Street, Manchester M1 3EZ", "Greater Manchester", 53.4808, -2.2426),
         venue("v-harbour", "Harbour Hall", "Bristol", 220, "9 Quay Lane, Bristol BS1 4DJ", "Bristol", 51.4545, -2.5879),
         venue("v-oldhall", "The Old Hall", "Banbury", 180, "12 High Street, Banbury OX16 1AA", "Oxfordshire", 52.0629, -1.3398)]
    }

    static func slot(_ id: String, _ headliner: String, _ v: [String: Any], offset: Int, deadline: Int, genres: [String], fee: Int, travel: Int,
                     attendance: Int, urgent: Bool = false, applicants: Int, desc: String, tile t: String?) -> [String: Any] {
        ["id": id, "promoter_id": persona == .promoter ? mePromoter : otherPromoter, "venue_id": v["id"]!, "headliner": headliner,
         "headliner_image_url": t as Any, "artist_photo_url": t as Any, "city": v["city"]!, "country": "England", "region": v["region"]!,
         "lat": v["lat"]!, "lon": v["lon"]!, "date": day(offset), "doors_time": "19:00:00", "set_time": "20:00:00", "performance_length_mins": 30,
         "genres": genres, "expected_attendance": attendance, "support_fee": fee, "travel_contribution": travel,
         "requirements": ["Bring your own guitars and pedals", "Soundcheck at 17:30"], "application_deadline": day(deadline),
         "applicant_count": applicants, "is_urgent": urgent, "status": "open", "artist_size_fit": ["emerging", "developing"], "description": desc,
         "rescheduled_at": NSNull(), "posted_at": stamp(-6), "venues": v]
    }
    static var slots: [[String: Any]] {
        let v = venues
        return [
            slot("s-garden", "Static Garden", v[0], offset: 12, deadline: 6, genres: ["Indie", "Alternative"], fee: 150, travel: 20, attendance: 300, applicants: 6,
                 desc: "A 30-minute opening set for Static Garden's winter headline night. Doors at 7pm; the room fills early, so we're after someone who can hold a crowd from the first song.", tile: tile(0.80, 1, 0.1, mark: "S")),
            slot("s-lanterns", "Paper Lanterns", v[1], offset: 20, deadline: 10, genres: ["Folk", "Indie"], fee: 120, travel: 25, attendance: 200, applicants: 3,
                 desc: "Quiet, seated show. Acoustic or stripped-back sets work best.", tile: tile(0.15, 0.55, 0.5, mark: "P")),
            slot("s-tide", "Velvet Tide", v[2], offset: 6, deadline: 3, genres: ["Alternative", "Rock"], fee: 120, travel: 15, attendance: 170, urgent: false, applicants: 4,
                 desc: "A late slot opened up after a cancellation. We'd like to confirm quickly.", tile: tile(0.45, 0.2, 0.7, mark: "V")),
            slot("s-signals", "Night Signals", v[0], offset: 30, deadline: 18, genres: ["Indie", "Pop"], fee: 100, travel: 20, attendance: 280, applicants: 2,
                 desc: "Friday night at The Copper Room. Looking for an upbeat 30-minute opener.", tile: tile(0.9, 0.45, 0.2, mark: "N")),
        ]
    }

    static func track(_ id: String, _ title: String, _ dur: String, _ n: Int) -> [String: Any] {
        ["id": id, "title": title, "duration": dur, "cover_image_url": NSNull(), "url": NSNull(), "sort_order": n]
    }
    static func show(_ id: String, _ kind: String, _ h: String, _ v: String, _ city: String, _ date: String) -> [String: Any] {
        ["id": id, "kind": kind, "headliner": h, "venue": v, "city": city, "date": date]
    }
    static func artist(_ id: String, _ handle: String, _ name: String, _ loc: String, _ genres: [String], _ size: String, listeners: Int, bio: String,
                       t: String?, verified: Bool = false, tracks: [[String: Any]] = [], shows: [[String: Any]] = []) -> [String: Any] {
        ["id": id, "handle": handle, "name": name, "image_url": t as Any, "banner_image_url": NSNull(), "location": loc, "location_country": "England",
         "location_region": loc == "Manchester" ? "Greater Manchester" : "Bristol", "genres": genres, "spotify_url": "", "instagram_url": "",
         "tiktok_url": "", "soundcloud_url": NSNull(), "bandcamp_url": NSNull(), "youtube_url": NSNull(), "monthly_listeners": listeners, "bio": bio,
         "availability": "available", "travel_radius_miles": 100, "verification": verified ? "verified" : "unverified", "is_founder": false, "email_verified": true,
         "artist_size": size, "last_minute_alerts": true, "member_since": stamp(-90), "artist_tracks": tracks, "artist_shows": shows]
    }
    static var me: [String: Any] {
        artist(meArtist, "juniper-hale", "Juniper Hale", "Manchester", ["Indie", "Folk"], "emerging", listeners: 4200,
               bio: "Songwriter and three-piece band from Manchester. Warm guitars, big choruses, and sets built to open a night.",
               t: tile(0.8, 1, 0.1, mark: "J"), tracks: [track("t1", "Slow Light", "3:42", 0), track("t2", "Paper Hearts", "3:18", 1), track("t3", "Northern Line", "4:05", 2)],
               shows: [show("sh1", "past", "Glass Harbour", "The Basement", "Leeds", day(-40)), show("sh2", "past", "Low Orbit", "Union Hall", "Sheffield", day(-75))])
    }
    static var applicantArtists: [[String: Any]] {
        [artist(applicants[0], "river-and-vale", "River & Vale", "Manchester", ["Indie", "Alternative"], "developing", listeners: 9800,
                bio: "Four-piece indie band. Tight, loud and fast to load in.", t: tile(0.15, 0.55, 0.5, mark: "R"), verified: true,
                tracks: [track("ta1", "Signal Fire", "3:30", 0)], shows: []),
         artist(applicants[1], "ada-moon", "Ada Moon", "Salford", ["Indie", "Pop"], "emerging", listeners: 2100,
                bio: "Solo artist with a loop pedal and a lot of songs.", t: tile(0.9, 0.45, 0.2, mark: "A"), tracks: [track("tb1", "Fast Forward", "2:58", 0)], shows: []),
         artist(applicants[2], "the-late-trains", "The Late Trains", "Liverpool", ["Alternative", "Rock"], "developing", listeners: 5400,
                bio: "Loud guitars, short songs.", t: tile(0.45, 0.2, 0.7, mark: "L"), tracks: [track("tc1", "Platform 9", "3:12", 0)], shows: [])]
    }

    static func application(_ id: String, slot: [String: Any]?, artist: [String: Any]?, status: String, msg: String, daysAgo: Int) -> [String: Any] {
        ["id": id, "slot_id": (slot?["id"] as Any), "artist_id": (artist?["id"] ?? meArtist), "status": status, "featured_track_id": ((artist?["artist_tracks"] as? [[String: Any]])?.first?["id"] ?? "t1"),
         "message": msg, "submitted_at": stamp(-daysAgo), "status_changed_at": stamp(-max(daysAgo - 1, 0)), "viewed_at": (status == "submitted" ? NSNull() : stamp(-max(daysAgo - 1, 0))) as Any,
         "closed_reason": NSNull(), "slots": slot as Any, "artists": artist as Any]
    }
    static var applications: [[String: Any]] {
        let s = slots
        if persona == .artist {
            return [application("ap-tide", slot: s[2], artist: nil, status: "offered", msg: "Happy to step in at short notice.", daysAgo: 3),
                    application("ap-garden", slot: s[0], artist: nil, status: "confirmed", msg: "Big fans of Static Garden. We'd love to open.", daysAgo: 9),
                    application("ap-lanterns", slot: s[1], artist: nil, status: "submitted", msg: "A stripped-back acoustic set would suit this room.", daysAgo: 1)]
        }
        let a = applicantArtists
        return [application("ap-1", slot: s[0], artist: a[0], status: "shortlisted", msg: "We've played this room twice and sold out both times.", daysAgo: 4),
                application("ap-2", slot: s[0], artist: a[1], status: "submitted", msg: "Solo set, 30 minutes, very quick changeover.", daysAgo: 2),
                application("ap-3", slot: s[0], artist: a[2], status: "viewed", msg: "We can be there for a 5:30 soundcheck.", daysAgo: 3)]
    }

    static func booking(_ id: String, app: String, slot: [String: Any], status: String, fee: Int, travel: Int, message: String?) -> [String: Any] {
        let v = slot["venues"] as! [String: Any]
        return ["id": id, "application_id": app, "slot_id": slot["id"]!, "artist_id": meArtist, "promoter_id": persona == .promoter ? mePromoter : otherPromoter,
                "status": status, "artist_name": "Juniper Hale", "promoter_company": "Night Owl Presents", "headliner": slot["headliner"]!, "venue_name": v["name"]!,
                "venue_address": v["address"]!, "venue_city": v["city"]!, "event_date": slot["date"]!, "doors_time": "19:00:00", "set_time": "20:00:00", "set_length_mins": 30,
                "requirements": slot["requirements"]!, "fee_pence": fee, "travel_pence": travel, "offer_message": message as Any, "offered_at": stamp(-1),
                "offer_expires_at": stamp(6), "confirmed_at": status == "confirmed" ? stamp(-5) as Any : NSNull(), "cancelled_at": NSNull(), "cancel_reason": NSNull(), "decline_reason": NSNull()]
    }
    static var bookings: [[String: Any]] {
        let s = slots
        return [booking("b-tide", app: "ap-tide", slot: s[2], status: "offered", fee: 12_000, travel: 1_500, message: "Thanks for stepping in. Doors are at 7 and you're on at 8."),
                booking("b-garden", app: "ap-garden", slot: s[0], status: "confirmed", fee: 15_000, travel: 0, message: nil)]
    }

    static func promoterRow(_ id: String, company: String) -> [String: Any] {
        ["id": id, "name": "Sam Rowe", "company": company, "avatar_url": tile(0.8, 1, 0.1, mark: "N") as Any, "location": "Manchester", "location_country": "England",
         "location_region": "Greater Manchester", "verification": "verified", "email_verified": true, "shows_posted": 8]
    }

    static var threads: [[String: Any]] {
        let a = applicantArtists[0]
        return [["id": "th1", "application_id": persona == .artist ? "ap-garden" : "ap-1", "context": persona == .artist ? "application:ap-garden" : "application:ap-1",
                 "artist_last_read_at": stamp(-2), "promoter_last_read_at": stamp(-2), "last_message_at": stamp(0, hour: 9), "created_at": stamp(-5),
                 "artists": persona == .artist ? ["id": meArtist, "name": "Juniper Hale", "image_url": me["image_url"] as Any] : ["id": a["id"]!, "name": a["name"]!, "image_url": a["image_url"] as Any],
                 "promoters": ["id": persona == .promoter ? mePromoter : otherPromoter, "company": "Night Owl Presents", "avatar_url": promoterRow("x", company: "x")["avatar_url"] as Any]]]
    }
    static var messages: [[String: Any]] {
        let artistId = persona == .artist ? meArtist : applicants[0]
        let promoterId = persona == .promoter ? mePromoter : otherPromoter
        return [["id": "m1", "thread_id": "th1", "sender_id": promoterId, "text": "Hi, thanks for applying. Can you do a 30-minute set with a 5:30 soundcheck?", "created_at": stamp(-1, hour: 11)],
                ["id": "m2", "thread_id": "th1", "sender_id": artistId, "text": "Yes, no problem. We'll bring our own backline.", "created_at": stamp(-1, hour: 12)],
                ["id": "m3", "thread_id": "th1", "sender_id": promoterId, "text": "Perfect. I'll send the offer over shortly.", "created_at": stamp(0, hour: 9)]]
    }
    static var notifications: [[String: Any]] {
        [["id": "n1", "type": "offer", "text": "Night Owl Presents sent you an offer for Velvet Tide.", "href": "/application/ap-tide", "read": false, "created_at": stamp(-1)],
         ["id": "n2", "type": "message", "text": "New message from Night Owl Presents.", "href": "/messages?thread=th1", "read": false, "created_at": stamp(0, hour: 9)]]
    }
    static var reviews: [[String: Any]] {
        let who = persona == .artist ? otherPromoter : meArtist
        return [["id": "r1", "booking_id": "b-old1", "reviewer_id": "x1", "reviewee_id": who, "reviewer_name": "Alex P.", "rating": 5, "comment": "Clear communication, paid on the night as agreed.", "created_at": stamp(-30)],
                ["id": "r2", "booking_id": "b-old2", "reviewer_id": "x2", "reviewee_id": who, "reviewer_name": "Dee R.", "rating": 4, "comment": "Easy to work with and on time.", "created_at": stamp(-60)]]
    }
    static var savedSearches: [[String: Any]] {
        [["id": "ss1", "artist_id": meArtist, "label": "Indie within 50 miles", "genres": ["Indie"], "max_miles": 50, "created_at": stamp(-14)],
         ["id": "ss2", "artist_id": meArtist, "label": "Folk, anywhere in England", "genres": ["Folk"], "max_miles": NSNull(), "created_at": stamp(-30)]]
    }

    // MARK: Answering requests

    static func rows(forTable table: String, select: String) -> [[String: Any]] {
        switch table {
        case "profiles":
            let isA = persona == .artist
            return [["id": isA ? meArtist : mePromoter, "role": isA ? "artist" : "promoter", "email": "demo@example.test", "has_onboarded": true, "username": isA ? "juniper" : "nightowl",
                     "suspended_at": NSNull(), "suspension_reason": NSNull(), "admin_role": NSNull(), "notify_availability_requests": true]]
        case "artists": return persona == .artist ? [me] + applicantArtists : applicantArtists
        case "promoters": return [promoterRow(persona == .promoter ? mePromoter : otherPromoter, company: "Night Owl Presents")]
        case "venues": return venues
        case "slots": return slots
        case "applications": return applications
        case "bookings": return bookings
        case "notifications": return notifications
        case "saved_slots": return persona == .artist ? [["slot_id": "s-tide"], ["slot_id": "s-signals"]] : []
        case "artist_locations": return persona == .artist ? [["lat": 53.48, "lon": -2.24]] : []
        case "message_threads": return threads
        case "messages": return messages.sorted { ($0["created_at"] as! String) > ($1["created_at"] as! String) }
        case "reviews": return reviews
        case "saved_searches": return savedSearches
        case "artist_tracks": return (me["artist_tracks"] as? [[String: Any]]) ?? []
        default: return []
        }
    }

    static func rpc(_ name: String, body: Data? = nil) -> Any {
        switch name {
        case "my_account_status":
            return [["role": persona == .artist ? "artist" : "promoter", "has_onboarded": true, "suspended": false, "suspension_reason": NSNull(), "admin_role": NSNull()]]
        case "search_slots":
            let s = slots
            return s.enumerated().map { ["id": $1["id"]!, "total_count": s.count, "distance_miles": [4.0, 118.0, 62.0, 3.0][$0]] as [String: Any] }
        case "search_artists":
            let a = applicantArtists
            return a.map { ["id": $0["id"]!, "total_count": a.count, "distance_miles": 5] as [String: Any] }
        case "terms_preview":
            let wanted = (body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })?["p_slot_id"] as? String
            let all = slots
            let i = all.firstIndex { ($0["id"] as? String) == wanted } ?? 0
            let miles = [4, 118, 62, 3][i]
            return [["fee_pence": (all[i]["support_fee"] as! Int) * 100, "travel_pence": (all[i]["travel_contribution"] as! Int) * 100, "long_journey": miles > 100,
                     "distance_miles": miles, "basis": "straight_line", "minimum_applies": false]]
        case "refresh_expired_offers": return 0
        case "team_overview", "my_team_codes": return [Any]()
        default: return [Any]()
        }
    }

    /// Turns Swift optionals (which JSONSerialization can't handle) into plain values or null.
    static func clean(_ v: Any) -> Any {
        let m = Mirror(reflecting: v)
        if m.displayStyle == .optional { return m.children.first.map { clean($0.value) } ?? NSNull() }
        if let d = v as? [String: Any] { return d.mapValues { clean($0) } }
        if let a = v as? [Any] { return a.map { clean($0) } }
        return v
    }

    static func respond(to url: URL, method: String, body: Data? = nil) -> (Int, Data, [String: String]) {
        let path = url.path
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func json(_ o: Any) -> Data { (try? JSONSerialization.data(withJSONObject: clean(o), options: [.fragmentsAllowed])) ?? Data("[]".utf8) }
        let h = ["Content-Type": "application/json"]
        if path.hasPrefix("/rest/v1/rpc/") { return (200, json(rpc(String(path.dropFirst("/rest/v1/rpc/".count)), body: body)), h) }
        guard path.hasPrefix("/rest/v1/") else { return (404, json(["message": "not found"]), h) }
        if method != "GET" { return (200, json([Any]()), h) }
        let table = String(path.dropFirst("/rest/v1/".count))
        var out = rows(forTable: table, select: items.first { $0.name == "select" }?.value ?? "")
        for item in items where !["select", "order", "limit", "offset"].contains(item.name) {
            guard let v = item.value else { continue }
            if v.hasPrefix("eq.") {
                let want = String(v.dropFirst(3))
                out = out.filter { row in row[item.name] == nil || String(describing: row[item.name]!) == want }
            } else if v.hasPrefix("in.(") {
                let list = v.dropFirst(4).dropLast().split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
                out = out.filter { row in row[item.name] == nil || list.contains(String(describing: row[item.name]!)) }
            }
        }
        if let l = items.first(where: { $0.name == "limit" })?.value.flatMap(Int.init) { out = Array(out.prefix(l)) }
        return (200, json(out), h.merging(["Content-Range": "0-\(max(out.count - 1, 0))/\(out.count)"]) { a, _ in a })
    }
}

final class DemoURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        var body = request.httpBody
        if body == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var data = Data(); var buf = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable { let n = stream.read(&buf, maxLength: buf.count); if n <= 0 { break }; data.append(buf, count: n) }
            body = data
        }
        let (status, data, headers) = DemoServer.respond(to: url, method: request.httpMethod ?? "GET", body: body)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
#endif
