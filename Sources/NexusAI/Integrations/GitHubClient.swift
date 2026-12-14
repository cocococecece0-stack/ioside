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

struct GitHubWorkflowRun: Codable, Identifiable, Hashable {
    let id: Int64
    let name: String?
    let status: String?
    let conclusion: String?
    let headBranch: String?
    let htmlURL: String?
    let createdAt: String?
    enum CodingKeys: String, CodingKey {
        case id, name, status, conclusion
        case headBranch = "head_branch"
        case htmlURL = "html_url"
        case createdAt = "created_at"
    }
}

struct GitHubRunsResponse: Decodable {
    let workflowRuns: [GitHubWorkflowRun]
    enum CodingKeys: String, CodingKey { case workflowRuns = "workflow_runs" }
}

struct GitHubJob: Codable, Identifiable, Hashable {
    let id: Int64
    let name: String
    let status: String?
    let conclusion: String?
}

struct GitHubJobsResponse: Decodable {
    let jobs: [GitHubJob]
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


    // MARK: - Repositories, push, Actions

    func createRepository(name: String, description: String, isPrivate: Bool) async throws -> GitHubRepo {
        guard token != nil else { throw GitHubError.http(401) }
        var request = apiRequest("https://api.github.com/user/repos")
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "name": name, "description": description, "private": isPrivate, "auto_init": true
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(GitHubRepo.self, from: data)
    }

    /// Pushes text files through the Contents API (creates or updates each file
    /// on the branch). Returns how many files were pushed.
    @discardableResult
    func pushTextFiles(repo: String, branch: String, files: [(path: String, content: String)],
                       message: String) async throws -> Int {
        guard token != nil else { throw GitHubError.http(401) }
        var pushed = 0
        for file in files.prefix(60) {
            let encodedPath = file.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? file.path
            var existingSHA: String?
            var getRequest = apiRequest("https://api.github.com/repos/\(repo)/contents/\(encodedPath)?ref=\(branch)")
            getRequest.httpMethod = "GET"
            if let (data, response) = try? await URLSession.shared.data(for: getRequest),
               let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                existingSHA = object["sha"] as? String
            }
            var body: [String: Any] = [
                "message": message,
                "content": Data(file.content.utf8).base64EncodedString(),
                "branch": branch
            ]
            if let existingSHA { body["sha"] = existingSHA }
            var request = apiRequest("https://api.github.com/repos/\(repo)/contents/\(encodedPath)")
            request.httpMethod = "PUT"
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (_, response) = try await URLSession.shared.data(for: request)
            try check(response)
            pushed += 1
        }
        return pushed
    }

    func dispatchWorkflow(repo: String, workflowFile: String, ref: String) async throws {
        guard token != nil else { throw GitHubError.http(401) }
        var request = apiRequest("https://api.github.com/repos/\(repo)/actions/workflows/\(workflowFile)/dispatches")
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: ["ref": ref])
        let (_, response) = try await URLSession.shared.data(for: request)
        // GitHub answers 204 No Content on success.
        guard let http = response as? HTTPURLResponse else { throw GitHubError.http(-1) }
        guard http.statusCode == 204 || (200...299).contains(http.statusCode) else {
            throw GitHubError.http(http.statusCode)
        }
    }

    func workflowRuns(repo: String, limit: Int = 10) async throws -> [GitHubWorkflowRun] {
        guard token != nil else { throw GitHubError.http(401) }
        let request = apiRequest("https://api.github.com/repos/\(repo)/actions/runs?per_page=\(limit)")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(GitHubRunsResponse.self, from: data).workflowRuns
    }

    func jobs(runID: Int64, repo: String) async throws -> [GitHubJob] {
        guard token != nil else { throw GitHubError.http(401) }
        let request = apiRequest("https://api.github.com/repos/\(repo)/actions/runs/\(runID)/jobs?per_page=20")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode(GitHubJobsResponse.self, from: data).jobs
    }

    /// Plain-text log of a single Actions job (the endpoint returns text, not zip).
    func jobLog(jobID: Int64, repo: String) async throws -> String {
        guard let token else { throw GitHubError.http(401) }
        var request = apiRequest("https://api.github.com/repos/\(repo)/actions/jobs/\(jobID)/logs")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        let text = String(data: data, encoding: .utf8) ?? ""
        return text.count > 20_000 ? String(text.suffix(20_000)) : text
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
