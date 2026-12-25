import Quickshell

ShellRoot {
    ControlCenter {}
    LazDrop {}
    Spotlight {}
    EmojiPicker {}
    Dock { id: dockC; genie: genieC }
    SettingsApp {}
    MissionControl {}
    Switcher {}
    Launchpad {}
    HotCorners {}
    NotificationCenter { wg: widgetsC }
    TopBar {}
    OSD {}
    Screenshot {}
    Lock {}
    Widgets { id: widgetsC }
    CalendarApp {}
    Calculator {}
    NotesApp {}
    MessagesApp {}
    RemindersApp {}
    ClockApp {}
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
    GameMode {}
    CursorShake {}
    TileMenu {}
    WinLights {}
    TitleBars {}
    BtPair {}
    PowerDialog {}
    Welcome {}
    Notch {}
    SoftwareUpdate {}
}
