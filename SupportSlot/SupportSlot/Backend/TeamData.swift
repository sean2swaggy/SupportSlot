import Foundation

/// One line of "Build a team": an invitation or a member, as returned by `team_overview()`.
struct TeamRow: Decodable, Identifiable, Equatable {
    let id: ID
    let promoterId: ID          // the owner
    let memberId: ID
    let status: String          // "pending" or "active"
    let invitedAt: Date
    let ownerName: String
    let memberName: String
    let memberEmail: String?    // only the owner is sent this

    var isActive: Bool { status == "active" }
}

extension Database {
    func teamOverview() async throws -> [TeamRow] { try await rpc("team_overview") }

    @discardableResult
    func inviteTeamMember(email: String) async throws -> ID {
        try await rpc("invite_team_member", ["p_email": .string(email)])
    }

    func respondTeamInvite(promoterId: ID, accept: Bool) async throws {
        try await rpcVoid("respond_team_invite", ["p_promoter_id": .string(promoterId), "p_accept": .bool(accept)])
    }

    func removeTeamMember(promoterId: ID, memberId: ID) async throws {
        try await rpcVoid("remove_team_member", ["p_promoter_id": .string(promoterId), "p_member_id": .string(memberId)])
    }
}

/// A single-use code an owner has made so a friend can join their team. The code itself is only
/// shown once, when it is made; this row says what has happened to it since.
struct TeamCode: Decodable, Identifiable, Equatable {
    let id: ID
    let createdAt: Date
    let expiresAt: Date
    let status: String          // "active", "used", "expired" or "revoked"
    let usedByName: String?

    var isActive: Bool { status == "active" }
}

struct JoinedTeam: Decodable, Equatable { let ownerName: String }

extension Database {
    /// Makes a code that works once and expires after 7 days. The only time it can be read.
    func createTeamInviteCode() async throws -> String { try await rpc("create_team_invite_code") }

    func joinTeam(code: String) async throws -> JoinedTeam { try await rpc("join_team_with_code", ["p_code": .string(code)]) }

    func revokeTeamInviteCode(id: ID) async throws { try await rpcVoid("revoke_team_invite_code", ["p_id": .string(id)]) }

    func teamInviteCodes() async throws -> [TeamCode] { try await rpc("my_team_codes") }
}

/// How a team code is typed and shown: 8 letters and numbers, shown as `ABCD-EFGH`.
enum TeamCodeFormat {
    static let length = 8

    /// Upper case, letters and numbers only: `" abcd-efgh "` becomes `"ABCDEFGH"`.
    static func normalize(_ raw: String) -> String {
        String(raw.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) })
    }

    static func isComplete(_ raw: String) -> Bool { normalize(raw).count == length }

    static func display(_ raw: String) -> String {
        let c = normalize(raw)
        guard c.count == length else { return c }
        return "\(c.prefix(4))-\(c.suffix(4))"
    }
}

/// Plain rules about teams, kept apart so they can be tested.
enum TeamRules {
    static let maxPeople = 5

    /// Whether this person may post and reopen listings without their own Team plan:
    /// the owner of the team they belong to has it.
    static func skipsListingLimit(isTeamMember: Bool) -> Bool { isTeamMember }
}
