# ITC Desktop

A lightweight, native Windows desktop application wrapper for browsing `https://inthecrack.com/`, built with **React + Tauri v2** (React/TypeScript frontend + Tauri v2 / Microsoft Edge WebView2).

---

## Features

- **Distraction-Free Frameless Window**: Custom React titlebar with native window controls (Minimize, Maximize/Restore, Close), integrated navigation controls (Back, Forward, Reload, Home), and an address bar with a Domain Guard indicator.
- **Multi-Webview Isolation**: Uses Tauri v2's multi-webview architecture to host the local React toolbar UI (`toolbar` webview) separately from the remote site (`content` webview), preventing CSS/JS collisions and keeping Tauri IPC isolated from remote content.
- **Strict Domain & Popup Guard**: Tauri v2 `on_navigation` and `on_new_window` filters keep all browsing strictly within `inthecrack.com` and `*.inthecrack.com`, blocking third-party redirects and external popups (with an activity log drawer in the toolbar).
- **Persistent Session & Cookie Storage**: Configures a dedicated WebView2 user data directory (`%LOCALAPPDATA%\itc-desktop\webview-data`) with a consistent desktop User-Agent so logins, cookies, and player settings survive restarts.
- **Built-in Productivity & Privacy Controls**:
  - **Bookmarks Manager**: Save, browse, and remove bookmarked pages persisted in `localStorage`.
  - **Quick Search & Autocomplete**: Site-scoped search bar with debounced suggestions.
  - **Safety Blur Filter & Dark/Light Themes**: One-click privacy blur toggle and theme switcher.
  - **18+ Age Gate Verification**: Persistent age confirmation modal.

---

## Architecture

```text
+-------------------------------------------------------------------+
| Main Window (Frameless, decorations: false, resizable: true)      |
| +---------------------------------------------------------------+ |
| | Child Webview: "toolbar" (React UI - 40px height)             | |
| | [Back] [Forward] [Reload] [Home]    ITC Desktop   [_] [□] [X] | |
| +---------------------------------------------------------------+ |
| +---------------------------------------------------------------+ |
| | Child Webview: "content" (Remote: https://inthecrack.com/)    | |
| | - Guarded by on_navigation & on_new_window (*.inthecrack.com) | |
| | - Persistent storage in <AppLocalData>/webview-data           | |
| | - No Tauri IPC / __TAURI__ exposure                           | |
| +---------------------------------------------------------------+ |
+-------------------------------------------------------------------+
```

---

## Project Structure

```text
ITC Desktop/
├── .agents/
│   └── skills/
│       ├── tauri-wrapper-builder/   # Implementation runbook & Tauri v2 reference
│       └── build-and-verify/        # Automated lint, security & build checks
├── src/                             # React + TypeScript Toolbar Frontend
│   ├── index.html                   # Vite HTML entry point
│   ├── main.tsx                     # React root mount
│   ├── App.tsx                      # Custom titlebar & navigation React component
│   └── App.css                      # Titlebar styles & drag-region rules
├── src-tauri/                       # Tauri v2 Desktop Core
│   ├── Cargo.toml                   # Tauri v2 dependencies
│   ├── tauri.conf.json              # App metadata, bundle & window config
│   ├── capabilities/
│   │   └── default.json             # Least-privilege IPC scoped to "toolbar"
│   └── src/
│       ├── main.rs                  # Binary entry point
│       └── lib.rs                   # Multi-webview setup, IPC & domain guards
├── AGENTS.md                        # Project rules & agent guidelines
├── README.md                        # Project documentation
└── TODO.md                          # Implementation roadmap & task tracker
```

---

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Alt + Left` | Navigate Back |
| `Alt + Right` | Navigate Forward |
| `F5` / `Ctrl + R` | Reload Current Page |
| `Alt + Home` | Navigate to Home (`https://inthecrack.com/`) |
| `Alt + B` / `Ctrl + Shift + Space` | Trigger Boss Key Panic Mode (Blur, Mute & Minimize) |
| `F11` | Toggle Fullscreen |

---

## Prerequisites

1. **Rust Toolchain**: Stable Rust (`rustup`, `cargo`, `rustfmt`, `clippy`).
2. **Visual Studio C++ Build Tools**: Desktop development with C++ workload (Windows SDK & MSVC).
3. **Node.js / npm** (optional, if using Vite or `@tauri-apps/cli` via npm) or `cargo-tauri` (`cargo install tauri-cli@^2.0.0`).
4. **WebView2 Runtime**: Pre-installed on Windows 10/11.

---

## Development & Build Commands

### 1. Run in Development Mode
```powershell
npm run tauri dev
```

### 2. Verify Formatting, Lints & Security Capabilities
```powershell
pwsh -ExecutionPolicy Bypass -File ".\.agents\skills\build-and-verify\scripts\verify.ps1"
```

### 3. Build Production Installer (`.msi` / `.exe`)
```powershell
npm run tauri build
```
Production installers are output under `src-tauri/target/release/bundle/`.

---

## Security Model

- **Capability Scoping**: `src-tauri/capabilities/default.json` restricts window management (`minimize`, `toggle-maximize`, `close`, `start-dragging`) and custom navigation IPC commands exclusively to the `"toolbar"` webview.
- **Zero Remote IPC Access**: The `"content"` webview loading `https://inthecrack.com/` has no Tauri capabilities assigned and cannot invoke Rust commands or access local system APIs.
- **Navigation Whitelist**: Only `http`/`https` URLs matching `inthecrack.com` or `*.inthecrack.com` are permitted. External popups are denied via `NewWindowResponse::Deny`.

