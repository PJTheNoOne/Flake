// Quickshell entry point: every shell surface is instantiated here.
import Quickshell

ShellRoot {
    Launcher {
        id: launcher
    }
    Bar {
        launcherOpen: launcher.isOpen
    }
    ReloadPopup {}
    Notifications {}
}
