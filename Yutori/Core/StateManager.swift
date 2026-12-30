import AppKit
import Combine
import Foundation
import Observation
import YutoriCore

@MainActor
@Observable
final class StateManager {
  private(set) var status: AppStatus = .active
  private(set) var timeRemaining: TimeInterval = 0
  private(set) var isTyping = false
  private(set) var showTypingIndicator = false
  private(set) var isScheduleSleeping = false
  private(set) var continuousFocusTime: TimeInterval = 0
  private(set) var canSkip = true
  private(set) var skipSecondsRemaining = 0
  private(set) var dayProgress: DayProgress = .zero
  private(set) var dayProgressEnabled = false
  private(set) var menuBar = MenuBarSnapshot.initial
  private(set) var needsSetup = false
  private(set) var guide: GuidedMoment?
  private(set) var emergencyExit = EmergencyExitCountdown()

  private(set) var session: SessionState

  private let engine: SessionEngine
  private let clock: any WallClock
  private let defaults: UserDefaults
  private let activity: any ActivityMonitoring
  private let context: any ContextProviding
  private let meetings: any MeetingProviding
  private let effects: any SessionEffectPerforming
  private let locker: any ScreenLocking
  private let presence: any PresenceProbing
  private let store: (any SessionStoring)?
  @ObservationIgnored private var suspensionWatch = StaleSuspensionWatch()
  @ObservationIgnored private var pendingStartEffects: [SessionEffect] = []
  @ObservationIgnored private var lastSave: SessionSnapshot?
  private static let saveInterval: TimeInterval = 30
  let hotkeys: HotkeyCenter
  @ObservationIgnored private var dayProgressWindow: TimeWindow?
  private static let hotkeyRetryInterval = 30
  @ObservationIgnored private var ticksSinceHotkeyRetry = 0
  @ObservationIgnored private var heartbeat: AnyCancellable?
  @ObservationIgnored private var emergencyExitTask: Task<Void, Never>?
  @ObservationIgnored private var awaitingOnboarding = false
  @ObservationIgnored private var defaultsObserver: AnyCancellable?
  @ObservationIgnored private var systemObserver: SystemActivityObserver?
  @ObservationIgnored private var terminationObserver: AnyCancellable?

  var difficulty: BreakDifficulty { session.settings.skipPolicy.difficulty }
  var nudgeLeadTime: TimeInterval { session.settings.timer.nudgeLeadTime }
  var breakDuration: TimeInterval { session.currentBreak?.planned ?? session.settings.timer.shortBreakDuration }
  var dayProgressPercent: Double { dayProgress.fraction }
  var dayProgressTimeRemaining: TimeInterval { dayProgress.remaining }
  var dayProgressTimeElapsed: TimeInterval { dayProgress.elapsed }
  var currentTime: Date { clock.now }

  init(
    defaults: UserDefaults = .standard,
    clock: any WallClock = SystemClock(),
    calendar: Calendar = .autoupdatingCurrent,
    activity: (any ActivityMonitoring)? = nil,
    context: (any ContextProviding)? = nil,
    meetings: (any MeetingProviding)? = nil,
    effects: (any SessionEffectPerforming)? = nil,
    locker: (any ScreenLocking)? = nil,
    presence: (any PresenceProbing)? = nil,
    store: (any SessionStoring)? = nil,
    hotkeyRegistrar: (any HotkeyRegistering)? = nil,
    startsAutomatically: Bool = true
  ) {
    SettingsMigrations.run(in: defaults)
    SettingKey.registerDefaults(in: defaults)
    let engine = SessionEngine(calendar: calendar)
    let snapshot = defaults.bool(forKey: SettingKey.hasCompletedOnboarding) ? store?.load() : nil
    let start = engine.start(settings: Self.loadSettings(from: defaults), restoring: snapshot, at: clock.now)
    self.defaults = defaults
    self.clock = clock
    self.engine = engine
    self.activity = activity ?? SystemActivityMonitor()
    self.context = context ?? (AppRuntime.isHostingUnitTests ? NoContext() : FrontmostContext())
    self.meetings = meetings ?? (AppRuntime.isHostingUnitTests ? NoMeetings() : MeetingCalendar.shared)
    self.locker = locker ?? SystemScreenLocker()
    self.presence = presence ?? SystemPresence()
    self.store = store
    let performer = effects ?? LiveSessionEffects()
    self.effects = performer
    session = start.state
    dayProgressWindow = Self.loadDayProgressWindow(from: defaults)
    hotkeys = HotkeyCenter(registrar: hotkeyRegistrar ?? CarbonHotkeyRegistrar(), defaults: defaults)
    hotkeys.onAction = { [weak self] action in
      guard let self, !self.lacksOnboarding else { return }
      self.perform(action)
    }
    publish()
    pendingStartEffects = start.effects
    guard startsAutomatically else {
      performStartEffects()
      return
    }
    DispatchQueue.main.async { self.performStartEffects() }
    startRuntime()
  }

  private func performStartEffects() {
    let pending = pendingStartEffects
    pendingStartEffects = []
    pending.forEach { effects.perform($0, for: self) }
  }

  func tick() {
    let activitySample = activity.sample()
    refreshContext(activitySample)
    releaseStaleSuspensions(idle: activitySample.secondsSinceInput)
    send(.tick(activitySample))
    ticksSinceHotkeyRetry += 1
    guard ticksSinceHotkeyRetry >= Self.hotkeyRetryInterval else { return }
    ticksSinceHotkeyRetry = 0
    hotkeys.reload()
  }

  private func refreshContext(_ activitySample: ActivitySample, forcingCallProbe: Bool = false) {
    let upcoming = meetings.meetings(for: session.settings.calendar, at: clock.now)
    let probing =
      forcingCallProbe
      || engine.needsCallState(session, meetings: upcoming, activity: activitySample, at: clock.now)
    var contextSample = context.sample(for: session.settings.deferral, probingCalls: probing)
    contextSample.meetings = upcoming
    if contextSample != session.context { send(.context(contextSample)) }
  }

  private func releaseStaleSuspensions(idle: TimeInterval) {
    guard
      suspensionWatch.shouldRelease(
        isSuspended: !session.suspensions.isEmpty, isSessionUsable: presence.isSessionUsable, idle: idle)
    else { return }
    session.suspensions.forEach { send(.resume($0)) }
  }

  func saveSession() {
    guard let store, !lacksOnboarding else { return }
    let snapshot = SessionSnapshot(of: session, at: clock.now)
    store.save(snapshot)
    lastSave = snapshot
  }

  private func saveSessionIfNeeded() {
    if let lastSave, lastSave.covers(session.phase),
      abs(clock.now.timeIntervalSince(lastSave.savedAt)) < Self.saveInterval
    {
      return
    }
    saveSession()
  }

  func startBreak() {
    refreshContext(.present, forcingCallProbe: true)
    send(.startBreak)
  }
  func skipBreak() { send(.skipBreak) }
  func emergencyExitBreak() { send(.emergencyExit) }

  func toggleEmergencyExit() {
    guard case .onBreak = session.phase else { return }
    emergencyExit.toggle()
    emergencyExitTask?.cancel()
    guard emergencyExit.isRunning else { return }
    emergencyExitTask = Task { [weak self] in
      while self?.emergencyExit.isRunning == true {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        self?.advanceEmergencyExit()
      }
    }
  }

  func advanceEmergencyExit() {
    if emergencyExit.tick() { emergencyExitBreak() }
  }

  private func dropEmergencyExit() {
    guard emergencyExit.isRunning else { return }
    emergencyExitTask?.cancel()
    emergencyExit = EmergencyExitCountdown()
  }
  func togglePause() { send(.togglePause) }
  func extendBreak(by seconds: TimeInterval) { send(.extendBreak(seconds)) }
  func nextGuideStep() { send(.nextGuideStep) }
  func previousGuideStep() { send(.previousGuideStep) }
  func snoozeNudge(by seconds: TimeInterval? = nil) { send(.snooze(seconds)) }

  func lockScreen() {
    send(.suspend(.screenLock))
    locker.lock { [weak self] locked in
      guard !locked else { return }
      self?.send(.resume(.screenLock))
    }
  }

  func perform(_ action: HotkeyAction) {
    switch action {
    case .startBreak: startBreak()
    case .togglePause: togglePause()
    case .skipBreak: skipBreak()
    }
  }

  func send(_ event: SessionEvent) {
    performStartEffects()
    let transition = engine.reduce(session, event, at: clock.now)
    session = transition.state
    publish()
    transition.effects.forEach { effects.perform($0, for: self) }
    saveSessionIfNeeded()
  }

  func reloadSettings() {
    dayProgressWindow = Self.loadDayProgressWindow(from: defaults)
    let settings = Self.loadSettings(from: defaults)
    if settings != session.settings {
      send(.settingsChanged(settings))
    } else {
      publish()
    }
    if heartbeat != nil { hotkeys.reload() }
  }

  private func startRuntime() {
    heartbeat = Timer.publish(every: 1, tolerance: 0.2, on: .main, in: .common)
      .autoconnect()
      .sink { [weak self] _ in self?.heartbeatFired() }
    defaultsObserver = NotificationCenter.default
      .publisher(for: UserDefaults.didChangeNotification, object: defaults)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.reloadSettings() }
    systemObserver = SystemActivityObserver { [weak self] event in self?.send(event) }
    terminationObserver = NotificationCenter.default
      .publisher(for: NSApplication.willTerminateNotification)
      .sink { [weak self] _ in self?.saveSession() }
    hotkeys.reload()
  }

  private var lacksOnboarding: Bool { !defaults.bool(forKey: SettingKey.hasCompletedOnboarding) }

  func heartbeatFired() {
    guard !lacksOnboarding else {
      awaitingOnboarding = true
      return
    }
    if awaitingOnboarding {
      awaitingOnboarding = false
      restartSession()
    }
    tick()
  }

  private func restartSession() {
    let start = engine.start(settings: session.settings, at: clock.now)
    session = start.state
    publish()
    start.effects.forEach { effects.perform($0, for: self) }
  }

  private func publish() {
    if case .onBreak = session.phase {} else { dropEmergencyExit() }
    let now = clock.now
    let newStatus = AppStatus(phase: session.phase)
    if status != newStatus { status = newStatus }
    let remaining = max(0, ceil(session.remaining(at: now)))
    if timeRemaining != remaining { timeRemaining = remaining }
    if isTyping != session.isTyping { isTyping = session.isTyping }
    if showTypingIndicator != session.isDeferringForTyping { showTypingIndicator = session.isDeferringForTyping }
    if isScheduleSleeping != session.isScheduleSleeping { isScheduleSleeping = session.isScheduleSleeping }
    if continuousFocusTime != session.continuousActive { continuousFocusTime = session.continuousActive }
    let skippable = session.canSkip(at: now)
    if canSkip != skippable { canSkip = skippable }
    let lockSeconds = Int(saturating: ceil(session.skipLockRemaining(at: now)))
    if skipSecondsRemaining != lockSeconds { skipSecondsRemaining = lockSeconds }
    let progressEnabled = dayProgressWindow != nil
    if dayProgressEnabled != progressEnabled { dayProgressEnabled = progressEnabled }
    let progress =
      dayProgressWindow.map { DayProgress.compute(window: $0, at: now, calendar: engine.calendar) } ?? .zero
    if !dayProgress.drawsSame(as: progress) { dayProgress = progress }
    let moment = session.guidedMoment(at: now)
    if guide != moment { guide = moment }
    let snapshot = MenuBarSnapshot(state: session, at: now)
    if !menuBar.drawsSame(as: snapshot, showingSeconds: menuBarShowsSeconds) { menuBar = snapshot }
    if needsSetup != lacksOnboarding { needsSetup = lacksOnboarding }
  }

  private var menuBarShowsSeconds: Bool {
    MenuBarLabelContent.showsSeconds(
      display: defaults.string(forKey: SettingKey.menuBarDisplay) ?? SettingsCatalog.menuBarDisplayDefault,
      timerStyle: defaults.string(forKey: SettingKey.timerStyle).flatMap(TimerStyle.init(rawValue:)) ?? .clock)
  }

  private static func loadSettings(from defaults: UserDefaults) -> Settings {
    let settings = LegacySettingsMigration.migrate { defaults.object(forKey: $0) }
    return FocusFilterStore.stored(in: defaults)?.apply(to: settings) ?? settings
  }

  private static func loadDayProgressWindow(from defaults: UserDefaults) -> TimeWindow? {
    guard defaults.bool(forKey: SettingKey.dayProgressEnabled) else { return nil }
    return TimeWindow(
      startMinute: defaults.integer(forKey: SettingKey.dayProgressStartMinute),
      endMinute: defaults.integer(forKey: SettingKey.dayProgressEndMinute))
  }
}
