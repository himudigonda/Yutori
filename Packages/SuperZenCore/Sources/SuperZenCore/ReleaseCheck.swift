import Foundation

public struct ReleaseVersion: Comparable, Sendable {
  private let components: [Int]

  public init?(_ text: String) {
    let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
    let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
    let numbers = parts.compactMap { part in part.allSatisfy(\.isNumber) ? Int(part) : nil }
    guard !numbers.isEmpty, numbers.count == parts.count else { return nil }
    components = numbers
  }

  public static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
    for index in 0..<max(lhs.components.count, rhs.components.count) {
      let left = index < lhs.components.count ? lhs.components[index] : 0
      let right = index < rhs.components.count ? rhs.components[index] : 0
      if left != right { return left < right }
    }
    return false
  }

  public static func == (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
    !(lhs < rhs) && !(rhs < lhs)
  }
}

public struct AvailableRelease: Equatable, Sendable {
  public let version: String
  public let page: URL

  public let download: URL?

  public init(version: String, page: URL, download: URL? = nil) {
    self.version = version
    self.page = page
    self.download = download
  }
}

private struct ReleaseAsset: Decodable {
  let url: String

  enum CodingKeys: String, CodingKey {
    case url = "browser_download_url"
  }
}

private struct ReleasePayload: Decodable {
  let assets: [ReleaseAsset]?
  let tag: String
  let page: String
  let draft: Bool?
  let prerelease: Bool?

  enum CodingKeys: String, CodingKey {
    case tag = "tag_name"
    case page = "html_url"
    case draft
    case prerelease
    case assets
  }
}

public enum ReleaseFeed {
  public static let latest = "https://api.github.com/repos/himudigonda/SuperZen/releases/latest"
  public static let pagePrefix = "https://github.com/himudigonda/SuperZen/releases/"
  public static let downloadPrefix = pagePrefix + "download/"
  public static let maximumBytes = 256 * 1024

  public enum Failure: Error, Equatable {
    case unreadable
  }

  public static func newerRelease(in data: Data, than current: String) throws -> AvailableRelease? {
    guard
      data.count <= maximumBytes,
      let payload = try? JSONDecoder().decode(ReleasePayload.self, from: data),
      let latest = ReleaseVersion(payload.tag),
      let installed = ReleaseVersion(current),
      payload.page.hasPrefix(pagePrefix),
      let page = URL(string: payload.page)
    else { throw Failure.unreadable }
    guard payload.draft != true, payload.prerelease != true, installed < latest else { return nil }
    let version = payload.tag.hasPrefix("v") ? String(payload.tag.dropFirst()) : payload.tag
    let expected = "\(downloadPrefix)\(payload.tag)/SuperZen-\(version).dmg"
    let asset = payload.assets?.first { $0.url == expected }
    return AvailableRelease(version: version, page: page, download: asset.flatMap { URL(string: $0.url) })
  }
}
