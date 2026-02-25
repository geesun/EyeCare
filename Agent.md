# EyeCare - Agent Guide

## Project Overview

EyeCare is a macOS menubar application that reminds users to take regular breaks to protect their eyes. It runs as a background accessory app (no Dock icon) and lives entirely in the system menu bar. Built with SwiftUI and targeting macOS, the app uses a timer-based state machine to schedule long and short rest periods, displays full-screen overlay windows during breaks, and supports multi-monitor setups.

## Tech Stack

- **Language**: Swift
- **UI Framework**: SwiftUI (with some AppKit/Cocoa for window management and system integration)
- **Build System**: Xcode (xcodeproj), built via `xcodebuild`
- **Minimum Target**: macOS (see project settings; uses `MenuBarExtra` which requires macOS 13+)
- **License**: BSD-3-Clause

## Architecture

### Entry Point

- [`EyeCareApp.swift`](EyeCare/EyeCareApp.swift) - The `@main` app struct. Renders a `MenuBarExtra` with a status icon and countdown text. Delegates to `AppDelegate` for lifecycle setup and instantiates the core `EyeCareManager`.

### Core Logic

- [`EyeCareManager.swift`](EyeCare/EyeCareManager.swift) - The central `ObservableObject` that drives the entire app. Manages a state machine (`EyeCareAppState`: normal, inShortRest, inLongRest, pause, stop), runs a 1-second main timer, handles idle detection via global/local `NSEvent` monitors, monitors screen lock events, schedules short and long rest windows, and updates the menu bar status text.

### Configuration

- [`AppConfigManager.swift`](EyeCare/AppConfigManager.swift) - Singleton that persists all user settings to `UserDefaults`. Covers rest intervals, durations, activity detection thresholds, and display preferences.

### UI Components

- [`EyeCareMenuView.swift`](EyeCare/EyeCareMenuView.swift) - The SwiftUI view rendered inside the menubar popover. Contains all user-facing settings: toggles, pickers for intervals/durations, and buttons to open background and quotes configuration windows.
- [`RestView.swift`](EyeCare/RestView.swift) - Full-screen overlay displayed during rest periods. Shows a countdown timer, progress bar, optional inspirational quote, and a skip button. Supports custom background images with a dark overlay for text readability.
- [`BackgroundConfigView.swift`](EyeCare/BackgroundConfigView.swift) - Configuration UI for selecting custom background images (up to 8 slots).
- [`QuotesConfigWindow.swift`](EyeCare/QuotesConfigWindow.swift) - Configuration window for managing custom inspirational quotes.

### Managers

- [`BackgroundImageManager.swift`](EyeCare/BackgroundImageManager.swift) - Singleton that loads background images from a local `background/` directory (bg0.jpg through bg7.jpg). Falls back to an image from the system `/Library/Desktop Pictures` directory, then to a programmatically generated gradient.
- [`QuotesManager.swift`](EyeCare/QuotesManager.swift) - Singleton that manages inspirational quotes. Loads defaults per locale, supports user-customized quotes stored in a local file, and provides random quote selection.

### Localization

- [`LocalizedStrings.swift`](EyeCare/LocalizedStrings.swift) - Defines a `String.localized` extension and a `LocalizedStrings` struct for type-safe access to all localized strings.
- [`en.lproj/Localizable.strings`](EyeCare/en.lproj/Localizable.strings) - English translations.
- [`zh-Hans.lproj/Localizable.strings`](EyeCare/zh-Hans.lproj/Localizable.strings) - Simplified Chinese translations.
- [`zh-Hant.lproj/Localizable.strings`](EyeCare/zh-Hant.lproj/Localizable.strings) - Traditional Chinese translations.

### App Lifecycle

- [`AppDelegate.swift`](EyeCare/AppDelegate.swift) - Sets the app activation policy to `.accessory` (hides from Dock) and prevents termination on last window close.

## Key Patterns

- **Singleton managers**: `AppConfigManager.shared`, `QuotesManager.shared`, `BackgroundImageManager.shared` are all singletons accessed throughout the app.
- **ObservableObject + @Published**: `EyeCareManager` uses `@Published` properties that drive SwiftUI updates in the menu view.
- **State machine**: The `EyeCareAppState` enum governs app behavior. State transitions are handled in `handleAppStateChange()`.
- **Guard on load**: Settings properties use a `isLoadingSettings` guard to prevent writing back to `UserDefaults` during initial load.
- **Debug mode**: `EyeCareManager` has a `isDebugMode` flag with shortened intervals for development testing.

## Directory Structure

```
EyeCare/
  EyeCareApp.swift            # App entry point
  AppDelegate.swift            # NSApplicationDelegate
  EyeCareManager.swift         # Core timer and state logic
  AppConfigManager.swift       # UserDefaults persistence
  EyeCareMenuView.swift        # Menubar settings UI
  RestView.swift               # Full-screen rest overlay
  BackgroundConfigView.swift   # Background image config UI
  BackgroundImageManager.swift # Background image loading
  QuotesConfigWindow.swift     # Quotes config UI
  QuotesManager.swift          # Quotes loading and selection
  LocalizedStrings.swift       # Localization helpers
  Info.plist                   # App metadata
  Assets.xcassets/             # App icons and status bar icon
  en.lproj/                    # English strings
  zh-Hans.lproj/               # Simplified Chinese strings
  zh-Hant.lproj/               # Traditional Chinese strings
EyeCare.xcodeproj/            # Xcode project
screenshots/                   # README screenshots
tools/
  build.sh                     # Release build + DMG packaging script
  icon_convert.sh              # Icon asset generation
```

## Building

The project builds with standard Xcode tooling:

```bash
# Release build + DMG
./tools/build.sh
```

This runs `xcodebuild` with the Release configuration, strips quarantine attributes, and packages the result into a DMG.

## Coding Guidelines

- **Copyright header**: Every Swift file starts with the BSD-3-Clause copyright block attributed to Qixiang Xu.
- **Comments**: Internal comments are written in Chinese. Keep this convention when modifying existing code.
- **MARK annotations**: Use `// MARK: -` to organize code sections within files.
- **Localization**: All user-facing strings must go through the localization system. Add keys to all three `.lproj/Localizable.strings` files and reference them via `LocalizedStrings` or `"key".localized`.
- **Configuration changes**: When adding new user settings, add the key and default value in `AppConfigManager`, expose a `@Published` property in `EyeCareManager`, and wire up the UI in `EyeCareMenuView`.
- **No third-party dependencies**: The project uses only Apple frameworks. Keep it that way unless there is a strong reason to add a dependency.
