import Quickshell

ShellRoot {
    ControlCenter {}
    LazDrop {}
    Spotlight {}
    EmojiPicker {}
    Dock { id: dockC; genie: genieC }
    SettingsApp {}
    MissionControl { dock: dockC }
    Switcher {}
    Launchpad {}
    HotCorners {}
    NotificationCenter { wg: widgetsC }
    TopBar {}
    OSD {}
    Screenshot {}
    Markup {}
    Lock {}
    Widgets { id: widgetsC }
    CalendarApp {}
    Calculator {}
    NotesApp {}
    MessagesApp {}
    RemindersApp { id: remindersC }
    ClockApp { id: clockC }
    WeatherApp {}
    ActivityMonitor {}
    PreviewApp {}
    PhotosApp {}
    PickerWindow {}
    QuickLookWindow {}
    BackupsApp {}
    ScreenTimeLimit {}
    DesktopIcons { widgets: widgetsC }
    FilesApp {}
    StoreApp {}
    AboutApp {}
    AboutComputer {}
    AirPods {}
    Sori {}
    Genie { id: genieC; dock: dockC }
    Arrange {}
    StageStrip {}
    RevealZone {}
    GameMode {}
    CursorShake {}
    TileMenu {}
    WinLights {}
    TitleBars {}
    BtPair {}
    PowerDialog {}
    ForceQuit { dock: dockC }
    Welcome {}
    Notch { ck: clockC; rm: remindersC }
    SoftwareUpdate {}
}
