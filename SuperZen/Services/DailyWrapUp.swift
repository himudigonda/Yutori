import Foundation
import OSLog
import SuperZenCore
import UserNotifications

protocol WrapUpNotifying {
  func requestPermission() async -> Bool
  func post(title: String, body: String) async throws
}

final class SystemWrapUpNotifier: NSObject, WrapUpNotifying, UNUserNotificationCenterDelegate {
  func requestPermission() async -> Bool {
    (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
  }

  func post(title: String, body: String) async throws {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    try await center.add(UNNotificationRequest(identifier: "dailyWrapUp", content: content, trigger: nil))
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .list]
  }
}

@MainActor
final class DailyWrapUp {
  static let shared = DailyWrapUp()

  private let defaults: UserDefaults
  private let calendar: Calendar
  private let clock: @MainActor () -> Date
  private let notifier: any WrapUpNotifying
  private let summary: () -> TodaySummary?
  private var schedule: Task<Void, Never>?

  init(
    defaults: UserDefaults = .standard,
    calendar: Calendar = .current,
    clock: @escaping @MainActor () -> Date = { Date() },
    notifier: any WrapUpNotifying = SystemWrapUpNotifier(),
    summary: (() -> TodaySummary?)? = nil
  ) {
    self.defaults = defaults
    self.calendar = calendar
    self.clock = clock
    self.notifier = notifier
    let today = TodayStripModel(defaults: defaults, calendar: calendar, clock: clock)
    self.summary = summary ?? { today.compute() }
  }

  func requestPermission() async -> Bool {
    await notifier.requestPermission()
  }

  func start() {
    schedule?.cancel()
    schedule = Task { [weak self] in
      while !Task.isCancelled {
        await self?.deliverIfDue()
        do { try await Task.sleep(for: .seconds(60)) } catch { return }
      }
    }
  }

  func deliverIfDue() async {
    guard defaults.bool(forKey: SettingKey.dailyWrapUpEnabled) else { return }
    let now = clock()
    let time = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: now)
    let day = "\(time.year ?? 0)-\(time.month ?? 0)-\(time.day ?? 0)"
    guard (time.hour ?? 0) * 60 + (time.minute ?? 0) >= defaults.integer(forKey: SettingKey.dailyWrapUpMinute),
      defaults.string(forKey: SettingKey.dailyWrapUpDeliveredDay) != day,
      let today = summary()
    else { return }
    if today.hasActivity {
      do {
        try await notifier.post(title: Self.title, body: Self.body(for: today))
      } catch {
        Logger(subsystem: "com.himudigonda.SuperZen", category: "WrapUp")
          .error("Wrap-up not delivered: \(error.localizedDescription, privacy: .public)")
        return
      }
    }
    defaults.set(day, forKey: SettingKey.dailyWrapUpDeliveredDay)
  }

  static var title: String {
    String(localized: "Your day with SuperZen", comment: "Daily wrap-up notification title")
  }

  static func body(for summary: TodaySummary) -> String {
    String(
      localized:
        "\(InsightsFormat.duration(summary.focus)) focused. Breaks: \(summary.breaksTaken) taken, \(summary.breaksSkipped) skipped.",
      comment: "Daily wrap-up notification body")
  }
}
