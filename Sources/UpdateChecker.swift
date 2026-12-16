import Cocoa

struct GitHubRelease {
    struct Asset {
        let name: String
        let downloadURL: URL
    }

    let tagName: String
    let htmlURL: URL
    let body: String
    let assets: [Asset]

    var version: String {
        tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
    }
}

enum UpdateCheckResult {
    case upToDate(current: String, latest: String)
    case updateAvailable(current: String, release: GitHubRelease)
}

enum UpdateCheckerError: LocalizedError {
    case notConfigured
    case noRelease
    case httpStatus(Int)
    case invalidResponse
    case network(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "未配置更新仓库（FPUpdateRepository）"
        case .noRelease:
            return "仓库还没有发布任何 Release"
        case .httpStatus(let code):
            return "GitHub API 返回 HTTP \(code)"
        case .invalidResponse:
            return "无法解析 GitHub 响应"
        case .network(let message):
            return "网络错误：\(message)"
        }
    }
}

enum UpdateChecker {
    static func currentVersion() -> String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.0.0"
    }

    static var repository: String? {
        guard let repo = Bundle.main.object(forInfoDictionaryKey: "FPUpdateRepository") as? String else {
            return nil
        }
        let trimmed = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("OWNER"), trimmed.contains("/") else { return nil }
        return trimmed
    }

    static func check(completion: @escaping (Result<UpdateCheckResult, Error>) -> Void) {
        guard let repo = repository else {
            DispatchQueue.main.async { completion(.failure(UpdateCheckerError.notConfigured)) }
            return
        }
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            DispatchQueue.main.async { completion(.failure(UpdateCheckerError.invalidResponse)) }
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("FinderPlus/\(currentVersion())", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { data, response, error in
            let result: Result<UpdateCheckResult, Error>

            if let error = error {
                result = .failure(UpdateCheckerError.network(error.localizedDescription))
            } else if let http = response as? HTTPURLResponse, http.statusCode == 404 {
                result = .failure(UpdateCheckerError.noRelease)
            } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                result = .failure(UpdateCheckerError.httpStatus(http.statusCode))
            } else if let data = data,
                      let payload = try? JSONDecoder().decode(ReleasePayload.self, from: data),
                      let htmlURL = URL(string: payload.html_url) {
                let release = GitHubRelease(
                    tagName: payload.tag_name,
                    htmlURL: htmlURL,
                    body: payload.body ?? "",
                    assets: payload.assets.compactMap { asset in
                        guard let url = URL(string: asset.browser_download_url) else { return nil }
                        return GitHubRelease.Asset(name: asset.name, downloadURL: url)
                    }
                )
                let current = currentVersion()
                if isVersion(release.version, newerThan: current) {
                    result = .success(.updateAvailable(current: current, release: release))
                } else {
                    result = .success(.upToDate(current: current, latest: release.version))
                }
            } else {
                result = .failure(UpdateCheckerError.invalidResponse)
            }

            DispatchQueue.main.async { completion(result) }
        }.resume()
    }

    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = numericComponents(candidate)
        let rhs = numericComponents(current)
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let a = index < lhs.count ? lhs[index] : 0
            let b = index < rhs.count ? rhs[index] : 0
            if a != b { return a > b }
        }
        return false
    }

    private static func numericComponents(_ version: String) -> [Int] {
        let cleaned = version.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        let core = cleaned.split(separator: "-").first.map(String.init) ?? cleaned
        return core.split(separator: ".").map { part in
            let digits = part.prefix { $0.isNumber }
            return Int(digits) ?? 0
        }
    }

    private struct ReleasePayload: Decodable {
        let tag_name: String
        let html_url: String
        let body: String?
        let assets: [AssetPayload]

        struct AssetPayload: Decodable {
            let name: String
            let browser_download_url: String
        }
    }
}
