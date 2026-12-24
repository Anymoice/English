import Foundation
import Observation
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct GitHubReleaseAssetDTO: Decodable, Sendable {
    let name: String
    let size: Int
    let browser_download_url: String
}

struct GitHubReleaseDTO: Decodable, Sendable {
    let tag_name: String
    let name: String?
    let body: String?
    let html_url: String
    let published_at: String?
    let prerelease: Bool?
    let assets: [GitHubReleaseAssetDTO]
}

enum UpdateCheckState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(latestTag: String, ipaURL: URL, sizeMB: String)
    case updateAvailable(latestTag: String, title: String, notes: String, ipaURL: URL, htmlURL: URL, sizeMB: String)
    case failed(message: String)
}

@MainActor
@Observable
final class GitHubUpdateChecker {
    var state: UpdateCheckState = .idle
    var lastCheckedText: String?
    var copiedLinkToast: Bool = false
    private var hasAutoChecked: Bool = false

    func autoCheckOnAppearIfNeeded() {
        guard !hasAutoChecked else { return }
        hasAutoChecked = true
        Task {
            await checkForUpdates()
        }
    }

    func checkForUpdates() async {
        state = .checking
        let apiURL = URL(string: "https://api.github.com/repos/\(AppVersion.repoSlug)/releases?per_page=5")!
        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("EnglishApp/\(AppVersion.current)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                state = .failed(message: "GitHub 接口暂时繁忙，可直接点击下方打开 Releases 页面")
                return
            }

            let releases = try JSONDecoder().decode([GitHubReleaseDTO].self, from: data)
            guard let latest = releases.first(where: { !($0.prerelease ?? false) }) ?? releases.first else {
                state = .upToDate(
                    latestTag: "v\(AppVersion.current)",
                    ipaURL: AppVersion.latestDirectIPAURL,
                    sizeMB: "4.3 MB"
                )
                return
            }

            let ipaAsset = latest.assets.first(where: { $0.name.lowercased().hasSuffix(".ipa") })
            let downloadURL = ipaAsset.flatMap { URL(string: $0.browser_download_url) } ?? AppVersion.latestDirectIPAURL
            let htmlURL = URL(string: latest.html_url) ?? AppVersion.releasesPageURL
            let sizeMB: String
            if let bytes = ipaAsset?.size, bytes > 0 {
                sizeMB = String(format: "%.2f MB", Double(bytes) / 1_048_576.0)
            } else {
                sizeMB = "IPA 安装包"
            }

            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            lastCheckedText = "刚检查于 \(formatter.string(from: .now))"

            if Self.isRemoteNewer(remoteTag: latest.tag_name, localVersion: AppVersion.current) {
                let cleanNotes = (latest.body ?? "包含最新功能优化与词库题库更新。")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                state = .updateAvailable(
                    latestTag: latest.tag_name,
                    title: latest.name ?? "English \(latest.tag_name)",
                    notes: cleanNotes,
                    ipaURL: downloadURL,
                    htmlURL: htmlURL,
                    sizeMB: sizeMB
                )
            } else {
                state = .upToDate(
                    latestTag: latest.tag_name,
                    ipaURL: downloadURL,
                    sizeMB: sizeMB
                )
            }
        } catch {
            state = .failed(message: "网络连接受限，可点击下方按钮前往 GitHub 下载最新 IPA")
        }
    }

    func copyURLToClipboard(_ url: URL) {
        #if os(iOS)
        UIPasteboard.general.string = url.absoluteString
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        #endif
        copiedLinkToast = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copiedLinkToast = false
        }
    }

    static func parseSemVer(_ raw: String) -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "v", with: "")
        let core = trimmed.split(separator: "-").first.map(String.init) ?? trimmed
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }

    static func isRemoteNewer(remoteTag: String, localVersion: String) -> Bool {
        let r = parseSemVer(remoteTag)
        let l = parseSemVer(localVersion)
        let count = max(r.count, l.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }
}
