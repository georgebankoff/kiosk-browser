# Kiosk Browser

<img src="Resources/AppIcon.png" alt="Kiosk Browser icon" width="96">

A native macOS practice browser built with Swift, AppKit, and WKWebView. No Electron, extensions, or third-party dependencies. Requires macOS 14 or later.

## Download

Download the **universal DMG** from the [latest release](https://github.com/georgebankoff/kiosk-browser/releases/latest). It supports Apple Silicon and Intel Macs. Open the DMG and drag **Kiosk Browser** to **Applications**.

Releases are currently **ad-hoc signed and not notarized by Apple**. macOS may block the first launch because the developer cannot be verified. If you trust the download, follow [Apple's instructions for allowing an individual app](https://support.apple.com/en-us/102445). Do not disable Gatekeeper globally. Each release includes a SHA-256 checksum.

## Run

To build from source, install the Xcode command-line tools (`xcode-select --install`) with Swift 6 or later.

```sh
./scripts/build-app.sh
open "dist/Kiosk Browser.app"
```

The build script creates an ad-hoc signed app for your current Mac’s architecture. To copy it to `~/Applications`, run `./scripts/install.sh`. `./scripts/build-dmg.sh` builds a universal app and packages it with an Applications shortcut, installation notes, and a SHA-256 checksum. Developer ID signing and Apple notarization are needed to avoid the unidentified-developer first-launch warning.

To publish a release, update the version and build number in `Resources/Info.plist`, update `RELEASE_NOTES.md`, then push a matching tag such as `v1.0.0`. GitHub Actions runs tests, builds the universal DMG, and publishes it on the repository's Releases page.

## Start a session

The first time you open the app, a wizard lets you choose websites and optionally import Chrome login sessions. You can skip import and sign in inside the app instead.

1. Set the permitted domains. `aamc.org` and `uworld.com` are included as examples; subdomains match automatically. **The first domain opens when you start the session**, and Command-Shift-H returns to it. Reorder the list to change the start website. When restrictions are off and the list is empty, a separate start-page field is available.
2. Optionally set a duration in minutes (0 is untimed) and prevent Command-Tab switching.
3. Choose **Start**. The browser covers the selected display with a borderless window. Other displays are covered in black while the app is active. The menu bar and Dock are hidden and disabled using AppKit presentation options, rather than macOS fullscreen.
4. Press **Command-Option-Shift-E**, then confirm **End session**, to return to setup. This exit remains available when app switching is disabled. Force Quit is not disabled.

When time expires, the session ends and returns to setup. Time continues while the app is inactive or the Mac sleeps; expiration is checked when it wakes. Settings, page zoom, cookies, and local storage persist between launches. Websites control their own cookie expiration and may require you to sign in again.

## Import Chrome sessions

Choose your websites in the wizard, then select **Choose profile…**. The picker opens Chrome’s data folder (`~/Library/Application Support/Google/Chrome`); choose your profile folder, typically `Default` or `Profile 1`. Click **Import** and approve any macOS access or **Chrome Safe Storage** Keychain prompt. If access is declined, retry or skip import. To repeat setup later, use **Kiosk Browser → Import Chrome Logins…** outside a session.

Import reads the chosen profile without modifying it and selects only cookies matching the listed domains and their subdomains, even if navigation restrictions are off. The encryption key is requested only when matching encrypted cookies need it. Cookie values and the key aren’t exported to plaintext files or logged. Imported cookies are written to this app’s persistent WebKit store, and the wizard reports how many WebKit accepted.

This imports **session cookies**, not saved passwords, passkeys, extensions, local storage, or a complete Chrome profile. Some websites require additional browser state or a fresh sign-in, and some session cookies expire when the app closes. Expired, partitioned, and unsupported cookies are skipped. The importer supports Chrome’s macOS `v10` encryption and cookie database versions 23–24, verifies the domain hash for version 24, and rejects unknown database formats. Real authenticated Chrome transfers have not been verified; automated import tests use synthetic profiles and keys.

Implementation references: [Chromium’s macOS key provider](https://github.com/chromium/chromium/blob/main/components/os_crypt/async/browser/keychain_key_provider.mm), [cookie database and domain integrity](https://github.com/chromium/chromium/blob/main/net/extras/sqlite/sqlite_persistent_cookie_store.cc), and [Apple’s WebKit cookie store](https://developer.apple.com/documentation/webkit/wkhttpcookiestore).

## Keyboard controls

Press **Command-comma** in setup or during a session to edit shortcuts. Click a shortcut, press the new key combination, then choose **Done**. Changes persist across launches; **Reset** restores the defaults. Shortcuts require Command, and conflicts and reserved macOS editing keys are rejected. Command-comma and the emergency exit Command-Option-Shift-E always remain available.

The URL bar opens in the center of the browser with the current address selected. Type a domain or HTTPS URL and press Return; Escape or a click outside dismisses it. Website restrictions still apply. These are the default bindings:

| Shortcut | Action |
| --- | --- |
| Command-comma | Edit shortcuts |
| Command-Option-Shift-E | Confirm ending the session |
| Command-L | Show the centered URL bar |
| Command-R | Reload |
| Command-[ / Command-] | Back / forward |
| Command-Shift-H | Open the configured start page |
| Command-Plus / Command-Minus | Zoom (50–300%) |
| Command-0 | Reset zoom |
| Command-Option-T | Show remaining time |
| Command-W | Close the current popup and return to its parent |

New-window links and login popups open as a stack of full-window WebKit views with no visible tabs. Popups share persistent storage and are subject to the same domain rules. Copy, paste, and normal webpage keyboard input work. Quit, hide, minimize, print, and new-window shortcuts are intercepted during sessions. The exit confirmation requires an explicit choice; Escape alone does not end the session.

## Site compatibility and limits

- The domain list restricts **top-level navigation**, redirects, and popups using exact host or dot-separated subdomain matching. Lookalikes such as `aamc.org.example.com` are rejected. Only HTTPS pages are supported; external app schemes and downloads are blocked.
- Embedded frames and subresources are not filtered: exam sites commonly use separate CDN, video, and authentication services. This is a practice tool, not a network firewall or secure proctoring system.
- Add any separate identity-provider domains used by your platform before signing in. A blocked navigation shows the requested address so you can update the list after exiting. Login integrations that require Safari or an external app may not work in embedded WebKit. AAMC/UWorld account flows have not been verified with authenticated accounts.
- Enable **macOS Focus** before starting to suppress notifications. Presentation options do not guarantee suppression of notification banners, system security prompts, Mission Control, or every OS gesture. No system preferences are modified.
- When app switching is allowed, switching away temporarily restores normal desktop presentation and hides the browser/black covers. Returning reapplies kiosk presentation. Your original presentation options are restored when the session ends.
- WebKit’s default persistent data store belongs to this app’s bundle identifier (`com.kioskbrowser.mac`). It does not share Safari’s cookies or passwords. Settings are saved in the app’s UserDefaults domain. No browsing data is sent to an app-owned server.

## Develop and verify

```sh
swift test --disable-xctest
./scripts/build-app.sh debug
```

The package separates domain validation and deadline logic into `KioskCore`, covered by Swift Testing tests (Swift 6 or later). `KioskBrowser` owns the AppKit lifecycle, setup screen, WebKit delegates, presentation restoration, and keyboard routing. The app build script invokes `swiftc` directly, so it does not need SwiftPM or XCTest.

The app icon is generated from vector drawing code in `scripts/generate-icon.swift`. Run `xcrun swift scripts/generate-icon.swift` from the repository root to regenerate the PNG and ICNS assets.

Manual acceptance checks on a Mac:

- Start a session; move the pointer to the top and bottom edges. Neither menu bar nor Dock should appear.
- Use Command-L to try an allowed subdomain and an unrelated domain. The latter should be blocked. Check the actual platform’s login, redirects, popups, and exam interface.
- Change zoom, exit, relaunch, and verify the zoom and platform login persist (subject to the site’s session policy).
- Try a one-minute session and sleep/wake; expiration should return to setup.
- Test Command-Tab with the optional lock both on and off. End with Command-Option-Shift-E, confirm the menu bar/Dock return, and check secondary displays after connecting or removing a monitor.
