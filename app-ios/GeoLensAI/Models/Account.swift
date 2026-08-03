import Foundation

struct AccountIdentity: Codable, Equatable {
    let userID: UUID
    let appleSubject: String?
    let email: String
    let displayName: String
    let sessionToken: String
}

struct BackendUserDTO: Codable, Equatable {
    let id: UUID
    let authProvider: String?
    let authSubject: String?
    let email: String
    let name: String
    let isInternalTester: Bool
    let sessionToken: String

    var identity: AccountIdentity {
        AccountIdentity(
            userID: id,
            appleSubject: authProvider == "apple" ? authSubject : nil,
            email: email,
            displayName: name,
            sessionToken: sessionToken
        )
    }
}

struct AppConfigDTO: Codable, Equatable {
    let billingEnabled: Bool
    let environment: String
}

struct AppleAuthRequestDTO: Encodable {
    let subject: String
    let email: String?
    let name: String?
    let identityToken: String?
}

struct UsageSummaryDTO: Codable, Equatable {
    let planCode: String
    let planName: String
    let monthlyAIQuota: Int
    let currentMonthUsage: Int
    let remainingQuota: Int
    let periodStart: Date
    let unlimitedAccess: Bool
    let billingEnabled: Bool
    let isInternalTester: Bool

    var isQuotaExhausted: Bool {
        !unlimitedAccess && remainingQuota <= 0
    }

    var displayPlanName: String {
        unlimitedAccess ? "Pro" : planName
    }
}

struct SubscriptionTransactionDTO: Encodable {
    let productID: String
    let transactionID: String
    let originalTransactionID: String
    let signedTransactionInfo: String
}

struct SubscriptionStateDTO: Codable, Equatable {
    let planCode: String
    let planName: String
    let status: String
    let productID: String?
    let transactionID: String?
    let originalTransactionID: String?
    let purchaseDate: Date?
    let expiresAt: Date?
    let autoRenew: Bool
    let billingEnabled: Bool
    let testingMode: Bool
    let isInternalTester: Bool

    var displayPlanName: String {
        isInternalTester || testingMode ? "Pro" : planName
    }

    var displayStatus: String {
        if testingMode {
            return "Testing Mode"
        }
        return status.capitalized
    }
}

enum AccountError: Error, Equatable {
    case signInUnavailable
    case missingAppleSubject
    case invalidIdentityToken
    case quotaExceeded(UsageSummaryDTO)
}
