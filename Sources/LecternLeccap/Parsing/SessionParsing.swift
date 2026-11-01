import Foundation

/// Whether a response shows the session has expired: an Okta final host or an Okta sign-in body.
public func isSessionExpired(responseBody: String, finalURL: URL?) -> Bool {
    if finalURL?.host?.lowercased().contains("okta") == true {
        return true
    }
    return responseBody.range(
        of: #"https?://[^/\s"'<>]*okta"#,
        options: [.regularExpression, .caseInsensitive]
    ) != nil
}
