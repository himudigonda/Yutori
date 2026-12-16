import Foundation
import Testing

@testable import SuperZenCore

struct ReleaseCheckTests {
  private func payload(
    tag: String, page: String = ReleaseFeed.pagePrefix + "tag/v9", draft: Bool = false, prerelease: Bool = false
  ) throws -> Data {
    try JSONSerialization.data(withJSONObject: [
      "tag_name": tag, "html_url": page, "draft": draft, "prerelease": prerelease,
    ])
  }

  @Test(arguments: [
    ("0.1.0", "0.1.1"), ("0.1.9", "0.1.10"), ("0.9", "1.0"), ("1.0.0", "1.0.0.1"), ("v1.2.3", "2"),
  ])
  func versionsOrderNumericallyNotAlphabetically(_ older: String, _ newer: String) throws {
    #expect(try #require(ReleaseVersion(older)) < (try #require(ReleaseVersion(newer))))
  }

  @Test func missingComponentsCountAsZero() throws {
    #expect(ReleaseVersion("1.2") == ReleaseVersion("v1.2.0"))
  }

  @Test(arguments: ["", "v", "1..2", "1.2-beta", "latest", "1.-2", "1. 2"])
  func nonNumericVersionsAreRejected(_ text: String) {
    #expect(ReleaseVersion(text) == nil)
  }

  @Test func aNewerReleaseIsReportedWithItsPage() throws {
    let release = try ReleaseFeed.newerRelease(in: payload(tag: "v0.2.0"), than: "0.1.1")
    #expect(release?.version == "0.2.0")
    #expect(release?.page.absoluteString == ReleaseFeed.pagePrefix + "tag/v9")
  }

  @Test(arguments: ["v0.1.1", "v0.1.0"])
  func theInstalledOrAnOlderReleaseIsNotAnUpdate(_ tag: String) throws {
    #expect(try ReleaseFeed.newerRelease(in: payload(tag: tag), than: "0.1.1") == nil)
  }

  @Test func draftsAndPrereleasesAreIgnored() throws {
    #expect(try ReleaseFeed.newerRelease(in: payload(tag: "v9.0.0", draft: true), than: "0.1.1") == nil)
    #expect(try ReleaseFeed.newerRelease(in: payload(tag: "v9.0.0", prerelease: true), than: "0.1.1") == nil)
  }

  @Test(arguments: [
    "https://evil.example/releases/tag/v9",
    "http://github.com/himudigonda/SuperZen/releases/tag/v9",
    "https://github.com/someone-else/SuperZen/releases/tag/v9",
    "file:///Applications",
  ])
  func aPageOutsideTheReleaseListIsRefused(_ page: String) throws {
    let data = try payload(tag: "v9.0.0", page: page)
    #expect(throws: ReleaseFeed.Failure.unreadable) { try ReleaseFeed.newerRelease(in: data, than: "0.1.1") }
  }

  @Test func onlyTheDiskImageNamedForTheReleaseInThisRepositoryIsOffered() throws {
    let expected = ReleaseFeed.downloadPrefix + "v0.2.0/SuperZen-0.2.0.dmg"
    func download(_ url: String) throws -> String? {
      let data = try JSONSerialization.data(withJSONObject: [
        "tag_name": "v0.2.0", "html_url": ReleaseFeed.pagePrefix + "tag/v0.2.0",
        "assets": [["browser_download_url": url]],
      ])
      return try ReleaseFeed.newerRelease(in: data, than: "0.1.1")?.download?.absoluteString
    }
    #expect(try download(expected) == expected)
    #expect(try download("https://example.com/SuperZen-0.2.0.dmg") == nil)
  }

  @Test func unreadableOrOversizedAnswersFail() throws {
    #expect(throws: ReleaseFeed.Failure.unreadable) {
      try ReleaseFeed.newerRelease(in: Data("{\"message\":\"Not Found\"}".utf8), than: "0.1.1")
    }
    var oversized = try payload(tag: "v9.0.0")
    oversized.append(Data(repeating: 0x20, count: ReleaseFeed.maximumBytes))
    #expect(throws: ReleaseFeed.Failure.unreadable) {
      try ReleaseFeed.newerRelease(in: oversized, than: "0.1.1")
    }
  }
}
