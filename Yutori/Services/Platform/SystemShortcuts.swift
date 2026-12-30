import Foundation

nonisolated protocol ShortcutRunning: Sendable {
  func run(_ name: String) async throws
  func launch(_ name: String)
  func names() async throws -> [String]
}

nonisolated struct ShortcutFailure: Error, Equatable {
  let status: Int32
}

nonisolated struct ShortcutNameError: Error {}

nonisolated struct SystemShortcuts: ShortcutRunning {
  static let timeLimit: TimeInterval = 300
  static let forceQuitDelay: TimeInterval = 3

  var tool = URL(fileURLWithPath: "/usr/bin/shortcuts")
  var timeLimit = SystemShortcuts.timeLimit

  func run(_ name: String) async throws {
    _ = try await execute(try Self.runArguments(name), capturesOutput: false)
  }

  func launch(_ name: String) {
    guard let arguments = try? Self.runArguments(name) else { return }
    try? makeProcess(arguments).run()
  }

  func names() async throws -> [String] {
    let output = try await execute(["list"], capturesOutput: true)
    return Self.names(fromList: String(bytes: output, encoding: .utf8) ?? "")
  }

  static func runArguments(_ name: String) throws -> [String] {
    guard name.rangeOfCharacter(from: .controlCharacters) == nil else { throw ShortcutNameError() }
    return ["run", "--", name]
  }

  static func names(fromList text: String) -> [String] {
    Set(text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) })
      .filter { !$0.isEmpty }
      .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
  }

  private func makeProcess(_ arguments: [String]) -> Process {
    let process = Process()
    process.executableURL = tool
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    return process
  }

  private func execute(_ arguments: [String], capturesOutput: Bool) async throws -> Data {
    let process = makeProcess(arguments)
    let output = capturesOutput ? Pipe() : nil
    if let output { process.standardOutput = output }
    let command = RunningCommand(process)
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .utility).async {
          continuation.resume(with: Result { try command.finish(reading: output, within: timeLimit) })
        }
      }
    } onCancel: {
      command.stop()
    }
  }
}

private nonisolated final class RunningCommand: @unchecked Sendable {
  private let process: Process
  private let lock = NSLock()
  private var isStopped = false

  init(_ process: Process) {
    self.process = process
  }

  func finish(reading output: Pipe?, within limit: TimeInterval) throws -> Data {
    try lock.withLock {
      if isStopped { throw CancellationError() }
      try process.run()
    }
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + limit) { [weak self] in self?.stop() }
    let data = output?.fileHandleForReading.readDataToEndOfFile() ?? Data()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw ShortcutFailure(status: process.terminationStatus) }
    return data
  }

  func stop() {
    lock.withLock {
      isStopped = true
      if process.isRunning { process.terminate() }
    }
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + SystemShortcuts.forceQuitDelay) { self.kill() }
  }

  private func kill() {
    lock.withLock {
      if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
    }
  }
}
