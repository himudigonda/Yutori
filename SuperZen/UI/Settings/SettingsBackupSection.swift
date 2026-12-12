import SwiftUI
import UniformTypeIdentifiers

struct SettingsBackupDocument: FileDocument {
  static let readableContentTypes: [UTType] = [.json]
  var data: Data

  init(data: Data = Data()) {
    self.data = data
  }

  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
    self.data = data
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}

struct SettingsBackupSection: View {
  @State private var document = SettingsBackupDocument()
  @State private var isExporting = false
  @State private var isImporting = false
  @State private var failure: String?
  @State private var loadedCount: Int?

  var body: some View {
    CardSection("Backup") {
      SettingRow(
        String(localized: "Settings file", comment: "Advanced settings row title for backup"),
        subtitle: subtitle
      ) {
        HStack(spacing: ZenSpacing.xs) {
          PillButton(String(localized: "Save...", comment: "Settings backup export button"), action: prepareExport)
            .fileExporter(
              isPresented: $isExporting, document: document, contentType: .json,
              defaultFilename: "SuperZen Settings", onCompletion: finishExport)
          PillButton(String(localized: "Load...", comment: "Settings backup import button")) { isImporting = true }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: finishImport)
        }
      }
      if let failure { ValidationNote(failure) }
    }
  }

  private var subtitle: String {
    if let loadedCount {
      return String(localized: "Loaded \(loadedCount) settings.", comment: "Settings backup import result, count")
    }
    return String(
      localized: "Save your settings to a file, or load them on another Mac. Your history is not included.",
      comment: "Advanced settings row subtitle for backup")
  }

  private func prepareExport() {
    loadedCount = nil
    do {
      document = SettingsBackupDocument(data: try SettingsBackup.export(from: .standard))
      failure = nil
      isExporting = true
    } catch {
      failure = Self.saveFailure
    }
  }

  private func finishExport(_ result: Result<URL, Error>) {
    guard case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled else { return }
    failure = Self.saveFailure
  }

  private func finishImport(_ result: Result<URL, Error>) {
    switch result {
    case .failure(let error):
      if (error as? CocoaError)?.code != .userCancelled { failure = Self.message(for: error) }
    case .success(let url):
      let hasScope = url.startAccessingSecurityScopedResource()
      defer { if hasScope { url.stopAccessingSecurityScopedResource() } }
      do {
        loadedCount = try SettingsBackup.restore(try Data(contentsOf: url), into: .standard)
        failure = nil
      } catch {
        loadedCount = nil
        failure = Self.message(for: error)
      }
    }
  }

  private static var saveFailure: String {
    String(localized: "The settings file could not be saved.", comment: "Settings backup export failure")
  }

  static func message(for error: Error) -> String {
    switch error as? SettingsBackup.Failure {
    case .newerVersion:
      return String(
        localized: "This file was saved by a newer SuperZen. Update first, then load it.",
        comment: "Settings backup import failure: newer version")
    case .notABackup:
      return String(
        localized: "This is not a SuperZen settings file. Nothing was changed.",
        comment: "Settings backup import failure: wrong file")
    case nil:
      return String(localized: "The file could not be read. Nothing was changed.", comment: "Settings import failure")
    }
  }
}
