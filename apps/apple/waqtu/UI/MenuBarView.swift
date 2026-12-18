import SwiftUI
import AppKit
import EventKit

struct MenuBarView: View {
    @Bindable var viewModel: AppViewModel
    #if !MAS
    @State private var showTrialEndingSoonModal = false
    #endif
    @Environment(\.openSettings) private var openSettings

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
    }

    var body: some View {
        Group {
            if viewModel.hasAccess {
                menuBarContent
            } else {
                UpgradeMenuView()
            }
        }
        // The module windows (Worship, Circles) open Settings through this action; AppKit has no other
        // way to reach the Settings scene that works on current macOS.
        .onAppear { SettingsOpener.register(openSettings) }
    }

    @ViewBuilder
    private var menuBarContent: some View {
        #if MAS
        menuBarStack
        #else
        menuBarStack
            .onAppear {
                if !viewModel.isPremium, viewModel.trialManager.shouldShowTrialEndingSoonModal {
                    showTrialEndingSoonModal = true
                }
            }
            .sheet(isPresented: $showTrialEndingSoonModal) {
                TrialEndingSoonModal(trialManager: viewModel.trialManager) {
                    viewModel.trialManager.recordTrialEndingSoonModalShown()
                    showTrialEndingSoonModal = false
                }
            }
        #endif
    }

    private var menuBarStack: some View {
        VStack(spacing: 0) {
            #if !MAS
            // Local trial banner (direct-download build) only without paid premium (Waqtu account)
            if !viewModel.isPremium, viewModel.trialManager.trialDaysRemaining >= 2 {
                TrialBannerView(daysRemaining: viewModel.trialManager.trialDaysRemaining)
            }
            #endif

            // Next prayer header
            NextPrayerHeader(
                nextPrayer: viewModel.nextPrayer,
                countdown: viewModel.countdown
            )

            // Location used for prayer times
            LocationDisplayView(
                locationDisplay: viewModel.locationDisplay,
                showLocateMe: viewModel.settings.autoDetectLocation,
                isRefreshing: viewModel.isRefreshingLocation,
                onLocateMe: { viewModel.refreshLocation() }
            )

            Divider()

            // Prayer times list
            PrayerTimesList(
                prayers: viewModel.todayPrayers,
                nextPrayerId: viewModel.nextPrayer?.id
            )

            Divider()

            // Mutabaah checklist for any day (stored in the account replica, syncs with the phone)
            MutabaahChecklistView(sync: viewModel.syncController, onManage: {
                SettingsView.requestedPane = SettingsView.Pane.mutabaah
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            })

            Divider()

            // Streak (the phone's rules over the synced checklist)
            StreakReportView(sync: viewModel.syncController)

            Divider()

            // Module windows (halaqah, hafalan, circles); brings its own divider
            ModulesMenuSection(viewModel: viewModel)

            // Pomodoro timer
            PomodoroSection(pomodoroManager: viewModel.pomodoroManager, nextPrayer: viewModel.nextPrayer)

            Divider()

            // Imsakiyah, Settings, Quit; the overlay switch and its test live in Settings > General
            MenuFooter(onImsakiyah: { viewModel.showImsakiyah() })
        }
        .frame(width: 320)
        .background(Color.waqtuBackground)
    }
}

#if !MAS
// MARK: - Trial banner (Day 1–5: subtle), direct-download build
struct TrialBannerView: View {
    let daysRemaining: Int

    var body: some View {
        Text("\(daysRemaining) days remaining")
            .font(.system(size: 11))
            .foregroundColor(.waqtuMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(Color.waqtuDark.opacity(0.4))
    }
}

// MARK: - Day 6: Trial ending soon modal, direct-download build
struct TrialEndingSoonModal: View {
    let trialManager: TrialManager
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text("Trial ending soon")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.waqtuText)
            Text("Your trial ends tomorrow. Subscribe to JoyoSukmo Premium, or sign in with a subscribed JoyoSukmo account, to keep using JoyoSukmo.")
                .font(.system(size: 14))
                .foregroundColor(.waqtuMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: onDismiss)
                .buttonStyle(.borderedProminent)
                .tint(.waqtuPrimary)
        }
        .frame(width: 320)
        .padding(28)
        .background(Color.waqtuBackground)
    }
}
#endif

// MARK: - No access (menu bar → Upgrade)
/// The menu without access: Mac App Store build before subscribing, direct-download build once the
/// local trial ended.
struct UpgradeMenuView: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 14) {
            #if MAS
            Text("Subscribe to JoyoSukmo Premium to use JoyoSukmo, or sign in with a JoyoSukmo account that has it.")
                .font(.system(size: 13))
                .foregroundColor(.waqtuText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            #else
            Text("Subscribe to JoyoSukmo Premium or sign in with your JoyoSukmo account to keep using JoyoSukmo.")
                .font(.system(size: 13))
                .foregroundColor(.waqtuText)
                .multilineTextAlignment(.center)
            #endif
            Button("Upgrade") {
                SettingsOpener.register(openSettings)
                SettingsOpener.show(pane: SettingsView.Pane.upgrade)
            }
            .buttonStyle(.borderedProminent)
            .tint(.waqtuPrimary)
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .font(.system(size: 12))
            .foregroundColor(.waqtuMuted)
        }
        .frame(width: 260)
        .padding(20)
        .background(Color.waqtuBackground)
    }
}

// MARK: - Next Prayer Header
struct NextPrayerHeader: View {
    let nextPrayer: PrayerTime?
    let countdown: Int

    var body: some View {
        Group {
            if let next = nextPrayer {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next Prayer")
                        .font(.system(size: 11))
                        .foregroundColor(.waqtuMuted)

                    HStack {
                        Text(next.name.displayName)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.waqtuText)

                        Spacer()

                        Text(countdownText)
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundColor(.waqtuGold)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 4)
            } else {
                Text("Loading...")
                    .font(.system(size: 13))
                    .foregroundColor(.waqtuMuted)
                    .padding()
            }
        }
    }

    private var countdownText: String {
        let hours = countdown / 3600
        let minutes = (countdown % 3600) / 60
        if hours > 0 {
            return String(localized: "\(hours)h \(minutes)m")
        }
        return String(localized: "\(minutes)m")
    }
}

// MARK: - Location Display
struct LocationDisplayView: View {
    let locationDisplay: String
    var showLocateMe: Bool = false
    var isRefreshing: Bool = false
    var onLocateMe: (() -> Void)?

    private var hijriDateString: String {
        let calendar = Calendar(identifier: .islamicUmmAlQura)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateFormat = "d MMMM yyyy"
        formatter.locale = AppLanguage.locale
        return formatter.string(from: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "location.fill")
                    .font(.system(size: 10))
                    .foregroundColor(.waqtuMuted)
                Text(locationDisplay)
                    .font(.system(size: 11))
                    .foregroundColor(.waqtuMuted)
                    .lineLimit(1)

                if showLocateMe, let onLocateMe {
                    Spacer(minLength: 4)
                    Button(action: onLocateMe) {
                        Image(systemName: isRefreshing ? "arrow.clockwise" : "location.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.waqtuPrimary)
                            .symbolEffect(.rotate, value: isRefreshing)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshing)
                }
            }

            Text(hijriDateString)
                .font(.system(size: 10))
                .foregroundColor(.waqtuMuted.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}

// MARK: - Prayer Times List
struct PrayerTimesList: View {
    let prayers: [PrayerTime]
    let nextPrayerId: UUID?

    var body: some View {
        VStack(spacing: 2) {
            ForEach(prayers) { prayer in
                PrayerRow(prayer: prayer, isNext: prayer.id == nextPrayerId)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

// MARK: - Prayer Row
struct PrayerRow: View {
    let prayer: PrayerTime
    let isNext: Bool
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: prayer.name.iconName)
                .font(.system(size: 14))
                .foregroundColor(isNext ? .waqtuGold : .waqtuMuted)
                .frame(width: 18)

            Text(prayer.name.displayName)
                .font(.system(size: 13, weight: isNext ? .semibold : .regular))
                .foregroundColor(prayer.hasPassed ? .waqtuMuted.opacity(0.4) : .waqtuText)
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(prayer.time.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(prayer.hasPassed ? .waqtuMuted.opacity(0.4) : (isNext ? .waqtuGold : .waqtuText))
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .background(
            isNext ? Color.waqtuPrimary.opacity(0.12) : (isHovering ? Color.waqtuPrimary.opacity(0.06) : Color.clear)
        )
        .cornerRadius(8)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

// MARK: - Streak Report
/// The phone's StreakCard (apps/mobile/src/components/today/StreakCard.tsx): forgiving copy, never a
/// loss message, plus the last 7 days and the pause switch.
struct StreakReportView: View {
    let sync: MutabaahSyncController
    @State private var isExpanded: Bool

    init(sync: MutabaahSyncController, isExpanded: Bool = false) {
        self.sync = sync
        _isExpanded = State(initialValue: isExpanded)
    }

    var body: some View {
        let _ = sync.revision
        let streak = sync.streak

        VStack(spacing: 0) {
            // Header row — tappable to expand/collapse
            Button(action: { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }) {
                HStack(spacing: 8) {
                    Text(verbatim: "🔥")
                        .font(.system(size: 13))
                    Text("Consistency: \(streak.current) days")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.waqtuGold)
                    if streak.best > streak.current {
                        Text("· Longest \(streak.best) days")
                            .font(.system(size: 11))
                            .foregroundColor(.waqtuMuted)
                    }
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10))
                        .foregroundColor(.waqtuMuted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(lines(streak), id: \.self) { line in
                        Text(line)
                            .font(.system(size: 11))
                            .foregroundColor(.waqtuText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 4) {
                        ForEach(sync.week, id: \.date) { day in
                            VStack(spacing: 2) {
                                Text(AppLanguage.weekdayInitial(englishShortName: MutabaahStreakModel.englishWeekday(day.date)))
                                    .font(.system(size: 9))
                                    .foregroundColor(day.isToday ? .waqtuGold : .waqtuMuted)
                                Text(verbatim: symbol(day))
                                    .font(.system(size: 13))
                                    .foregroundColor(day.counted ? .waqtuPrimary : (day.isToday ? .waqtuGold : .waqtuMuted))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, 4)

                    Button(sync.pauseActive ? String(localized: "End pause") : String(localized: "Pause (illness, travel, excuse)")) {
                        sync.togglePause()
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundColor(.waqtuPrimary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
    }

    /// Same lines, same order, same conditions as the phone's StreakCard.
    private func lines(_ streak: StreakResult) -> [String] {
        var out: [String] = []
        if streak.paused {
            out.append(String(localized: "Paused. These days don't count and don't break your streak."))
        } else if streak.current == 0 {
            out.append(String(localized: "Start anywhere. One practice today already counts."))
        } else {
            out.append(String(localized: "Slow and steady. What matters is to keep going."))
        }
        if streak.forgiven > 0 { out.append(String(localized: "\(streak.forgiven) missed days forgiven")) }
        if streak.current > 0 && !streak.paused { out.append(String(localized: "Grace left this week: \(streak.graceLeft) days")) }
        if !streak.countedToday && streak.current > 0 && !streak.paused { out.append(String(localized: "Today is still open.")) }
        return out
    }

    /// ● counted, ◐ something recorded, ‖ paused, · nothing.
    private func symbol(_ day: MutabaahStreakModel.Day) -> String {
        if day.counted { return "●" }
        if day.paused { return "‖" }
        return day.done > 0 ? "◐" : "·"
    }
}

// MARK: - Footer
/// Imsakiyah, Settings and Quit as one row of compact buttons. The overlay switch and its test
/// button live in Settings > General.
struct MenuFooter: View {
    let onImsakiyah: () -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 0) {
            footerButton("Imsakiyah", systemImage: "calendar", action: onImsakiyah)
            footerButton("Settings", systemImage: "gearshape") {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
            footerButton("Quit", systemImage: "power", muted: true) {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(.horizontal, 4)
    }

    private func footerButton(
        _ title: LocalizedStringKey,
        systemImage: String,
        muted: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 11))
                .foregroundColor(muted ? .waqtuMuted : .waqtuText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(ControlRowButtonStyle())
    }
}

// MARK: - Control Row Button Style
struct ControlRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                configuration.isPressed
                    ? Color.waqtuPrimary.opacity(0.12)
                    : Color.clear
            )
    }
}

// MARK: - Pomodoro Section
/// One row: phase (with its cycle dots or caption), time and the controls inline.
struct PomodoroSection: View {
    @Bindable var pomodoroManager: PomodoroManager
    var nextPrayer: PrayerTime?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: pomodoroManager.phase.symbolName)
                    .foregroundColor(.waqtuGold)
                    .font(.system(size: 12))
                    .frame(width: 18, alignment: .center)

                VStack(alignment: .leading, spacing: 3) {
                    Text(pomodoroManager.phase.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.waqtuText)
                        .lineLimit(1)
                    if let prayer = pomodoroManager.clampedBeforePrayer {
                        Text("Stops before \(prayer)")
                            .font(.system(size: 10))
                            .foregroundColor(.waqtuMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else if pomodoroManager.isPaused {
                        Text("Paused")
                            .font(.system(size: 10))
                            .foregroundColor(.waqtuMuted)
                    } else {
                        HStack(spacing: 3) {
                            ForEach(0..<pomodoroManager.cycleTarget, id: \.self) { i in
                                Circle()
                                    .fill(i < pomodoroManager.cyclesCompleted ? Color.waqtuPrimary : Color.waqtuDark)
                                    .frame(width: 5, height: 5)
                            }
                        }
                    }
                }

                Spacer(minLength: 6)

                Text(pomodoroManager.timeText)
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.waqtuGold)

                controls
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            if pomodoroManager.isRunning {
                ProgressView(value: pomodoroManager.progress)
                    .tint(.waqtuPrimary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        if pomodoroManager.phase == .idle {
            Button {
                pomodoroManager.start(nextPrayer: nextPrayer)
            } label: {
                Label("Start", systemImage: "play.fill")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.waqtuPrimary)
        } else {
            HStack(spacing: 4) {
                Button {
                    pomodoroManager.isPaused ? pomodoroManager.resume() : pomodoroManager.pause()
                } label: {
                    Label(pomodoroManager.isPaused ? String(localized: "Resume") : String(localized: "Pause"),
                          systemImage: pomodoroManager.isPaused ? "play.fill" : "pause.fill")
                        .labelStyle(.iconOnly)
                }
                .tint(.waqtuPrimary)
                .help(pomodoroManager.isPaused ? String(localized: "Resume") : String(localized: "Pause"))

                Button {
                    pomodoroManager.skip(nextPrayer: nextPrayer)
                } label: {
                    Label("Skip", systemImage: "forward.fill")
                        .labelStyle(.iconOnly)
                }
                .help(String(localized: "Skip"))

                Button {
                    pomodoroManager.reset()
                } label: {
                    Label("Reset", systemImage: "arrow.counterclockwise")
                        .labelStyle(.iconOnly)
                }
                .help(String(localized: "Reset"))
            }
            .font(.system(size: 11))
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }
}

// MARK: - Pomodoro Settings Tab
struct PomodoroSettingsTab: View {
    @Bindable var settings: AppSettings
    var onBrowse: () -> Void = {}

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Focus")
                    Spacer()
                    Text("\(settings.focusMinutes) min")
                        .foregroundColor(.waqtuPrimary)
                        .monospacedDigit()
                    Slider(value: Binding(
                        get: { Double(settings.focusMinutes) },
                        set: { settings.focusMinutes = Int($0) }
                    ), in: 5...90, step: 5)
                    .frame(width: 120)
                    .tint(.waqtuPrimary)
                }
                Text("Length of each focus block.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                HStack {
                    Text("Short break")
                    Spacer()
                    Text("\(settings.breakMinutes) min")
                        .foregroundColor(.waqtuPrimary)
                        .monospacedDigit()
                    Slider(value: Binding(
                        get: { Double(settings.breakMinutes) },
                        set: { settings.breakMinutes = Int($0) }
                    ), in: 1...30, step: 1)
                    .frame(width: 120)
                    .tint(.waqtuPrimary)
                }

                HStack {
                    Text("Long break")
                    Spacer()
                    Text("\(settings.longBreakMinutes) min")
                        .foregroundColor(.waqtuPrimary)
                        .monospacedDigit()
                    Slider(value: Binding(
                        get: { Double(settings.longBreakMinutes) },
                        set: { settings.longBreakMinutes = Int($0) }
                    ), in: 1...60, step: 1)
                    .frame(width: 120)
                    .tint(.waqtuPrimary)
                }

                HStack {
                    Text("Cycles before long break")
                    Spacer()
                    Text(verbatim: "\(settings.cyclesBeforeLongBreak)")
                        .foregroundColor(.waqtuPrimary)
                        .monospacedDigit()
                    Slider(value: Binding(
                        get: { Double(settings.cyclesBeforeLongBreak) },
                        set: { settings.cyclesBeforeLongBreak = Int($0) }
                    ), in: 1...8, step: 1)
                    .frame(width: 120)
                    .tint(.waqtuPrimary)
                }
            } header: {
                Text("Focus")
            }

            Section {
                Toggle("Intention & dua", isOn: $settings.intentionDua)
                Text("Frame each session — Bismillah to begin, Alhamdulillah on completion.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Toggle("Dhikr breaks", isOn: $settings.dhikrBreaks)
                Text("Remind you of the post-salah tasbih (×33, ×33, ×34) during breaks.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Toggle("Quran verse break", isOn: $settings.verseBreak)
                Text("Show a short surah to recite during breaks.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Toggle("Salah-aligned", isOn: $settings.salahAligned)
                Text("End a focus block before the next adhan.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Picker("Break audio", selection: $settings.breakAudio) {
                    Text("None").tag("none")
                    Text("Murattal").tag("murattal")
                    Text("Dzikr").tag("dzikr")
                    Text("Sholawat").tag("sholawat")
                    Text("Auto (rotate)").tag("auto")
                }
                .pickerStyle(.menu)
                Text("Looped during breaks. Add murattal.mp3 / dzikr.mp3 / sholawat.mp3. Auto rotates by cycle.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Button {
                    onBrowse()
                } label: {
                    Label("Browse & Download…", systemImage: "square.and.arrow.down")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .tint(.waqtuPrimary)
                if settings.breakAudio == "downloaded", let id = settings.downloadedAudioId,
                   let title = AudioLibraryManager.item(id)?.title {
                    Text("Selected: \(title)")
                        .font(.caption)
                        .foregroundColor(.waqtuPrimary)
                }
            } header: {
                Text("Islamic Features")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.waqtuBackground)
        .padding()
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @Bindable var settings: AppSettings
    var viewModel: AppViewModel?
    var onCheckForUpdates: (() -> Void)?
    @State private var showAudioBrowser = false
    @AppStorage(SettingsView.selectedTabKey) private var selectedTab = Pane.general

    /// Tab ids for `TabView(selection:)`; the menu bar's "Manage checklist" opens `mutabaah`.
    enum Pane {
        static let general = "general"
        static let prayerTimes = "prayerTimes"
        static let mutabaah = "mutabaah"
        static let pomodoro = "pomodoro"
        static let location = "location"
        static let account = "account"
        static let slack = "slack"
        static let upgrade = "upgrade"
        static let about = "about"
    }

    private static let selectedTabKey = "settingsSelectedTab"

    static var requestedPane: String {
        get { UserDefaults.standard.string(forKey: selectedTabKey) ?? Pane.general }
        set { UserDefaults.standard.set(newValue, forKey: selectedTabKey) }
    }

    init(settings: AppSettings, viewModel: AppViewModel? = nil, onCheckForUpdates: (() -> Void)? = nil) {
        self.settings = settings
        self.viewModel = viewModel
        self.onCheckForUpdates = onCheckForUpdates
    }

    var body: some View {
        Group {
            if let vm = viewModel, !vm.hasAccess {
                UpgradeFullScreenView(viewModel: vm)
            } else {
                settingsTabs
            }
        }
        .frame(width: 600, height: 540)
        .background(Color.waqtuBackground)
        .onAppear {
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                NSApp.keyWindow?.makeKeyAndOrderFront(nil)
            }
        }
        .sheet(isPresented: $showAudioBrowser) {
            if let vm = viewModel {
                AudioBrowserView(settings: settings, audioLibrary: vm.audioLibrary)
            }
        }
    }

    private var settingsTabs: some View {
        VStack(spacing: 0) {
            #if !MAS
            if let vm = viewModel, !vm.isPremium, vm.trialManager.trialDaysRemaining >= 2 {
                TrialBannerView(daysRemaining: vm.trialManager.trialDaysRemaining)
            }
            #endif
            SettingsTabBar(panes: panes, selection: Binding(get: { activePane }, set: { selectedTab = $0 }))
            Divider()
            paneContent(activePane)
                .id(activePane)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// One entry of the tab bar.
    struct PaneItem: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let symbol: String
    }

    /// The panes in order; the ones that need the app's model are left out without it.
    private var panes: [PaneItem] {
        var list = [
            PaneItem(id: Pane.general, title: "General", symbol: "gearshape.fill"),
            PaneItem(id: Pane.prayerTimes, title: "Prayer Times", symbol: "clock.fill"),
        ]
        if viewModel != nil { list.append(PaneItem(id: Pane.mutabaah, title: "Mutabaah", symbol: "checklist")) }
        list.append(PaneItem(id: Pane.pomodoro, title: "Pomodoro", symbol: "timer"))
        list.append(PaneItem(id: Pane.location, title: "Location", symbol: "location.fill"))
        if viewModel != nil {
            list.append(PaneItem(id: Pane.account, title: "Account", symbol: "person.crop.circle.fill"))
            list.append(PaneItem(id: Pane.slack, title: "Slack", symbol: "message.fill"))
            list.append(PaneItem(id: Pane.upgrade, title: "Upgrade", symbol: "crown.fill"))
        }
        list.append(PaneItem(id: Pane.about, title: "About", symbol: "info.circle.fill"))
        return list
    }

    /// The stored pane, or General when it is not one of these (an old value, or one that needs the model).
    private var activePane: String {
        panes.contains { $0.id == selectedTab } ? selectedTab : Pane.general
    }

    @ViewBuilder
    private func paneContent(_ pane: String) -> some View {
        switch pane {
        case Pane.prayerTimes:
            PrayerTimesSettingsTab(settings: settings, viewModel: viewModel)
        case Pane.mutabaah:
            if let vm = viewModel { MutabaahSettingsTab(sync: vm.syncController) }
        case Pane.pomodoro:
            PomodoroSettingsTab(settings: settings, onBrowse: { showAudioBrowser = true })
        case Pane.location:
            LocationSettingsTab(settings: settings, viewModel: viewModel)
        case Pane.account:
            if let vm = viewModel {
                AccountSettingsTab(
                    account: vm.account,
                    sync: vm.syncController,
                    muhasabah: vm.muhasabahCloud,
                    settings: settings
                )
            }
        case Pane.slack:
            if let vm = viewModel { SlackSettingsTab(settings: settings, slackManager: vm.slackManager) }
        case Pane.upgrade:
            if let vm = viewModel { UpgradeSettingsTab(viewModel: vm) }
        case Pane.about:
            ScrollView {
                AboutSettingsTab(localTrialDaysRemaining: viewModel?.localTrialDaysRemaining ?? 0, hasStoreSubscription: viewModel?.hasStoreSubscription ?? false, hasAccountPremium: viewModel?.account.serverPremium ?? false, onCheckForUpdates: onCheckForUpdates, onResetWaqtu: viewModel.map { vm in { vm.resetAllAndQuit() } })
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
            }
        default:
            GeneralSettingsTab(settings: settings, viewModel: viewModel)
        }
    }
}

/// The Settings window's tab strip. Every tab is a plain button that sets the pane, and the strip is
/// wide enough for all nine (the system tab view put the last ones, Upgrade and About, out of reach
/// in a window this width).
private struct SettingsTabBar: View {
    let panes: [SettingsView.PaneItem]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(panes) { pane in
                let selected = pane.id == selection
                Button {
                    selection = pane.id
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: pane.symbol)
                            .font(.system(size: 15))
                            .frame(height: 18)
                        Text(pane.title)
                            .font(.system(size: 10.5, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundColor(selected ? .waqtuLight : .waqtuMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? Color.waqtuPrimary.opacity(0.22) : Color.clear))
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.waqtuBackground)
    }
}

// MARK: - Upgrade tab in Settings (always visible)
struct UpgradeSettingsTab: View {
    let viewModel: AppViewModel

    var body: some View {
        ScrollView {
            PremiumOfferView(viewModel: viewModel)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
        }
    }
}

// MARK: - Full-screen upgrade (Settings)
/// Shown instead of the settings tabs without access (Mac App Store build: not subscribed;
/// direct-download build: the local trial ended): the offer, plus the account tab so a subscriber
/// can sign in and unlock this Mac.
struct UpgradeFullScreenView: View {
    let viewModel: AppViewModel

    var body: some View {
        TabView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    #if MAS
                    Text("Get JoyoSukmo Premium")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.waqtuText)
                    #else
                    Text("Your trial has ended")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.waqtuText)
                    #endif
                    PremiumOfferView(viewModel: viewModel)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .tabItem {
                Label("Upgrade", systemImage: "crown.fill")
            }

            AccountSettingsTab(
                account: viewModel.account,
                sync: viewModel.syncController,
                muhasabah: viewModel.muhasabahCloud,
                settings: viewModel.settings
            )
            .tabItem {
                Label("Account", systemImage: "person.crop.circle.fill")
            }
        }
    }
}

// MARK: - Waqtu Premium offer
/// Waqtu Premium is one auto-renewing subscription for Mac, iPhone and Android, held by the Waqtu
/// account. The Mac App Store build sells it in-app (StoreKit); the direct-download build sells
/// nothing and unlocks with a subscribed Waqtu account.
struct PremiumOfferView: View {
    let viewModel: AppViewModel
    @State private var isPurchasing = false
    @State private var purchaseError: String?

    private static let iPhoneURL = URL(string: "https://apps.apple.com/id/app/id6826628861")!
    private static let androidURL = URL(string: "https://play.google.com/store/apps/details?id=dat.waqtu.app")!
    private static let pricingURL = URL(string: "https://getwaqtu.com/mac#pricing")!
    private static let manageURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.isPremium {
                activeSection
            } else {
                #if !MAS
                if viewModel.trialManager.isTrialActive, viewModel.trialManager.trialDaysRemaining > 0 {
                    Text("\(viewModel.trialManager.trialDaysRemaining) days left in trial. Subscribe anytime to keep access.")
                        .font(.system(size: 13))
                        .foregroundColor(.waqtuMuted)
                }
                #endif
                Text("JoyoSukmo Premium is one subscription for your Mac and iPhone, kept by your JoyoSukmo account. It includes sync across your devices and Circles.")
                    .font(.system(size: 13))
                    .foregroundColor(.waqtuText)
                    .fixedSize(horizontal: false, vertical: true)
                #if MAS
                storeSection
                #else
                phoneSection
                #endif
            }
        }
    }

    @ViewBuilder
    private var activeSection: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.waqtuPrimary)
            Text("JoyoSukmo Premium is active.")
                .font(.system(size: 14))
                .foregroundColor(.waqtuText)
        }
        if viewModel.hasStoreSubscription {
            Text("Subscribed in the Mac App Store.")
                .font(.system(size: 12))
                .foregroundColor(.waqtuMuted)
            Button("Manage Subscription") { NSWorkspace.shared.open(Self.manageURL) }
                .buttonStyle(.bordered)
                .tint(.waqtuPrimary)
        } else {
            Text("Premium via your JoyoSukmo account. Manage the subscription where you bought it.")
                .font(.system(size: 12))
                .foregroundColor(.waqtuMuted)
        }
    }

    #if MAS
    @ViewBuilder
    private var storeSection: some View {
        let store = viewModel.storeSubscription
        VStack(alignment: .leading, spacing: 8) {
            if store.offers.isEmpty {
                ProgressView().controlSize(.small)
            }
            ForEach(store.offers) { offer in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        purchase(productID: offer.id)
                    } label: {
                        Group {
                            if offer.isYearly {
                                Text("Subscribe yearly: \(offer.displayPrice)/year")
                            } else {
                                Text("Subscribe monthly: \(offer.displayPrice)/month")
                            }
                        }
                        .frame(minWidth: 240)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.waqtuPrimary)
                    .disabled(isPurchasing)
                    if let trial = offer.freeTrial {
                        Text(Self.freeTrialText(trial, offer: offer))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.waqtuGold)
                    }
                }
            }
            if let purchaseError {
                Text(purchaseError)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
            }
            Button("Restore Purchases") {
                Task { @MainActor in await store.restore() }
            }
            .buttonStyle(.bordered)
            .tint(.waqtuPrimary)
        }
        .task { await store.loadProducts() }

        if !viewModel.account.isSignedIn {
            Text("Sign in under Account before subscribing so Premium also unlocks JoyoSukmo on your iPhone.")
                .font(.system(size: 12))
                .foregroundColor(.waqtuMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        if store.offers.contains(where: { $0.freeTrial != nil }) {
            Text("After the free trial, the subscription starts at the price shown unless you cancel at least 24 hours before the trial ends. The free trial is for new subscribers only.")
                .font(.system(size: 11))
                .foregroundColor(.waqtuMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        Text("Payment is charged to your Apple ID. The subscription renews automatically unless cancelled at least 24 hours before the end of the period; manage or cancel it in your App Store account settings.")
            .font(.system(size: 11))
            .foregroundColor(.waqtuMuted)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 16) {
            let language = Bundle.main.preferredLocalizations.first
            Link("Terms of Use", destination: LegalLinks.terms(language: language))
            Link("Privacy Policy", destination: LegalLinks.privacy(language: language))
        }
        .font(.system(size: 11))
        .tint(.waqtuLight)
    }

    /// "1 week free, then Rp 29.000/month": an eligible introductory free trial and the price after it.
    private static func freeTrialText(_ trial: SubscriptionTerm, offer: MacStoreSubscription.Offer) -> String {
        let free: String
        switch trial.unit {
        case .day: free = String(localized: "\(trial.value) days free")
        case .week: free = String(localized: "\(trial.value) weeks free")
        case .month: free = String(localized: "\(trial.value) months free")
        case .year: free = String(localized: "\(trial.value) years free")
        }
        return offer.isYearly
            ? String(localized: "\(free), then \(offer.displayPrice)/year")
            : String(localized: "\(free), then \(offer.displayPrice)/month")
    }

    private func purchase(productID: String) {
        purchaseError = nil
        isPurchasing = true
        let token = viewModel.account.user.map { AppleAccountToken.uuid(forUserId: $0.id) }
        Task { @MainActor in
            let result = await viewModel.storeSubscription.purchase(productID: productID, appAccountToken: token)
            isPurchasing = false
            if case .failure(.message(let message)) = result { purchaseError = message }
        }
    }
    #else
    @ViewBuilder
    private var phoneSection: some View {
        Text("Subscribe in JoyoSukmo on your iPhone or Android phone (Rp 29.000/month or Rp 249.000/year), then sign in here under Account with the same JoyoSukmo account.")
            .font(.system(size: 13))
            .foregroundColor(.waqtuMuted)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 8) {
            Button("JoyoSukmo for iPhone") { NSWorkspace.shared.open(Self.iPhoneURL) }
                .buttonStyle(.borderedProminent)
                .tint(.waqtuPrimary)
            Button("JoyoSukmo for Android") { NSWorkspace.shared.open(Self.androidURL) }
                .buttonStyle(.borderedProminent)
                .tint(.waqtuPrimary)
        }
        if viewModel.account.isSignedIn {
            Button("I subscribed: check again") {
                Task { @MainActor in await viewModel.account.refreshEntitlement() }
            }
            .buttonStyle(.bordered)
            .tint(.waqtuPrimary)
        }
        Button("More about JoyoSukmo Premium") { NSWorkspace.shared.open(Self.pricingURL) }
            .buttonStyle(.link)
    }
    #endif
}

// MARK: - Slack Settings Tab
struct SlackSettingsTab: View {
    @Bindable var settings: AppSettings
    let slackManager: SlackManager
    @State private var tokenInput: String = ""
    @State private var showTokenHelp = false
    @FocusState private var isTokenFocused: Bool

    var body: some View {
        Form {
            Section {
                Toggle("Auto-set Slack status", isOn: $settings.slackEnabled)
                Text("Your Slack status will change to \"Praying\" during prayer times and auto-clear when the prayer block ends.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)
            } header: {
                Text("Integration")
            }

            if settings.slackEnabled {
                Section {
                    HStack {
                        if slackManager.isConnected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.waqtuPrimary)
                            Text("Connected to Slack")
                                .font(.system(size: 13))
                                .foregroundColor(.waqtuText)
                        } else {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.red.opacity(0.7))
                            Text("Not connected")
                                .font(.system(size: 13))
                                .foregroundColor(.waqtuMuted)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("User OAuth Token")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.waqtuMuted)

                        HStack {
                            SecureField("xoxp-...", text: $tokenInput)
                                .textFieldStyle(.roundedBorder)
                                .focused($isTokenFocused)

                            Button(slackManager.isConnected ? String(localized: "Update") : String(localized: "Connect")) {
                                saveToken()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.waqtuPrimary)
                            .disabled(tokenInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }

                        if slackManager.isConnected {
                            Button("Disconnect", role: .destructive) {
                                slackManager.deleteToken()
                                tokenInput = ""
                            }
                            .font(.caption)
                        }
                    }

                    Button {
                        showTokenHelp = true
                    } label: {
                        HStack {
                            Image(systemName: "questionmark.circle")
                                .font(.system(size: 12))
                            Text("How to get a Slack token")
                                .font(.system(size: 12))
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.waqtuPrimary)
                } header: {
                    Text("Connection")
                }

                Section {
                    HStack {
                        Text("Status text")
                        Spacer()
                        TextField("Praying", text: $settings.slackStatusText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                    }

                    HStack {
                        Text("Status emoji")
                        Spacer()
                        TextField(":pray:", text: $settings.slackStatusEmoji)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                    }
                    Text("Use Slack emoji codes like :mosque: or :pray:. Unicode emoji also works: 🙏 🕌")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)
                } header: {
                    Text("Status")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.waqtuBackground)
        .padding()
        .onAppear {
            tokenInput = slackManager.loadToken() ?? ""
        }
        .alert("Getting a Slack Token", isPresented: $showTokenHelp) {
            Button("Open Slack API", action: openSlackAPI)
            Button("OK", role: .cancel) {}
        } message: {
            Text("1. Open the Slack API site and create a new app.\n2. Under OAuth & Permissions, add the scope users.profile:write.\n3. Install to your workspace.\n4. Copy the \"User OAuth Token\" (starts with xoxp-).\n5. Paste it above and click Connect.")
        }
    }

    private func saveToken() {
        let trimmed = tokenInput.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        slackManager.storeToken(trimmed)
        isTokenFocused = false
    }

    private func openSlackAPI() {
        if let url = URL(string: "https://api.slack.com/apps") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Prayer Times Settings Tab
struct PrayerTimesSettingsTab: View {
    @Bindable var settings: AppSettings
    var viewModel: AppViewModel?

    private static let calculationMethods: [(id: String, label: String)] = [
        ("muslimWorldLeague", String(localized: "Muslim World League")),
        ("moonsightingCommittee", String(localized: "Moonsighting Committee (North America, UK)")),
        ("northAmerica", String(localized: "ISNA (North America)")),
        ("egyptian", String(localized: "Egyptian General Authority")),
        ("karachi", String(localized: "University of Islamic Sciences, Karachi")),
        ("ummAlQura", String(localized: "Umm al-Qura (Makkah)")),
        ("dubai", String(localized: "Dubai (UAE)")),
        ("qatar", String(localized: "Qatar")),
        ("kuwait", String(localized: "Kuwait")),
        ("kemenag", String(localized: "Kemenag RI (Indonesia)")),
        ("singapore", String(localized: "Singapore / Malaysia (MUIS / JAKIM)")),
        ("tehran", String(localized: "Tehran")),
        ("turkey", String(localized: "Turkey (Diyanet)")),
        ("other", String(localized: "Custom (angles)")),
    ]

    private static let highLatitudeRules: [(id: String, label: String)] = [
        ("auto", String(localized: "Auto (recommended for location)")),
        ("middleOfTheNight", String(localized: "Middle of the night")),
        ("seventhOfTheNight", String(localized: "Seventh of the night (above 48° latitude)")),
        ("twilightAngle", String(localized: "Twilight angle")),
    ]

    var body: some View {
        Form {
            Section {
                Picker("Calculation method", selection: $settings.calculationMethod) {
                    ForEach(Self.calculationMethods, id: \.id) { m in
                        Text(m.label).tag(m.id)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: settings.calculationMethod) { _, _ in notifyPrayerSettingsChanged() }
                Text("Choose the method used by your local mosque or region.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Picker("Asr calculation", selection: $settings.madhab) {
                    Text("Shafi (earlier)").tag("shafi")
                    Text("Hanafi (later)").tag("hanafi")
                }
                .pickerStyle(.menu)
                .onChange(of: settings.madhab) { _, _ in notifyPrayerSettingsChanged() }
                Text("Shafi, Maliki, Hanbali use earlier Asr; Hanafi uses later.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Picker("High latitude rule", selection: $settings.highLatitudeRule) {
                    ForEach(Self.highLatitudeRules, id: \.id) { r in
                        Text(r.label).tag(r.id)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: settings.highLatitudeRule) { _, _ in notifyPrayerSettingsChanged() }
                Text("For locations above ~48° latitude. Auto picks based on your location.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)
            } header: {
                Text("Calculation")
            }

            Section {
                AdjustmentRow(label: "Fajr", value: Binding(
                    get: { settings.adjustmentFajr },
                    set: { settings.adjustmentFajr = $0 }
                ), onChange: notifyPrayerSettingsChanged)
                AdjustmentRow(label: "Sunrise", value: Binding(
                    get: { settings.adjustmentSunrise },
                    set: { settings.adjustmentSunrise = $0 }
                ), onChange: notifyPrayerSettingsChanged)
                AdjustmentRow(label: "Dhuhr", value: Binding(
                    get: { settings.adjustmentDhuhr },
                    set: { settings.adjustmentDhuhr = $0 }
                ), onChange: notifyPrayerSettingsChanged)
                AdjustmentRow(label: "Asr", value: Binding(
                    get: { settings.adjustmentAsr },
                    set: { settings.adjustmentAsr = $0 }
                ), onChange: notifyPrayerSettingsChanged)
                AdjustmentRow(label: "Maghrib", value: Binding(
                    get: { settings.adjustmentMaghrib },
                    set: { settings.adjustmentMaghrib = $0 }
                ), onChange: notifyPrayerSettingsChanged)
                AdjustmentRow(label: "Isha", value: Binding(
                    get: { settings.adjustmentIsha },
                    set: { settings.adjustmentIsha = $0 }
                ), onChange: notifyPrayerSettingsChanged)
            } header: {
                Text("Minute corrections")
            } footer: {
                Text("Add or subtract minutes per prayer. Useful if your local times differ slightly from the calculation.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.waqtuBackground)
        .padding()
    }

    private func notifyPrayerSettingsChanged() {
        NotificationCenter.default.post(name: Notification.Name("prayerTimeSettingsChanged"), object: nil)
    }
}

// MARK: - Adjustment Row (stepper for -60 to +60)
struct AdjustmentRow: View {
    let label: LocalizedStringKey
    @Binding var value: Int
    var onChange: (() -> Void)?

    var body: some View {
        HStack {
            Text(label)
                .frame(width: 70, alignment: .leading)
            Spacer()
            HStack(spacing: 8) {
                Button("-") {
                    value = max(-60, value - 1)
                    onChange?()
                }
                .buttonStyle(.bordered)
                .frame(width: 28)
                .disabled(value <= -60)
                Text(verbatim: "\(value >= 0 ? "+" : "")\(value)")
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.waqtuPrimary)
                    .frame(width: 36, alignment: .center)
                Button("+") {
                    value = min(60, value + 1)
                    onChange?()
                }
                .buttonStyle(.bordered)
                .frame(width: 28)
                .disabled(value >= 60)
            }
        }
    }
}

// MARK: - General Settings Tab
struct GeneralSettingsTab: View {
    @Bindable var settings: AppSettings
    var viewModel: AppViewModel?
    @State private var showCalendarExplanation = false
    @State private var showRemoveWaqtuEventsAlert = false
    @State private var calendarManager = CalendarManager()
    @State private var calendarsGroupedBySource: [(source: EKSource, calendars: [EKCalendar])] = []

    var body: some View {
        Form {
            Section {
                Toggle("Enable Overlay", isOn: $settings.overlayEnabled)
                Text("Show a full-screen notification when it's time for prayer.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                if settings.overlayEnabled {
                    Picker("Theme", selection: $settings.overlayTheme) {
                        Text("Dark").tag("dark")
                        Text("Light").tag("light")
                    }
                    .pickerStyle(.menu)
                    Text("Choose a dark or light appearance for the prayer overlay.")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)

                    HStack {
                        Text("Duration")
                        Spacer()
                        Text("\(settings.overlayDuration) min")
                            .foregroundColor(.waqtuPrimary)
                            .monospacedDigit()
                        Slider(value: Binding(
                            get: { Double(settings.overlayDuration) },
                            set: { settings.overlayDuration = Int($0) }
                        ), in: 5...15, step: 1)
                        .frame(width: 120)
                        .tint(.waqtuPrimary)
                    }
                    Text("How long the overlay stays visible (5–15 minutes).")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)

                    Toggle("Play Adhan sound", isOn: $settings.overlayPlayAdhanSound)
                    Text("Play the Adhan when the overlay appears.")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)

                    Button("Test Overlay") { showTestOverlay() }
                        .buttonStyle(.bordered)
                        .tint(.waqtuPrimary)
                }

                Divider()
                    .padding(.vertical, 4)

                Toggle("Reminder notifications", isOn: $settings.reminderNotificationEnabled)
                    .onChange(of: settings.reminderNotificationEnabled) { _, _ in
                        viewModel?.rescheduleReminderNotifications()
                    }
                Text("Notify you before each prayer (e.g. \"Asr in 5 minutes\").")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                if settings.reminderNotificationEnabled {
                    Picker("Notify before", selection: $settings.reminderMinutesBefore) {
                        Text("5 minutes").tag(5)
                        Text("10 minutes").tag(10)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                    }
                    .pickerStyle(.menu)
                    .onChange(of: settings.reminderMinutesBefore) { _, _ in
                        viewModel?.rescheduleReminderNotifications()
                    }
                }
            } header: {
                Text("Prayer Reminders")
            }

            CalendarProtectionSection(
                settings: settings,
                calendarsGroupedBySource: calendarsGroupedBySource,
                hasCalendarAccess: viewModel?.calendarManager.hasAccess ?? false,
                isRefreshingCalendarAccess: viewModel?.isRefreshingCalendarAccess ?? false,
                onEnableFirstTime: {
                    if !settings.hasSeenCalendarProtectionExplanation {
                        showCalendarExplanation = true
                    }
                    viewModel?.requestCalendarAccessAndRegenerate {
                        calendarsGroupedBySource = (viewModel?.calendarManager ?? calendarManager).calendarsGroupedBySource()
                    }
                },
                onRefreshCalendarAccess: {
                    viewModel?.refreshCalendarAccess {
                        calendarsGroupedBySource = (viewModel?.calendarManager ?? calendarManager).calendarsGroupedBySource()
                    }
                },
                onRemoveAllWaqtuEvents: {
                    showRemoveWaqtuEventsAlert = true
                }
            )

            Section {
                Toggle("Launch at Login", isOn: $settings.launchAtLogin)
                    .onChange(of: settings.launchAtLogin) { _, enabled in
                        if !AppDelegate.applyLaunchAtLogin(enabled) {
                            settings.launchAtLogin = false
                        }
                    }
                Text("Start JoyoSukmo automatically when you log in.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)
            } header: {
                Text("Startup")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.waqtuBackground)
        .padding()
        .onAppear {
            // On macOS 14+, EventKit returns no calendars until we've requested full access. Request first, then refresh the list.
            let manager = viewModel?.calendarManager ?? calendarManager
            if let viewModel {
                viewModel.requestCalendarAccessForListing {
                    calendarsGroupedBySource = manager.calendarsGroupedBySource()
                }
            } else {
                Task {
                    try? await manager.requestAccess()
                    await MainActor.run {
                        calendarsGroupedBySource = manager.calendarsGroupedBySource()
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Re-request access and refresh list when user returns (e.g. after granting in System Settings)
            Task {
                try? await (viewModel?.calendarManager ?? calendarManager).requestAccess()
                await MainActor.run {
                    calendarsGroupedBySource = (viewModel?.calendarManager ?? calendarManager).calendarsGroupedBySource()
                }
            }
        }
        .alert("Calendar Protection", isPresented: $showCalendarExplanation) {
            Button("OK") {
                settings.hasSeenCalendarProtectionExplanation = true
            }
        } message: {
            Text("JoyoSukmo will create daily prayer blocks in your calendar so you appear busy during prayer times. Events are recreated every day to match changing prayer times.")
        }
        .alert("Remove All JoyoSukmo Events?", isPresented: $showRemoveWaqtuEventsAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Remove All", role: .destructive) {
                viewModel?.removeAllWaqtuEvents()
            }
        } message: {
            Text("This will delete all prayer block events created by JoyoSukmo from your calendar. Your other events are not affected.")
        }
    }

    private func showTestOverlay() {
        if let viewModel {
            viewModel.showTestOverlay()
        } else {
            let testWindow = OverlayWindow(
                prayerName: .maghrib,
                durationMinutes: settings.overlayDuration,
                playAdhanSound: settings.overlayPlayAdhanSound,
                onDismiss: {}
            )
            testWindow.makeKeyAndOrderFront(nil)
        }
    }
}

// MARK: - Calendar Protection Section
struct CalendarProtectionSection: View {
    @Bindable var settings: AppSettings
    let calendarsGroupedBySource: [(source: EKSource, calendars: [EKCalendar])]
    let hasCalendarAccess: Bool
    var isRefreshingCalendarAccess: Bool = false
    let onEnableFirstTime: () -> Void
    var onRefreshCalendarAccess: (() -> Void)?
    let onRemoveAllWaqtuEvents: () -> Void

    private var selectedCalendarTitle: String {
        if settings.calendarProtectionCalendarId.isEmpty { return String(localized: "Default") }
        let allCalendars = calendarsGroupedBySource.flatMap(\.calendars)
        return allCalendars.first(where: { $0.calendarIdentifier == settings.calendarProtectionCalendarId })?.title ?? String(localized: "Default")
    }

    var body: some View {
        Section {
            Toggle("Block calendar during prayer", isOn: Binding(
                get: { settings.calendarProtectionEnabled },
                set: { newValue in
                    settings.calendarProtectionEnabled = newValue
                    if newValue { onEnableFirstTime() }
                }
            ))
            Text("Create daily busy blocks for each prayer so Outlook and Teams show you as busy. Events are recreated every day.")
                .font(.caption)
                .foregroundColor(.waqtuMuted)

            if settings.calendarProtectionEnabled {
                let hasCalendars = !calendarsGroupedBySource.flatMap(\.calendars).isEmpty
                let effectiveAccess = hasCalendarAccess || hasCalendars
                HStack(spacing: 6) {
                    Image(systemName: effectiveAccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(effectiveAccess ? .waqtuPrimary : .waqtuGold)
                    Text(effectiveAccess ? String(localized: "Calendar access granted") : String(localized: "Calendar access denied — enable in System Settings → Privacy & Security → Calendars"))
                        .font(.caption)
                        .foregroundColor(effectiveAccess ? .waqtuMuted : .waqtuGold)
                }
                if !effectiveAccess {
                    Button("Open Calendar Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.waqtuPrimary)
                    Text("If System Settings already shows Full Access, toggle JoyoSukmo off then on to refresh. Restart Mac if it still fails.")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)
                }
                if let onRefresh = onRefreshCalendarAccess {
                    Button {
                        onRefresh()
                    } label: {
                        HStack {
                            if isRefreshingCalendarAccess {
                                ProgressView()
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "arrow.clockwise.circle.fill")
                            }
                            Text("Refresh calendar access")
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.waqtuPrimary)
                    .disabled(isRefreshingCalendarAccess)
                    Text("Re-request full access and reload calendars. Use if your Outlook or other calendars don't appear. If they still don't show, quit and reopen JoyoSukmo.")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)
                }
                HStack {
                    Text("Block duration")
                    Spacer()
                    Text("\(settings.calendarBlockDuration) min")
                        .foregroundColor(.waqtuPrimary)
                        .monospacedDigit()
                    Slider(value: Binding(
                        get: { Double(settings.calendarBlockDuration) },
                        set: { settings.calendarBlockDuration = Int($0) }
                    ), in: 10...20, step: 1)
                    .frame(width: 120)
                    .tint(.waqtuPrimary)
                }
                .onChange(of: settings.calendarBlockDuration) { _, _ in
                    NotificationCenter.default.post(name: Notification.Name("calendarProtectionSettingsChanged"), object: nil)
                }
                Text("Length of each prayer block (10–20 minutes).")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Toggle("Add 5 min reminder", isOn: $settings.calendarProtectionReminder)
                    .onChange(of: settings.calendarProtectionReminder) { _, _ in
                        NotificationCenter.default.post(name: Notification.Name("calendarProtectionSettingsChanged"), object: nil)
                    }
                Text("Alert 5 minutes before each prayer block.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                HStack {
                    Text("Start before prayer")
                    Spacer()
                    Text("\(settings.calendarPreBufferMinutes) min")
                        .foregroundColor(.waqtuPrimary)
                        .monospacedDigit()
                    Slider(value: Binding(
                        get: { Double(settings.calendarPreBufferMinutes) },
                        set: { settings.calendarPreBufferMinutes = Int($0) }
                    ), in: 0...10, step: 1)
                    .frame(width: 120)
                    .tint(.waqtuPrimary)
                }
                .onChange(of: settings.calendarPreBufferMinutes) { _, _ in
                    NotificationCenter.default.post(name: Notification.Name("calendarProtectionSettingsChanged"), object: nil)
                }
                Text("Block your calendar this many minutes before each prayer for wudu and preparation.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                Menu {
                    Button("Default") {
                        settings.calendarProtectionCalendarId = ""
                        NotificationCenter.default.post(name: Notification.Name("calendarProtectionSettingsChanged"), object: nil)
                    }
                    ForEach(calendarsGroupedBySource, id: \.source.sourceIdentifier) { group in
                        Section(header: Text(group.source.title)) {
                            ForEach(group.calendars, id: \.calendarIdentifier) { cal in
                                Button(cal.title) {
                                    settings.calendarProtectionCalendarId = cal.calendarIdentifier
                                    NotificationCenter.default.post(name: Notification.Name("calendarProtectionSettingsChanged"), object: nil)
                                }
                            }
                        }
                    }
                } label: {
                    HStack {
                        Text("Calendar")
                        Spacer()
                        Text(selectedCalendarTitle)
                            .foregroundColor(.waqtuMuted)
                    }
                }
                .onChange(of: settings.calendarProtectionCalendarId) { _, _ in
                    NotificationCenter.default.post(name: Notification.Name("calendarProtectionSettingsChanged"), object: nil)
                }

                Button("Remove all JoyoSukmo events from calendar", role: .destructive) {
                    onRemoveAllWaqtuEvents()
                }
                .font(.caption)
            }
        } header: {
            Text("Calendar Protection")
        }
    }
}

// MARK: - Location Settings Tab
struct LocationSettingsTab: View {
    @Bindable var settings: AppSettings
    var viewModel: AppViewModel?

    var body: some View {
        Form {
            Section {
                Toggle("Auto-detect Location", isOn: $settings.autoDetectLocation)
                Text("Use your Mac's location for accurate prayer times.")
                    .font(.caption)
                    .foregroundColor(.waqtuMuted)

                if settings.autoDetectLocation, let vm = viewModel {
                    Button {
                        vm.refreshLocation()
                    } label: {
                        HStack {
                            if vm.isRefreshingLocation {
                                ProgressView()
                                    .scaleEffect(0.7)
                            } else {
                                Image(systemName: "location.circle.fill")
                            }
                            Text("Locate Me")
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.waqtuPrimary)
                    .disabled(vm.isRefreshingLocation)
                    Text("Refresh your current location for accurate prayer times.")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)
                }
            } header: {
                Text("Location Source")
            }

            if !settings.autoDetectLocation {
                Section {
                    HStack {
                        Text("Latitude")
                            .frame(width: 80, alignment: .leading)
                        TextField("", value: $settings.manualLatitude, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 120)
                    }
                    HStack {
                        Text("Longitude")
                            .frame(width: 80, alignment: .leading)
                        TextField("", value: $settings.manualLongitude, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 120)
                    }
                    Button("Apply Location") {
                        NotificationCenter.default.post(name: Notification.Name("locationChanged"), object: nil)
                    }
                    .buttonStyle(.bordered)
                    .tint(.waqtuPrimary)
                } header: {
                    Text("Manual Coordinates")
                } footer: {
                    Text("Enter coordinates if auto-detect is unavailable. Example: Mecca 21.4225, 39.8262")
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(Color.waqtuBackground)
        .padding()
    }
}

// MARK: - About Settings Tab
struct AboutSettingsTab: View {
    /// Days left in the direct-download build's local trial (0: none; always 0 in the Mac App Store build).
    var localTrialDaysRemaining: Int = 0
    /// An active Mac App Store subscription on this Mac (MAS build).
    var hasStoreSubscription: Bool = false
    /// Premium on the signed-in Waqtu account (e.g. a subscription bought on the phone).
    var hasAccountPremium: Bool = false
    var onCheckForUpdates: (() -> Void)?
    var onResetWaqtu: (() -> Void)?
    @State private var showResetConfirmation = false

    private var versionString: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return String(localized: "Version \(short) (\(build))")
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image("AppLogo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 80, height: 80)
            Text(verbatim: "JoyoSukmo")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.waqtuText)
            Text("Prayer times for your day")
                .font(.system(size: 14))
                .foregroundColor(.waqtuMuted)

            Text(versionString)
                .font(.system(size: 12))
                .foregroundColor(.waqtuMuted)

            accessBadge

            if let onCheck = onCheckForUpdates {
                Button("Check for Updates…", action: onCheck)
                    .buttonStyle(.bordered)
                    .tint(.waqtuPrimary)
            }

            Button {
                if let url = URL(string: "https://getwaqtu.com") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Text(verbatim: "getwaqtu.com")
                    .font(.system(size: 13))
                    .foregroundColor(.waqtuPrimary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 12) {
                Text(AppSettings.quranicQuote)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.waqtuText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Text(AppSettings.quranicReference)
                    .font(.system(size: 13))
                    .foregroundColor(.waqtuGold)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
            .background(Color.waqtuDark.opacity(0.4))
            .cornerRadius(12)

            if let onReset = onResetWaqtu {
                VStack(alignment: .leading, spacing: 8) {
                    Button("Reset JoyoSukmo", role: .destructive) {
                        showResetConfirmation = true
                    }
                    .buttonStyle(.bordered)
                    Text("Clears all settings and calendar events, then quits. Use to fix calendar access issues. Your subscription is not affected.")
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)

                    DisclosureGroup("Clean uninstall (manual)") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("1. Quit JoyoSukmo")
                            Text("2. Drag JoyoSukmo from Applications to Trash")
                            Text("3. Delete: ~/Library/Preferences/dat.waqtu.plist")
                            Text("4. System Settings → Privacy & Security → Calendars → remove JoyoSukmo")
                            Text("5. Restart Mac (clears calaccessd state)")
                        }
                        .font(.caption)
                        .foregroundColor(.waqtuMuted)
                        .padding(.top, 4)
                    }
                    .font(.caption)
                }
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Color.waqtuBackground)
        .alert("Reset JoyoSukmo?", isPresented: $showResetConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Reset & Quit", role: .destructive) {
                onResetWaqtu?()
            }
        } message: {
            Text("All settings will be reset to defaults, JoyoSukmo events will be removed from your calendar, and the app will quit. Your subscription is not affected. Reopen JoyoSukmo to start fresh.")
        }
    }

    @ViewBuilder
    private var accessBadge: some View {
        if hasStoreSubscription {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.waqtuPrimary)
                Text("Premium via the Mac App Store")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.waqtuText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.waqtuDark.opacity(0.6))
            .cornerRadius(8)
        } else if hasAccountPremium {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.waqtuPrimary)
                Text("Premium via your JoyoSukmo account")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.waqtuText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.waqtuDark.opacity(0.6))
            .cornerRadius(8)
        } else if localTrialDaysRemaining > 0 {
            Text("\(localTrialDaysRemaining) days left in trial")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.waqtuGold)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.waqtuDark.opacity(0.6))
                .cornerRadius(8)
        }
    }
}
