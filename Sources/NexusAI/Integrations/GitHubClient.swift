import Foundation

struct GitHubDeviceCode: Decodable {
    let deviceCode: String
    let userCode: String
    let verificationUri: String
    let interval: Int?
    let expiresIn: Int?
    enum CodingKeys: String, CodingKey {
        case deviceCode = "device_code"
        case userCode = "user_code"
        case verificationUri = "verification_uri"
        case interval
        case expiresIn = "expires_in"
    }
}

struct GitHubRepo: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let fullName: String
    let privateRepo: Bool
    let htmlURL: String
    enum CodingKeys: String, CodingKey {
        case id, name
        case fullName = "full_name"
        case privateRepo = "private"
        case htmlURL = "html_url"
    }
}

struct GitHubIssue: Codable, Identifiable, Hashable {
    let number: Int
    let title: String
    let state: String
    var id: Int { number }
}

enum GitHubError: LocalizedError {
    case missingClientID, pending, expired, http(Int)
    var errorDescription: String? {
        switch self {
        case .missingClientID: "Укажите Client ID OAuth-приложения GitHub в настройках."
        case .pending: "Ожидаем подтверждения в браузере…"
        case .expired: "Время подтверждения истекло. Начните заново."
        case .http(let code): "GitHub вернул HTTP \(code)."
        }
    }
}

struct GitHubClient: Sendable {
    let clientID: String
    let token: String?

    func requestDeviceCode() async throws -> GitHubDeviceCode {
        guard !clientID.isEmpty else { throw GitHubError.missingClientID }
        var request = URLRequest(url: URL(string: "https://github.com/login/device/code")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "client_id=\(clientID)&scope=repo%20read:user".data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(GitHubDeviceCode.self, from: data)
    }

    func exchangeDeviceCode(_ code: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://github.com/login/oauth/access_token")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "client_id=\(clientID)&device_code=\(code)&grant_type=urn:ietf:params:oauth:grant-type:device_code".data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        if let access = object["access_token"] as? String { return access }
        if let error = object["error"] as? String {
            if error == "authorization_pending" { throw GitHubError.pending }
            if error == "expired_token" { throw GitHubError.expired }
        }
        throw GitHubError.http(-1)
    }

    func repositories() async throws -> [GitHubRepo] {
        guard let token else { throw GitHubError.http(401) }
        let request = apiRequest("https://api.github.com/user/repos?per_page=50&sort=updated")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode([GitHubRepo].self, from: data)
    }

    func issues(repo: String) async throws -> [GitHubIssue] {
        guard let token else { throw GitHubError.http(401) }
        let request = apiRequest("https://api.github.com/repos/\(repo)/issues?state=open&per_page=30")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode([GitHubIssue].self, from: data)
    }

    func createIssue(repo: String, title: String, body: String) async throws -> GitHubIssue {
        guard let token else { throw GitHubError.http(401) }
        var request = apiRequest("https://api.github.com/repos/\(repo)/issues")
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: ["title": title, "body": body])
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(GitHubIssue.self, from: data)
    }

    private func apiRequest(_ url: String) -> URLRequest {
        var request = URLRequest(url: URL(string: url)!, timeoutInterval: 30)
        request.setValue("Bearer \(token ?? "")", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("NEXUS-AI", forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        return request
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw GitHubError.http(-1) }
        guard (200..<300).contains(http.statusCode) else { throw GitHubError.http(http.statusCode) }
    }
}
