<p align="center"><img src="docs/images/screenshots/icon.png" width="128" alt="Toolset icon"></p>

# macOS Personal Toolset

Toolset is a macOS menu bar app for external displays, workspace animations, mouse controls, keyboard cleaning, folder shortcuts, reusable messages, and floating notes.

[Download Toolset for Apple silicon](https://github.com/nhnamp/macos-personal-toolset/releases/latest)

| Feature | What it does | Shortcut |
| --- | --- | --- |
| [HiDPI](#hidpi) | Selects a HiDPI resolution for an external display | |
| [Workspace Motion](#workspace-motion) | Adjusts Dock, Mission Control, and Spaces animations | |
| [Mouse](#mouse) | Smooths wheel scrolling and assigns actions to held mouse buttons | |
| [Keyboard Lock](#keyboard-lock) | Temporarily blocks keystrokes while you clean the keyboard | Hold ⌘⇧L |
| [App Launcher](#app-launcher) | Opens apps, calculates, converts currencies and translates | ⌘ Space |
| [Clipboard History](#clipboard-history) | Previews and pastes recent text and images | ⌘⇧V |
| [Quick Folders](#quick-folders) | Searches saved folders and opens them in Finder | ⌘⌥F |
| [Quick Messages](#quick-messages) | Searches and pastes saved prompts | ⌘⌥M |
| [Notes](#notes) | Opens a local Markdown note and restores pinned windows | ⌘⌥N |

## Getting started

1. Download and unzip the release, move `Toolset.app` to `/Applications`, then open it. Version 0.8.0 requires macOS 26 or later on Apple silicon. It is ad-hoc signed and unnotarized, so macOS may block opening the download.
2. Click the Toolset menu bar icon and choose **Settings…**. Use **General** to configure Start at Login and check Accessibility access.
3. Enable Accessibility in **System Settings → Privacy & Security → Accessibility** to use Mission Control and Spaces gestures, Mouse, or Keyboard Lock.

<img src="docs/images/screenshots/settings_general.png" width="720" alt="General settings with Accessibility access and Start at Login">

The menu bar offers quick actions for enabled features, **Settings…** and **Quit Toolset**. The screenshots use example folders and display settings. Older screenshots may show features removed from this version.

## Features

### HiDPI

Choose a HiDPI resolution for an external display in Settings. Toolset reapplies the selection at launch and when the display reconnects.

<img src="docs/images/screenshots/settings_hidpi.png" width="720" alt="HiDPI settings for an example external display">

### Mouse

Choose **Short**, **Medium**, or **Long** wheel smoothing and optionally reverse the wheel direction independently of the trackpad. The macOS scroll speed setting still applies.

Assign an action to holding the middle, back, or forward button for about 0.3 seconds. Available actions include Mission Control, App Exposé, Show Desktop, Apps, Previous Space, Next Space, and Look Up. Short clicks and drags are still supported.

<img src="docs/images/screenshots/settings_mouse.png" width="720" alt="Mouse settings for scroll smoothing, direction, and held button actions">

### Workspace Motion

Choose **Off**, **Low**, **Medium**, or **High** independently for Dock, Mission Control, and Spaces. For an auto-hiding Dock, Low through High remove the reveal delay and set the slide speed. Off restores the previous Dock timing.

On macOS 27, Mission Control and Spaces shorten the native trackpad animation after lift-off. Space swipes use the display under the pointer, including full-screen Spaces.

<img src="docs/images/screenshots/settings_workspace_motion.png" width="520" alt="Workspace Motion settings with segmented controls for Dock, Mission Control, and Spaces">

### Keyboard Lock

Hold **⌘⇧L** for three seconds or click **Lock Now** in Settings. The progress ring shows when the lock will engage. Release the shortcut early to cancel.

<img src="docs/images/screenshots/settings_keyboard_lock.png" width="720" alt="Keyboard Lock settings with the Lock Now button">
<img src="docs/images/screenshots/hold.png" width="360" alt="Progress ring while holding Command Shift L">

Once locked, the displays dim. Click the lock and wait three seconds to restore keyboard input. The power and Touch ID key remain available. macOS Secure Input can prevent the lock from starting.

<img src="docs/images/screenshots/lock.png" width="500" alt="Dark keyboard lock overlay showing the unlock control">

### Global shortcuts

In Settings, choose a letter from A–Z for Notes, Quick Folders or Quick Messages. Each shortcut uses ⌘⌥ and a unique letter. Changes apply immediately. **Reset to Default** restores the shortcut listed above. Existing Quick Messages choices are preserved.

### App Launcher

Press ⌘ Space and type part of an application name. Use the arrow keys to select an app and Return to open it. If another app or Spotlight uses the shortcut, release it there and choose **Retry Shortcut** in Toolset settings.

Type an expression such as `(1200 + 350) * 1.08`, `15% of 2500`, `2^8` or `sqrt(81)`. Press Return to copy an answer.

Use `$100` or `100 USD` for VND, or specify a pair such as `2m VND to USD`. Only currency codes go to Frankfurter. Toolset caches reference rates for 24 hours.

Use `tr good morning` or `tr xin chào` to translate between English and Vietnamese on device. Add a target code as in `tr ja good morning` or `tr fr hello`. Apple may ask you to download a language pack.

### Clipboard History

Enable Clipboard History in Settings. Allow clipboard access when prompted and grant Accessibility for automatic pasting. Press ⌘⇧V, select a copy with the arrow keys, and press Return to paste it into the previous app. The selected item becomes the current clipboard. Escape closes the panel.

Toolset keeps up to 100 distinct text and image entries for seven days in `~/Library/Application Support/Toolset/Clipboard`. Expired entries are removed while Toolset runs or at next launch. Copies marked concealed or transient are skipped. Unmarked secrets can be stored in readable files. Use **Clear History** before disabling recording if you want to remove saved entries immediately.

### Quick Folders

In Settings, use **Add → Folders…** or drop folders from Finder onto a group. Click a star to pin a folder. Drag to move a folder between groups or reorder it in Manual mode. Double-click its name to edit it.

<img src="docs/images/screenshots/settings_quick_folders.png" width="520" alt="Quick Folders settings with pins and groups">

Press **⌘⌥F** to open or close the panel. Search by name, group or path. Vietnamese searches also work without diacritics. Use the arrow keys and **Return** to open in Finder. **⌘1–9** opens a pinned folder by its displayed number. **⌘C** copies the saved path if no search text is selected. **⌘,** opens folder settings.

<img src="docs/images/screenshots/quick_folders.png" width="560" alt="Quick Folders with pinned shortcuts and a selected path">

The panel closes when you open a folder, press **Esc**, or switch focus.

### Quick Messages

Press **⌘⌥M** in a text field to search saved messages by name, keywords, group or content. Vietnamese searches work without accents. Use **↑↓** to preview and **Return** to insert plain text without sending it. **⌘C** copies instead when no search text is selected. **Esc** closes the launcher.

Use **⌘N** to create a message, **⌘E** to edit and **⌘S** to save. **⌘,** opens Settings to duplicate, reorder, delete, star or transfer messages. The first nine starred messages in library order get **⌘1–9**. Other messages appear by recent use. Messages are stored locally. JSON exports include full text and usage dates. Import adds new IDs and skips existing ones.

**Direct Insert** uses Accessibility to insert at the cursor or replace selected text without accessing the clipboard. When the field rejects direct insertion, **Restore Clipboard** temporarily pastes through ⌘V and restores the previous clipboard after 0.8 seconds unless you copied something else. Clipboard managers may record the temporary prompt. If Accessibility is unavailable, focus changes or the result is uncertain, check the field before using ⌘C to copy manually. If the shortcut is unavailable, change it in Settings or use the menu bar.

### Notes

Press **⌘⌥N** to bring back your last note or start writing. Press again to hide it. A pinned note stays visible when focus returns to the previous app. Notes work without Accessibility. If the shortcut is taken, use the Toolset menu.

<img src="docs/images/screenshots/notes.png" width="420" alt="Pinned note with a Markdown heading and checklist">

- **⌘N** creates a separate note. **⌘W** closes the window and keeps its contents.
- **⌘O** or **⇧⌘F** opens the library. Search titles and text with or without Vietnamese diacritics. **⌘F** searches the active note.
- **⇧⌘P** keeps the window on top. Use the options menu to favorite a note, select a color or show it on all desktops. Pinning and favorites are independent.
- Type `# ` or `## ` for headings. **⌘Return** adds or toggles a Markdown checkbox. **⌘+**, **⌘−** and **⌘0** adjust or reset the font size.
- **⌘,** opens Notes settings. Pinned windows reopen at launch by default.

Toolset saves plain UTF-8 Markdown in `~/Library/Application Support/Toolset/Notes/Documents/`. Window settings are stored alongside that directory in JSON files. Notes are local, with no built-in cloud sync or encryption. Back up the entire Notes directory and close the note before editing it externally. To undo deletion, open **Recently Deleted**, select an item and choose **Restore**. Items older than 30 days are removed when browsing the trash.

## Build from source

Requires macOS 26 or later, Swift 6 and a macOS 26 or newer SDK. Tests use Swift Testing, which is included in recent standalone Command Line Tools. The build script can select the installed 26.5 SDK if standalone command line tools lack SwiftUI macros.

```bash
./build.sh           # Build into build/Toolset.app
./build.sh --run     # Build and launch
./build.sh --install # Build, copy to /Applications, and launch
./build.sh --test    # Run the Swift Testing suite
```

An Apple Development signing identity is optional for local builds and helps macOS retain the Accessibility grant across rebuilds.

### macOS compatibility

HiDPI, Workspace Motion, and some mouse actions rely on private macOS APIs. Availability can change with macOS updates.
