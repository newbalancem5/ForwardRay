<div align="center">

# ForwardRay

**A fast, resilient v2ray / sing-box desktop client for macOS & Windows.**

Built with Flutter. Powered by [sing-box](https://github.com/SagerNet/sing-box).

![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS-5B6CFF)
![Flutter](https://img.shields.io/badge/Flutter-3.44%2B-02569B?logo=flutter)
![Core](https://img.shields.io/badge/core-sing--box%201.11-2BBF6A)
![Style](https://img.shields.io/badge/architecture-Clean%20%2B%20Cubit-orange)

<img src="assets/app_image/app_img.png" alt="ForwardRay" width="760" />

</div>

---

## ✨ Highlights

- **Zero setup.** On first launch ForwardRay downloads the pinned `sing-box` core automatically, verifies its SHA-256 checksum, and validates execution with rollback safety.
- **System Proxy & full TUN mode.** Switch between zero-prompt OS System Proxy and full network-level **TUN** mode (`auto_route`, `strict_route`, IPv4 + IPv6, DNS hijacking) to capture helper processes and CLI tools that ignore OS proxy settings.
- **Per-app VPN & routing profiles.** Match macOS `.app` bundles (including child helpers like `Helper` / `language_server`) and Windows executables, inspect live per-app routes, run helper-process diagnostics, and switch between **All apps**, **Work**, **Browser**, **Games**, or custom profiles.
- **Resilient connection lifecycle.** Explicit `connecting` / `disconnecting` / `reconnecting` states, real tunnel internet reachability checks, automatic reconnect with backoff (`1/2/5/10/30s`) and cancellation, backup server failover, macOS sleep/wake & Wi-Fi recovery, **Kill Switch**, and safe restoration of pre-existing OS proxy settings.
- **Servers & subscriptions.** Import `vless://`, `vmess://`, `trojan://`, `ss://` links from clipboard, files, QR-code images, or base64 subscriptions with duplicate detection, search, favorites, sorting, bounded parallel real-protocol latency tests, auto-select fastest server, scheduled subscription updates, and quota/expiry display.
- **Diagnostics & security.** Built-in IPv4 / IPv6 / DNS / exit-country checker, OS Keychain / Windows DPAPI secret storage, random Clash API secret, log sanitization & rotation, owner-only `config.json` permissions, single-instance guard, global hotkey (`⌘⇧V`), system notifications, and secret-free settings backup.
- **Polished desktop UX.** Clean Material 3 UI, live speed chart, compact mini-window mode, Dock integration on macOS and live tray stats on Windows, light & dark themes, **English & Russian**.

## 🧩 How it works

ForwardRay drives the **sing-box** core as a managed process in either mode:

```
System Proxy mode:
  Flutter UI ──config.json──▶ sing-box (mixed-in) ◀── OS system proxy (backed up & restored)

TUN mode:
  Flutter UI ──config.json──▶ sing-box (tun-in + mixed-in) ◀── OS routes & DNS (auto_route + strict_route)
```

- **macOS:** `networksetup` with exact pre-connect snapshot restoration, `NWPathMonitor` + `NSWorkspace` sleep/wake hooks, `pf` anchor Kill Switch, Keychain storage, and CoreImage QR decoding.
- **Windows:** WinINET registry with backup/restore, WinTUN + Windows Firewall Kill Switch, and DPAPI secret storage.

## 🚀 Getting started

### Download

Grab the latest build from the [**Releases**](../../releases) page:

- **macOS** — `ForwardRay-macos.dmg` → open → drag **ForwardRay** into Applications.
- **Windows** — `ForwardRay-windows-setup.exe` → run the installer (or use the portable `ForwardRay-windows-portable.zip`).

Then: open the app → it fetches the core automatically → add a server (link, file, QR image, or subscription) → press connect.

> **macOS note:** the release uses an ad hoc signature and has no Apple notarization. TUN mode requests administrator permission once per session.

### Antigravity on macOS

In **Routes**, choose **System Proxy** and **Only selected apps**, then add Antigravity. Connect before opening Antigravity. If it is already open, quit and relaunch it.

When macOS cannot identify the originating process, ForwardRay includes TCP port 443 traffic for three exact API hosts in the selected traffic: `daily-cloudcode-pa.googleapis.com`, `aicode.googleapis.com` and `jetski-webchannel.googleapis.com`. This can also include requests from other unidentified apps to those hosts. The fallback is inactive in TUN mode and when Antigravity is excluded.

### Build from source

```bash
flutter pub get
flutter gen-l10n
flutter run -d macos      # or: flutter run -d windows
```

Requires Flutter 3.44+. The `sing-box` core is downloaded at runtime, or you can point to a local binary in **Settings → Core**.

## 🏗️ Architecture

Canonical **Clean Architecture**, feature-first, **Cubit** (`flutter_bloc`) for state and **get_it** for dependency injection.

```
lib/
├─ app/                     # MaterialApp, app shell, compact mode, tray & window
├─ core/                    # theme, security (Keychain, sanitizer, perms), storage, DI, logger
├─ l10n/                    # ARB files + generated localizations (en, ru)
└─ features/<feature>/
   ├─ domain/               # entities · repository interfaces · use cases
   ├─ data/                 # models (JSON mappers) · data sources · repository impls
   └─ presentation/         # cubit (+ state, monitors) · pages · widgets
```

Features: `connection` (lifecycle / TUN / Kill Switch / diagnostics / traffic), `proxy` (servers / protocol ping / QR & file import), `subscriptions` (quota / scheduler), `settings` (routing profiles / per-app diagnostics / backup).

## 🤖 CI/CD

GitHub Actions ([`.github/workflows`](.github/workflows)):

- **`ci.yml`** — `flutter analyze` + unit & widget tests on every push / PR.
- **`release.yml`** — push a tag `v*` to build macOS & Windows bundles and attach them to a GitHub Release:

```bash
git tag -a v1.0.6 -m "Release v1.0.6"
git push origin v1.0.6
```

## 📦 The sing-box core

ForwardRay does **not** bundle the core in this repository. It downloads the pinned
`sing-box` release from the official [SagerNet/sing-box](https://github.com/SagerNet/sing-box/releases)
on first run. `sing-box` is licensed under **GPLv3** — keep that in mind if you choose to
bundle the binary into your own distributables.

## 📄 License

The ForwardRay application code is released under the **MIT License** (see `LICENSE`).
