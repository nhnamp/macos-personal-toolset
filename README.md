<p align="center"><img src="docs/images/screenshots/icon.png" width="128" alt="Toolset icon"></p>

# macOS Personal Toolset

A personal set of small macOS tools in one menu bar app, **Toolset**. It replaces four separate apps with one process, one Accessibility permission, and one login item.

A feature that is off is never started, so it costs no CPU, no observers, and no timers.

| Feature | What it does | Replaces |
|---------|--------------|----------|
| [HiDPI](#hidpi) | Sharp text on external displays, with the HiDPI sizes that macOS hides | BetterDisplay |
| [Window Switcher](#window-switcher) | ⌥ Tab switches between the windows of the frontmost app, on all Spaces | OptionTab |
| [Mouse](#mouse) | Smooth scrolling and an inverted direction for a mouse wheel, and trackpad actions for held mouse buttons | Mac Mouse Fix |
| [Keyboard Lock](#keyboard-lock) | Hold ⌘⇧L to lock the keyboard while you clean it | KeyboardCleanTool |

Fan control (Macs Fan Control) is not in Toolset. It needs a root helper to write the SMC, so it stays a separate app.

## Menu bar

The menu contains **Settings…** and **Quit Toolset**. Press ⌘⌥F for Quick Folders or ⌘⌥S for Sessions.

## Features

### HiDPI
Toolset adds the hidden HiDPI modes of an external display and selects your size at launch and each time the display connects.


### Window Switcher
⌥ Tab opens a list of the windows of the frontmost app, most recent first. Release ⌥ to focus the selected window. ⌘ Tab still switches apps. Each window shows its app icon.

<img src="docs/images/screenshots/switcher.png" width="600" alt="Window Switcher panel">


### Mouse
A mouse wheel glides instead of jumps, and its direction can be the opposite of the trackpad. The glide moves the content one step on each refresh of the display, and its length is Short, Medium, or Long. The trackpad and the Magic Mouse do not change. The scroll speed in System Settings still applies.


Hold the middle, back, or forward button for 0.3 s to start a trackpad action: Mission Control, App Exposé, Show Desktop, Apps, Previous Space, Next Space, or Look Up (the word under the pointer). A short click and a drag still work as before. A button with an action sends its click when you release it.


### Keyboard Lock
Hold ⌘⇧L for 3 seconds. A ring shows the progress, and a release before 3 seconds cancels the lock.

<img src="docs/images/screenshots/hold.png" width="360" alt="Hold indicator">

While the keyboard is locked, every display is dark and shows a lock. Click the lock, and the keyboard unlocks after 3 seconds.

<img src="docs/images/screenshots/lock.png" width="500" alt="Lock screen">


Limits: the power / Touch ID key still works, and Toolset cannot lock while a password field is active (Secure Input). Toolset takes ⌘⇧L from all apps, for example from the Safari sidebar shortcut.

### General


## Requirements
- macOS 14 or later (tested on macOS 27, Apple silicon)
- Xcode or the Swift 6 command line tools
- Optional: an Apple Development signing identity, so the Accessibility permission stays after a rebuild

## Build and install
```bash
./build.sh --install
```
This builds `Toolset.app`, copies it to `/Applications`, and opens it. Then turn on **Toolset** in **System Settings > Privacy & Security > Accessibility**.

- `./build.sh` builds only, into `build/`.
- `./build.sh --run` builds and opens the copy in `build/`.

## Private APIs
Some features use private macOS functions: SkyLight for Spaces and windows (Window Switcher), CoreGraphics display modes (HiDPI), and the Dock notifications that open Mission Control, App Exposé, Show Desktop, and Apps (Mouse). A macOS update can remove them. Toolset checks each function before it uses it, and stops only the part that needs it.

## Project layout
```
Sources/
  ToolsetCore/      shared services: Accessibility helpers, focus tracker, display watcher, login item
  ToolsetApp/       the menu bar app, the Settings window, the feature registry
  HiDPI/  WindowSwitcher/  Mouse/  KeyboardLock/
Resources/Toolset/  Info.plist and the app icon
Icon/               the script that draws the app icon
docs/images/        screenshots for this README
```
Each feature is one library target that conforms to `ToolsetFeature`. A new feature is one new target and one line in the feature list of `AppDelegate`.

