A native macOS kiosk browser for focused practice sessions.

### New in 1.1.1

Updated app icon: a minimal, asymmetric cat with a playful wink on a flat, near-black square background.

### Included features

- The first allowlisted website now opens when a session starts.
- A first-run wizard sets up websites and optionally imports Chrome session cookies for those domains. Choose a Chrome profile and approve macOS access when prompted. Passwords and passkeys aren’t imported; some sites may still require a fresh sign-in.
- Reopen the wizard from **Kiosk Browser → Import Chrome Logins…** outside a session.
- Borderless WebKit browser with the menu bar and Dock hidden.
- Centered URL bar, editable keyboard shortcuts, and permitted-domain controls.
- Persistent logins and zoom, optional session timer, and optional Command-Tab lock.

### Download and install

1. Download the **universal.dmg** asset below. It supports **Apple Silicon and Intel Macs running macOS 14 or later**.
2. Open the DMG and drag **Kiosk Browser** to **Applications**.
3. Open the app from Applications.

This release is **ad-hoc signed and not notarized by Apple**. macOS may block its first launch because the developer cannot be verified. If you trust this download, follow [Apple's instructions for allowing an individual app](https://support.apple.com/en-us/102445). You do not need to disable Gatekeeper globally.

Use **⌘,** to customize shortcuts, **⌘L** for the URL bar, and **⌘⌥⇧E** to end a session. Enable macOS Focus to silence notifications. Authenticated AAMC/UWorld exam flows have not been verified.

`SHA256SUMS.txt` contains the download checksum. The source-code ZIP and TAR archives are for developers; download the DMG to install the app.
