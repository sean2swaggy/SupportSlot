import Foundation

/// The in-app purchases sold by Support Slot. These ids must match App Store Connect.
enum ProductID {
    static let teamMonthly = "com.supportslot.app.team.monthly"   // promoter, auto-renewing
    static let teamYearly = "com.supportslot.app.team.yearly"     // promoter, auto-renewing
    static let all = [teamMonthly, teamYearly]
    static let team = [teamMonthly, teamYearly]
}

/// Rules about purchases. Posting listings is free for every promoter, and artists never pay to
/// apply, be booked or be seen; the Team plan only adds the private promoter tools and teams.
enum PlanRules {
    /// Whether a purchase made with `token` counts for the signed-in account `user`.
    /// Purchases are tied to the account they were bought on.
    static func entitlementApplies(token: UUID?, user: UUID?) -> Bool {
        guard let token, let user else { return false }
        return token == user
    }

    /// Active when it hasn't been refunded/revoked and hasn't run out.
    static func isActive(revoked: Bool, expires: Date?, now: Date = Date()) -> Bool {
        if revoked { return false }
        if let expires, expires <= now { return false }
        return true
    }
}
