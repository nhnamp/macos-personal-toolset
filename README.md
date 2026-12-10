<p align="center"><img src="docs/images/screenshots/icon.png" width="128" alt="Toolset icon"></p>

# macOS Personal Toolset

Toolset is a macOS menu bar app for external displays, window switching, workspace animations, mouse controls, keyboard cleaning, folder shortcuts, and coding sessions.

[Download Toolset for Apple silicon](https://github.com/nhnamp/macos-personal-toolset/releases/latest)

| Feature | What it does | Shortcut |
| --- | --- | --- |
| [HiDPI](#hidpi) | Selects a HiDPI resolution for an external display | |
| [Window Switcher](#window-switcher) | Cycles through the current app’s windows | ⌥ Tab |
| [Workspace Motion](#workspace-motion) | Adjusts Dock, Mission Control, and Spaces animations | |
| [Mouse](#mouse) | Smooths wheel scrolling and assigns actions to held mouse buttons | |
| [Keyboard Lock](#keyboard-lock) | Temporarily blocks keystrokes while you clean the keyboard | Hold ⌘⇧L |
| [Quick Folders](#quick-folders) | Searches saved folders and opens them in Finder | ⌘⌥F |
| [Sessions](#sessions) | Tracks local Claude Code and Codex desktop sessions | ⌘⌥S |

## Getting started

1. Download and unzip the release, move `Toolset.app` to `/Applications`, then open it. The release is signed with an Apple Development identity and is unnotarized.
2. Click the Toolset menu bar icon and choose **Settings…**. Use **General** to configure Start at Login and check Accessibility access.
3. Enable Accessibility in **System Settings → Privacy & Security → Accessibility** to use Window Switcher, Workspace Motion, Mouse, or Keyboard Lock.

<img src="docs/images/screenshots/settings_general.png" width="720" alt="General settings with Accessibility access and Start at Login">

The menu bar menu contains **Settings…** and **Quit Toolset**. The screenshots use example folders, sessions, and display settings.

## Features

### HiDPI

Choose a HiDPI resolution for an external display in Settings. Toolset reapplies the selection at launch and when the display reconnects.

<img src="docs/images/screenshots/settings_hidpi.png" width="720" alt="HiDPI settings for an example external display">

### Window Switcher

Hold **⌥** and press **Tab** to show the frontmost app’s windows in recent order. Press **Tab** again to move through the list, then release **⌥** to focus the selected window. The list can include windows from other Spaces when the required macOS APIs are available.

<img src="docs/images/screenshots/settings_window_switcher.png" width="720" alt="Window Switcher settings and shortcut">
<img src="docs/images/screenshots/switcher.png" width="600" alt="Window Switcher listing three Finder windows">

### Mouse

Choose **Short**, **Medium**, or **Long** wheel smoothing and optionally reverse the wheel direction independently of the trackpad. The macOS scroll speed setting still applies.

Assign an action to holding the middle, back, or forward button for about 0.3 seconds. Available actions include Mission Control, App Exposé, Show Desktop, Apps, Previous Space, Next Space, and Look Up. Short clicks and drags are still supported.

<img src="docs/images/screenshots/settings_mouse.png" width="720" alt="Mouse settings for scroll smoothing, direction, and held button actions">

### Workspace Motion

Choose **Off**, **Low**, **Medium**, or **High** independently for Dock, Mission Control, and Spaces. For an auto-hiding Dock, Low through High remove the reveal delay and set the slide speed. Off restores the previous Dock timing.

On macOS 27, Mission Control and Spaces shorten the native trackpad animation after lift-off. Space swipes use the display under the pointer, including full-screen Spaces.

<img src="docs/images/screenshots/settings_workspace_motion.png" width="700" alt="Workspace Motion settings with four-step sliders for Dock, Mission Control, and Spaces">

### Keyboard Lock

Hold **⌘⇧L** for three seconds or click **Lock Now** in Settings. The progress ring shows when the lock will engage. Release the shortcut early to cancel.

<img src="docs/images/screenshots/settings_keyboard_lock.png" width="720" alt="Keyboard Lock settings with the Lock Now button">
<img src="docs/images/screenshots/hold.png" width="360" alt="Progress ring while holding Command Shift L">

Once locked, the displays dim. Click the lock and wait three seconds to restore keyboard input. The power and Touch ID key remain available. macOS Secure Input can prevent the lock from starting.

<img src="docs/images/screenshots/lock.png" width="500" alt="Dark keyboard lock overlay showing the unlock control">

### Quick Folders

In Settings, choose **Add Folder** to pick a folder using the macOS folder picker. Give it a display name and assign it to a group. Use the **More** menus to edit, rename, or remove folders and groups. Sort folders manually or alphabetically.

<img src="docs/images/screenshots/settings_quick_folders.png" width="720" alt="Quick Folders settings with example Work and Personal groups">

Press **⌘⌥F** from any app. Start typing to find a folder by name, group, or path. Use the arrow keys and **Return**, or click a result, to open it in Finder.

<img src="docs/images/screenshots/quick_folders.png" width="660" alt="Quick Folders launcher with a focused search field and grouped results">

Press **⌘⌥F** and type a name or path, or use the group filter to narrow the list. Use the arrow keys to select a folder and press **Return** to open it in Finder.

### Sessions

View local coding sessions from the Claude Code and Codex desktop apps. Toolset groups sessions by app and project. Use a session’s menu to customize its group.

- **Running** and **Waiting for you** show elapsed time.
- **Recently completed** sessions leave the list after two hours. Use the checkmark to mark one done immediately.

<img src="docs/images/screenshots/settings_sessions.png" width="720" alt="Sessions settings showing running, waiting, and recently completed example sessions">

Press **⌘⌥S** to search sessions. Click a session or select it and press **Return** to open it in Claude or Codex when a desktop link is available. Session monitoring reads local activity and does not require Accessibility.

<img src="docs/images/screenshots/sessions.png" width="660" alt="Sessions launcher showing grouped Claude Code and Codex sessions">

Both quick panels close when you open an item, press **Esc**, or switch focus. The panels have no title bar controls and stay out of the Dock and Mission Control.

## Build from source

Requires macOS 14 or later and Xcode or the Swift 6 command line tools.

```bash
./build.sh           # Build into build/Toolset.app
./build.sh --run     # Build and launch
./build.sh --install # Build, copy to /Applications, and launch
swift test           # Run the test suite
```

An Apple Development signing identity is optional for local builds and helps macOS retain the Accessibility grant across rebuilds.

### macOS compatibility

HiDPI, cross-Space window switching, and some mouse actions rely on private macOS APIs. Availability can change with macOS updates.
