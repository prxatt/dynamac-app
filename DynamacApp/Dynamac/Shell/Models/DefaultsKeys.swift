//
//  DefaultsKeys.swift
//  Dynamac — every UserDefaults-backed setting declared by the shell.
//
//  The key strings are a public contract with users' existing preferences:
//  never rename one. Keys owned by other modules are hosted here only because the
//  suite is declared in one place.
//

import CoreGraphics
import Defaults
import Foundation

extension Defaults.Keys {
    // MARK: General
    static let menubarIcon = Key<Bool>("menubarIcon", default: false)
    static let showOnAllDisplays = Key<Bool>("showOnAllDisplays", default: false)
    static let automaticallySwitchDisplay = Key<Bool>("automaticallySwitchDisplay", default: true)
    static let releaseName = Key<String>("releaseName", default: DynamacBrand.releaseName)

    // MARK: Behaviour
    static let minimumHoverDuration = Key<TimeInterval>("minimumHoverDuration", default: 0.15)
    static let enableHaptics = Key<Bool>("enableHaptics", default: true)
    static let openNotchOnHover = Key<Bool>("openNotchOnHover", default: true)
    static let playLaunchSoundOnSystemBoot = Key<Bool>("playLaunchSoundOnSystemBoot", default: false)
    /// Kernel boot time of the last launch stinger, so it plays once per boot.
    static let lastLaunchSoundBootIdentifier = Key<Double>("lastLaunchSoundBootIdentifier", default: 0)
    /// Agents panel: every open agent window/tab (on) or one row per app (off).
    static let agentPreviewAllTabs = Key<Bool>("agentPreviewAllTabs", default: true)
    static let agentPreviewShowCursor = Key<Bool>("agentPreviewShowCursor", default: true)
    static let agentPreviewShowClaude = Key<Bool>("agentPreviewShowClaude", default: true)
    static let agentPreviewShowCodex = Key<Bool>("agentPreviewShowCodex", default: true)
    static let extendHoverArea = Key<Bool>("extendHoverArea", default: false)
    static let notchHeightMode = Key<WindowHeightMode>("notchHeightMode", default: .matchRealNotchSize)
    static let nonNotchHeightMode = Key<WindowHeightMode>("nonNotchHeightMode", default: .matchMenuBar)
    static let nonNotchHeight = Key<CGFloat>("nonNotchHeight", default: 32)
    static let notchHeight = Key<CGFloat>("notchHeight", default: 32)
    static let showOnLockScreen = Key<Bool>("showOnLockScreen", default: false)
    static let hideFromScreenRecording = Key<Bool>("hideFromScreenRecording", default: false)

    // MARK: Appearance
    static let showEmojis = Key<Bool>("showEmojis", default: false)
    static let showMirror = Key<Bool>("showMirror", default: false)
    static let mirrorShape = Key<MirrorShapeEnum>("mirrorShape", default: .rectangle)
    static let settingsIconInNotch = Key<Bool>("settingsIconInNotch", default: true)
    static let lightingEffect = Key<Bool>("lightingEffect", default: true)
    static let enableShadow = Key<Bool>("enableShadow", default: true)
    static let cornerRadiusScaling = Key<Bool>("cornerRadiusScaling", default: true)
    static let showNotHumanFace = Key<Bool>("showNotHumanFace", default: false)
    static let tileShowLabels = Key<Bool>("tileShowLabels", default: false)
    static let showCalendar = Key<Bool>("showCalendar", default: true)
    static let hideCompletedReminders = Key<Bool>("hideCompletedReminders", default: true)
    /// Stored under a legacy key string that predates the three-way choice.
    static let sliderColor = Key<SliderColorEnum>("sliderUseAlbumArtColor", default: .white)
    static let playerColorTinting = Key<Bool>("playerColorTinting", default: true)
    static let useMusicVisualizer = Key<Bool>("useMusicVisualizer", default: true)
    static let customVisualizers = Key<[CustomVisualizer]>("customVisualizers", default: [])
    static let selectedVisualizer = Key<CustomVisualizer?>("selectedVisualizer", default: nil)

    // MARK: Gestures
    static let enableGestures = Key<Bool>("enableGestures", default: true)
    static let closeGestureEnabled = Key<Bool>("closeGestureEnabled", default: true)
    static let gestureSensitivity = Key<CGFloat>("gestureSensitivity", default: 200)

    // MARK: Media
    static let coloredSpectrogram = Key<Bool>("coloredSpectrogram", default: true)
    static let enableSneakPeek = Key<Bool>("enableSneakPeek", default: false)
    static let sneakPeekStyles = Key<SneakPeekStyle>("sneakPeekStyles", default: .standard)
    static let waitInterval = Key<Double>("waitInterval", default: 3)
    static let showShuffleAndRepeat = Key<Bool>("showShuffleAndRepeat", default: false)
    static let enableLyrics = Key<Bool>("enableLyrics", default: false)
    static let lyricsOfferHidden = Key<Bool>("lyricsOfferHidden", default: false)
    static let nowPlayingOnly = Key<Bool>("nowPlayingOnly", default: true)
    /// Keeps the agents panel open beside Now Playing whenever an agent app is running.
    static let agentsAlwaysVisible = Key<Bool>("agentsAlwaysVisible", default: false)
    static let musicControlSlots = Key<[MusicControlButton]>(
        "musicControlSlots",
        default: MusicControlButton.defaultLayout
    )
    static let musicControlSlotLimit = Key<Int>(
        "musicControlSlotLimit",
        default: MusicControlButton.defaultLayout.count
    )
    static let mediaController = Key<MediaControllerType>("mediaController", default: defaultMediaController)

    /// Apple Music when the system Now Playing interface is deprecated, otherwise Now Playing.
    static var defaultMediaController: MediaControllerType {
        MusicManager.shared.isNowPlayingDeprecated ? .appleMusic : .nowPlaying
    }

    // MARK: Battery (opt-in)
    static let showPowerStatusNotifications = Key<Bool>("showPowerStatusNotifications", default: false)
    static let showBatteryIndicator = Key<Bool>("showBatteryIndicator", default: false)
    static let showBatteryPercentage = Key<Bool>("showBatteryPercentage", default: false)
    static let showPowerStatusIcons = Key<Bool>("showPowerStatusIcons", default: false)

    // MARK: Weather
    static let weatherEnabled = Key<Bool>("weatherEnabled", default: false)
    static let weatherFahrenheit = Key<Bool>("weatherFahrenheit", default: false)
    static let weatherPlaceName = Key<String>("weatherPlaceName", default: "")
    static let weatherManualLatitude = Key<Double?>("weatherManualLatitude", default: nil)
    static let weatherManualLongitude = Key<Double?>("weatherManualLongitude", default: nil)

    // MARK: Agents and collapsed status
    /// Claude Code context window: "auto", "200K" or "1M".
    static let claudeContextWindow = Key<String>("claudeContextWindow", default: "auto")
    static let collapsedStatusWings = Key<Bool>("collapsedStatusWings", default: true)
    static let collapsedNextEventCue = Key<Bool>("collapsedNextEventCue", default: true)
    /// A brief low-battery alert at 20%, 10% and 5% while on battery.
    static let collapsedLowBatteryAlert = Key<Bool>("collapsedLowBatteryAlert", default: true)

    // MARK: Downloads
    static let enableDownloadListener = Key<Bool>("enableDownloadListener", default: true)
    static let enableSafariDownloads = Key<Bool>("enableSafariDownloads", default: true)
    static let selectedDownloadIndicatorStyle = Key<DownloadIndicatorStyle>(
        "selectedDownloadIndicatorStyle",
        default: .progress
    )
    static let selectedDownloadIconStyle = Key<DownloadIconStyle>(
        "selectedDownloadIconStyle",
        default: .onlyAppIcon
    )

    // MARK: HUD
    static let hudReplacement = Key<Bool>("hudReplacement", default: false)
    static let inlineHUD = Key<Bool>("inlineHUD", default: false)
    static let enableGradient = Key<Bool>("enableGradient", default: false)
    static let systemEventIndicatorShadow = Key<Bool>("systemEventIndicatorShadow", default: false)
    static let systemEventIndicatorUseAccent = Key<Bool>("systemEventIndicatorUseAccent", default: false)
    static let showOpenNotchHUD = Key<Bool>("showOpenNotchHUD", default: true)
    static let showOpenNotchHUDPercentage = Key<Bool>("showOpenNotchHUDPercentage", default: true)
    static let showClosedNotchHUDPercentage = Key<Bool>("showClosedNotchHUDPercentage", default: false)
    static let optionKeyAction = Key<OptionKeyAction>("optionKeyAction", default: .openSettings)

    // MARK: Shelf
    static let dynamacShelf = Key<Bool>("dynamacShelf", default: true)
    static let openShelfByDefault = Key<Bool>("openShelfByDefault", default: false)
    static let shelfTapToOpen = Key<Bool>("shelfTapToOpen", default: true)
    static let quickShareProvider = Key<String>("quickShareProvider", default: "AirDrop")
    static let copyOnDrag = Key<Bool>("copyOnDrag", default: false)
    static let autoRemoveShelfItems = Key<Bool>("autoRemoveShelfItems", default: false)
    /// Probes only the physical housing for drags from other apps.
    static let expandedDragDetection = Key<Bool>("expandedDragDetection", default: true)

    // MARK: Calendar
    static let calendarSelectionState = Key<CalendarSelectionState>("calendarSelectionState", default: .all)
    static let hideAllDayEvents = Key<Bool>("hideAllDayEvents", default: false)
    static let hideHolidays = Key<Bool>("hideHolidays", default: false)
    static let showFullEventTitles = Key<Bool>("showFullEventTitles", default: false)
    static let autoScrollToNextEvent = Key<Bool>("autoScrollToNextEvent", default: true)
    static let calendarWeekStart = Key<WeekStartDay>("calendarWeekStart", default: .sunday)

    // MARK: Fullscreen
    static let hideNotchOption = Key<HideNotchOption>("hideNotchOption", default: .nowPlayingOnly)

    // MARK: Advanced
    static let useCustomAccentColor = Key<Bool>("useCustomAccentColor", default: false)
    static let customAccentColorData = Key<Data?>("customAccentColorData", default: nil)
    static let hideTitleBar = Key<Bool>("hideTitleBar", default: true)
    static let meetingProgressStyle = Key<MeetingProgressStyle>("meetingProgressStyle", default: .ring)
    /// Occurrences the user removed in Dynamac that the calendar itself won't delete (invitations, read-only feeds).
    static let hiddenCalendarItemIDs = Key<[String]>("hiddenCalendarItemIDs", default: [])
    static let didClearLegacyURLCacheV1 = Key<Bool>("didClearLegacyURLCache_v1", default: false)
}
