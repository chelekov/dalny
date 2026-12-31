# Handoff — Дальний (Dalny)

Кратко: клиент удалённого стола для macOS 12 и новее (Intel и Apple Silicon). Протокол — RDP к xrdp, не VNC. Серверная сторона, на которую рассчитаны профили картинки, — Ubuntu с XFCE и штатным xrdp 0.9.24. Сборка — GitHub Actions. Исследование: `docs/rdp-best-practices.md`.

## Goal

A self-contained macOS remote-desktop app. The `.app` embeds FreeRDP and OpenSSL. Nothing else is installed on the Mac.

The app name is **Дальний** (bundle id `app.dalny.client`, executable `Dalny`). In-app updates read GitHub Releases for the public repo `chelekov/dalny` and do not require a token.

## Requirements

### Machine and protocol

- Target: macOS 12 or later, Intel and Apple Silicon. Deployment target **macOS 12.0**. The CI binary is **universal x86_64+arm64**. A `workflow_dispatch` input can build x86_64 only. Every bundled dylib uses the same architectures and the same minimum OS.
- Protocol is RDP to xrdp. Typing must not drop letters in Russian or English.

### Product

- Native AppKit app. FreeRDP and OpenSSL are built from source and bundled. No Homebrew and no XQuartz on the machine that runs the app.
- Server list: name, host, port, username. Add, edit, duplicate (without secrets or certificate), delete, connect on double-click. First launch shows an onboarding hint card with «Добавить сервер» and a hint banner if launched outside `/Applications`. No hardcoded servers or credentials.
- The editor opens with name (optional; defaults to the address), address, user, one password, and a graphics profile. SSH user, host, and port default to the same user, the same address, and 22. The desktop port defaults to 3389. SSH uses that password until a key is installed, then switches to the key. A separate SSH password, ports, screen size, and the other checkboxes sit under **Дополнительно**. New servers default the screen to fit-to-window. Saved servers keep stored values.
- Passwords, SSH private keys, and the GitHub token live in the Keychain (`SecItem`). The write tries the data-protection keychain first. If that returns `errSecMissingEntitlement` (-34018) or `errSecParam`, it falls back to the legacy login keychain. Never in the repo, plist, or JSON. The real `OSStatus` is shown in the UI and in the copyable journal. Save commits text fields without requiring Return. Validation names the missing field.
- Graphics profiles: Economy, Balanced, Quality, Extreme economy (640x480, 8 bpp, no RemoteFX/NSCodec), plus fixed resolution, fit-to-window, or fullscreen. Stock xrdp 0.9.24 does not negotiate GFX or H.264. Profiles use RemoteFX, resolution, bits per pixel, and desktop-effect flags. Do not embed OpenH264 or FFmpeg.
- Bits per pixel stay stable per server. xrdp allocates a session per user and color depth. Changing 8/16/32 opens a different desktop. The editor and the extreme-economy switch warn about that.
- Auto-reconnect is app-level: detect a dead link, back off, read the Keychain again, rebuild the SSH tunnel, log in again. FreeRDP’s reconnect cookie is not enough on xrdp 0.9 and is disabled. Do not set `KillDisconnected=true` on the server.
- Clipboard is on by default: text (Unicode) and pictures both ways over `cliprdr`. Files are not supported.
- Keyboard: scancodes, US layout `0x00000409`, language switch on the remote session (XKB `grp:alt_shift_toggle`, layouts `us,ru`). The session window has an **RU/EN** button with the hint «Язык: ⌥ Option + ⇧ Shift» in the title bar (top right). Menu **Подключение → Переключить язык (RU/EN)**, shortcut ⌘⇧Space (⌃Space is the macOS input-source switch). Both send left Alt + left Shift press/release. The server setup keeps `us,ru` + `grp:alt_shift_toggle` alive across xrdp reconnects (see «Fixed in 1.0.9»). Physical Option+Shift is forwarded as LMENU+LSHIFT scancodes. Do not use Unicode keyboard mode with xrdp. The Mac input source should stay ABC/US while the session is focused. Command maps to Ctrl by default. ISO Mac keyboards swap grave and section.
- Russian UI.
- Export/import of one server entry without the password or private key. A certificate fingerprint may be included.
- Connection mode defaults to **Автоматически** (`connectMode: auto|ssh|direct`): for Tailscale (`100.64.0.0/10`, `*.ts.net`, `fd7a:115c:a1e0::/48`) and LAN addresses, probes direct RDP (3 s TCP timeout) first; then tries SSH tunnel by key, then SSH tunnel by password. Never picks direct automatically for a public address. Remembers the last working method in `connectMethod`. Old cards with explicit `sshEnabled: true` read as `ssh`. Local forward to `127.0.0.1` only. Secrets in the Keychain. Restart the tunnel on reconnect.
- Built-in SSH key generation, copy public key, and install-on-server. Host-key confirmation writes every key type into `~/Library/Application Support/Dalny/known_hosts`. Later `ssh` calls pass `-o UserKnownHostsFile="<that path>"` (the path contains a space, so it is quoted) and `-o StrictHostKeyChecking=yes`. A host-key failure is not reported as a rejected password. Certificate trust-on-first-use with a stored fingerprint and a blocking warning when it changes. Never `/cert:ignore`.
- No Terminal on the Mac for normal use. Logs are an in-app view with copy. README install steps use Finder and System Settings. The updater strips quarantine on the copy it installs.
- In-app updates. Tags `v*` publish a GitHub Release of `Dalny-macos.zip` on `chelekov/dalny`. Launch and **Проверить обновления** call the public Releases API with no token, offer **Обновить**, download the asset with `Accept: application/octet-stream`, check the zip, bundle id `app.dalny.client`, and `codesign --verify`, replace the app, and relaunch. A 403 that is a rate limit asks the user to retry later. **Настройки…** can store an optional token for a private fork; it is not required for the public repo and is never written to the log.
- Network loss never closes the session window (see «Added in 1.0.7»). A network change (including a VPN coming up or down) triggers a clean reconnect unless the live session proves it survived. TCP keepalives and SSH `ServerAliveInterval` detect a dead link. Status text says what is happening and why it failed. If a VPN sends all traffic through the same host, that host belongs on the VPN bypass list.
- README in Russian: install, usage, keyboard, graphics, network changes, and a short server-hardening section. Do not recommend `crypt_level=none`.

### CI

- Ubuntu job on every push: `bash -n` and a few static checks. It does not compile the app.
- macOS job only for tags `v*` and `workflow_dispatch`, on `macos-15-intel`, timeout 120 minutes. Default is universal. `workflow_dispatch` has an input to build x86_64 only.
- Concurrency group per ref, cancel in progress.
- A tag `v*` uploads artifact `Dalny-macos` and publishes a GitHub Release with `CFBundleShortVersionString` from the tag and `CFBundleVersion` from the Actions run number. A manual run uploads the artifact and does not replace the latest release.
- `scripts/verify-bundle.sh` checks the architectures that were requested, minos 12.x, no absolute non-system deps, and the clipboard channel.
- This file must stay free of personal details. `docs/rdp-best-practices.md` is the research note. Do not re-introduce GFX, Unicode keyboard mode, cookie-only reconnect, `macos-13`, or `/cert:ignore`.

## Architecture

```
src/main.m                 NSApplicationMain-style bootstrap
src/AppDelegate.m          Russian menus, server table, import/export, settings
src/Server.m               Server model. No secrets in the dictionary.
src/ServerStore.m          ~/Library/Application Support/Dalny/servers.json
src/Keychain.m             SecItem generic passwords, legacy fallback on -34018
src/DalnyLog.m             Copyable journal
src/Updater.m              GitHub Release check, verify, replace, relaunch
src/ClipboardImage.m       NSPasteboard PNG/TIFF <-> CF_DIB (24-bit BI_RGB out, any BMP in)
src/LanguageSetup.m        One-click server setup over SSH, no root (runs resources/server/*)
resources/server/          setup.sh, dalny-keyboard (layout keeper), dalny-clipboard (png<->bmp)
src/ServerEditor.m         Short form plus Дополнительно; SSH key create/copy/install
src/SSHClient.m            ssh-keygen, ssh-keyscan, known_hosts, local forward, askpass
src/askpass.c              SSH_ASKPASS helper inside Contents/MacOS
src/SessionWindow.m        Status, log, reconnect loop, path monitor, cert dialog
src/RDPView.m              Bitmap, mouse, scancodes, Command→Ctrl
src/AppleKeyboard.c        IOKit ISO-vs-ANSI detection only (no WinPR in this file)
src/Scancode.c             Mac virtual key → RDP scancode (WinPR only, no CoreFoundation)
src/session.mm             One FreeRDP connection: RFX, US layout, cliprdr, disp, certificate check
scripts/build-macos.sh     OpenSSL + FreeRDP + clang + bundle + codesign + verify
scripts/verify-bundle.sh   lipo + vtool minos + otool dependency check
scripts/check-tree.sh      Cheap checks for the Ubuntu job
.github/workflows/build.yml
```

Connection path when SSH is on (the default):

1. Confirm or prompt for the SSH host key and store it in the app `known_hosts` file.
2. `ssh -N -L 127.0.0.1:<local>:127.0.0.1:<rdpPort>` with `ConnectTimeout=12`, `ServerAliveInterval=5`, `ServerAliveCountMax=2`, `TCPKeepAlive=yes`, `-F /dev/null`.
3. FreeRDP connects to `127.0.0.1:<local>`.
4. On drop, path change, or tunnel death: kill SSH, abort FreeRDP, back off, read the Keychain again, repeat.
5. Authentication failure, a rejected host key, or a rejected certificate stops the loop.

FreeRDP channels are built into `libfreerdp-client3` (static table). A small provider asks that table first and then falls back to `dlopen` of `lib<name>-client.dylib` in `Contents/Frameworks`. Clipboard text and pictures use `cliprdr` (`-DCHANNEL_CLIPRDR=ON` is explicit in the build and `check-tree.sh` checks it; `verify-bundle.sh` checks the channel is linked). Dynamic resize uses `disp` when the server offers it.

## How the CI build works

`scripts/build-macos.sh`:

1. Download OpenSSL 3.4.1 and FreeRDP 3.33.1.
2. Build OpenSSL shared for the requested architectures with `-mmacosx-version-min=12.0`. A universal build lipos x86_64 and arm64. FreeRDP is built in one CMake tree per architecture (arm64 as a cross build with `CMAKE_SYSTEM_PROCESSOR=arm64`), then each dylib is lipo'd. A single `x86_64;arm64` tree would give the arm64 slice FreeRDP's per-file `-msse*` flags. Rewrites read `otool -arch all -L`: plain `otool -L` shows one slice only.
3. Configure FreeRDP with Ninja, `CMAKE_OSX_ARCHITECTURES` set to the same list, `CMAKE_OSX_DEPLOYMENT_TARGET=12.0`, shared libs, client only, no SDL, no Mac client sample, no FFmpeg, no H.264, no server. `WITH_JSON_DISABLED=ON` and `CMAKE_IGNORE_PREFIX_PATH=/usr/local;/opt/homebrew`. Pass `-DUSE_VERSION_FROM_GIT_TAG=OFF` so a tag on this repository is not read as the FreeRDP version (that installs headers under `freerdp1` instead of `freerdp3`).
4. Compile the app with `clang`/`clang++` and `-mmacosx-version-min=12.0`. C and Objective-C files pass `-Dnullptr=NULL` because FreeRDP headers use `nullptr`.
5. Build `Contents/Resources/AppIcon.icns` from `resources/AppIcon.png` (1024x1024) with `sips` and `iconutil`, sizes 16..512 plus @2x. `Info.plist` points to it with `CFBundleIconFile=AppIcon`.
6. Copy dylibs into `Contents/Frameworks`, rewrite ids and deps to `@rpath`, sign inside-out with `codesign --sign -`.
7. `scripts/verify-bundle.sh` checks architectures, minos 12.x, dependencies, clipboard, and the icon.
8. `ditto` writes `dist/Dalny-macos.zip`.

Each macOS run rebuilds OpenSSL and FreeRDP from scratch. There is no cache.

## Current status

The tree is the public-ready snapshot: short server card, Keychain fallback, quoted `known_hosts` path, and release-based updates. CI builds universal by default. Releases that the updater installs are tag `v*` builds.

An already installed copy from before the bundle id was `app.dalny.client` will not accept an update, and its Keychain items are under a different service name. That copy is a different app.

### Fixed in 1.0.4

- Every connect failed with «A configuration error prevented a connection to be established» (`FREERDP_ERROR_PRE_CONNECT_FAILED`). Heartbeat PDU and multitransport are on by default in FreeRDP 3. They make `freerdp_client_load_addins` force rdpdr and add a static `rdpsnd sys:fake` channel. rdpsnd is not built (`CHANNEL_RDPSND=OFF`), so channel loading failed before any TCP connect. `apply_graphics` now turns off `SupportHeartbeatPdu`, `SupportMultitransport`, `DeviceRedirection`, and `AudioPlayback`. If sound or rdpdr are ever enabled, build `CHANNEL_RDPSND` too.
- FreeRDP WLog warnings and errors go to the in-app log (root callback appender). Every failed connect logs the last error name, code, and text.
- `PRE_CONNECT_FAILED` and `POST_CONNECT_FAILED` stop auto-reconnect.
- A wrong login or password (RDP `AUTHENTICATION_FAILED`, `LOGON_FAILURE`, `WRONG_PASSWORD`, `NO_OR_MISSING_CREDENTIALS`, a failed logon info from the server, or SSH `Permission denied`, error code 4) stops the loop and opens a dialog to re-enter the user name and password. The dialog saves them to the Keychain and reconnects. A rejected SSH key only shows a notice. xrdp 0.9 without NLA may show its own login screen instead of returning an error; that case shows up inside the session.

### Added in 1.0.5

- Language switch button and menu item (see Requirements → Keyboard). `RDPView` lets ⌘⇧Space go to the menu. `sendLanguageToggle` first releases every key the server still holds, so the server sees exactly Alt+Shift.
- `windowDidResignKey` releases all keys on the server. Before, ⌘Tab left Ctrl (from Command) held on the server, and the next Option+Shift arrived as Ctrl+Alt+Shift and did not switch.
- **Подключение → Настроить переключение языка на сервере…** (session window or the selected server in the list). Runs a POSIX `sh` script over SSH as the SSH user (`SSHClient runScript:`, base64 on the command line, same `known_hosts` rules, key or password from the Keychain). No sudo. The script:
  - finds the user's X display from `/proc/<pid>/environ` of the user's own processes (prefers `:10` and up and a process with `DBUS_SESSION_BUS_ADDRESS`);
  - XFCE: `xfconf-query -c keyboard-layout` sets `/Default/XkbDisable false`, `/Default/XkbLayout us,ru`, `/Default/XkbVariant ,`, `/Default/XkbOptions/Group grp:alt_shift_toggle` (`-n -t`, then without them if the property exists). With no session bus and no `xfconfd`, it writes `keyboard-layout.xml` instead (old file kept as `.dalny-backup`);
  - `setxkbmap -layout us,ru -variant , -option grp:alt_shift_toggle` on that display;
  - prints `DALNY_DISPLAY=`, `DALNY_XFCONF=ok|file|skip|fail`, `DALNY_SETXKBMAP=ok|nodisplay|missing|fail`. The app logs every line and shows an alert.
- After the first frame of a session, if SSH is on and the server field `languageSetup` is empty, a sheet asks once. The answer (`done` / `declined`) is saved in `servers.json`; it is not exported.
- Manual commands for XFCE and for other desktops are in the README («Переключение языка на сервере»).
- Picture clipboard:
  - Mac → server: the 0.5 s pasteboard poll reads PNG or TIFF (not when a file URL is present: Finder also puts the file icon there), draws it on white, and writes a 24-bit bottom-up `BITMAPINFOHEADER` DIB. The format list offers WinPR's text formats plus `CF_DIB`. A `CF_DIB` request is answered from that buffer. xrdp 0.9.24 shows it to X as `image/bmp`. Limit 20 megapixels / 64 MB.
  - Server → Mac: when the server list has no text format, the client asks for `CF_DIB` (or `CF_DIBV5`), adds a 14-byte BMP file header (offset from header size, masks and palette), decodes it with `NSBitmapImageRep` and puts PNG and TIFF on the pasteboard. Text still wins when both are offered.
  - A new session offers the current Mac clipboard right away. The pasteboard timer keeps running across reconnects (before, it stopped after the first reconnect).
  - The session window clears `RDPView.session` synchronously on the main thread before freeing the session.
- Files: not supported. It needs `FileGroupDescriptorW` plus `FileContents` streaming and, on xrdp 0.9, FUSE in chansrv. Use SFTP over the same SSH.

### Fixed in 1.0.6

- Fixed mode (for example 1280x800) left a white strip at the bottom of the session window. The hidden log still held its 160 pt because `_view.bottom` was tied to `_logScroll.top`. Now `_view` goes to the window bottom while the log is hidden (`_viewToBottom` / `_viewToLog`).
- The session window background is black (dark appearance), so any area the picture does not cover is black.
- `RDPView` draws the frame in its own `CALayer` placed at `imageRect`. Before, `layer.contents` stretched the frame over the whole view while the mouse used a centered, aspect-kept rectangle, so clicks were off. Drawing and mouse mapping now use the same rectangle; points outside it are ignored, coordinates are clamped to the remote size. Remote size is only touched on the main thread.
- Fixed mode: before the first frame and whenever the remote size changes, the window content is set to remote size (1 pixel = 1 point; on Retina this is sharp at 2x) plus the controls above the picture. `contentMaxSize` is that size, so the window cannot grow past the desktop. A smaller window scales the picture down with the aspect kept. When the remote desktop is larger than the screen's `visibleFrame`, the window is made to fit and the picture is scaled down (logged once). Showing or hiding the log, moving to another screen, and leaving full screen refit the window; full screen lifts the size limit.
- Fit and full-screen modes already resize the remote desktop through the Display Control channel (`rdp_session_request_resize` → `DISPLAY_CONTROL_MONITOR_LAYOUT`) at the end of a live resize. Zoom, tiling and screen changes now also ask, debounced by 0.5 s. When the server has no Display Control (xrdp 0.9.x may not offer it), the picture is just scaled in the window.
- QuartzCore is linked explicitly.

### Added in 1.0.7

- Owner report: turning a VPN on or off closed the session window. Cause: when `runLoop` ended (for example a failure classified as fatal while the link was being torn down), it posted `DalnySessionFinished`; `AppDelegate` dropped the last strong reference to the `SessionWindow`, so the window vanished (and FreeRDP callbacks still held a raw pointer to it). Now `DalnySessionFinished` is posted only from `windowWillClose:` (asynchronously). The run loop ending only shows an overlay.
- Drop detection: FreeRDP disconnect; SSH tunnel process exit (`SSHClient checkAlive`, polled twice a second; tunnel stderr now stays open and is logged, so ssh never writes into a closed pipe); `NWPathMonitor` path/interface change; TCP keepalive (10 s + 3×5 s) and SSH `ServerAliveInterval=5`/`CountMax=2`; app-level link probe stall of 20 s.
- Link probe (`session.mm probe_link`): when no update arrived for 2 s, the session thread sends a Refresh Rect PDU for a 16x16 area and times the next update (any update counts). `RDPHandlers.link(rttMs, stalledMs, proven)` reports it. Stall reports only count once the server has answered a probe in this session (`proven`), so a server that ignores Refresh Rect never shows false warnings.
- Lost-link overlay over the picture: «Связь потеряна — переподключаюсь… (попытка N)», buttons «Переподключиться сейчас» (wakes the backoff sleep) and «Отключиться». Backoff 1, 2, 4, 8, 15, 30 s, then 30 s, give up after about 300 s of trying with the network up (time without any network does not count). After giving up the window stays with a large «Переподключиться» button that restarts the loop (`startLoop`). Menu **Подключение → Переподключиться** does the same.
- Each attempt restarts the SSH tunnel on a newly reserved local port. Path down → abort and wait for a satisfied path (the old `sleepSeconds` returned at once while offline and spun the loop; fixed). Path change while the session is proven alive → 6 s check: if a probe is answered, keep the session; otherwise reconnect at once. Without proven probes → immediate clean reconnect as before.
- Same xrdp session on reconnect: same user, same bpp, and in fit/full-screen modes the last remote size (`_lastRemoteWidth/Height`) instead of the current view size; after the first frame the window size is requested again through Display Control.
- A stop requested by the app (`session->stop`, generation change, dead tunnel, stall) is never fatal. Auth errors (credentials dialog), certificate rejection, `PRE/POST_CONNECT_FAILED`, SSH host key and rejected key still stop auto-reconnect (1.0.4 behavior); the window stays with the overlay and the manual button.
- Poor connection: replaced in 1.0.15 by the link indicator (see «Fixed in 1.0.15»).
- Extreme economy profile `graphics = "extreme"` (`profileIndex` 3): 640x480 fixed, 8 bpp (256 colors; there is no 1-bit/black-and-white mode in RDP to xrdp), RemoteFX and NSCodec off, wallpaper/themes/menu animations/full-window drag/font smoothing/desktop composition off, cursor shadow and blinking off, bitmap cache and RDP 6.1 compression on, connection type modem. No frame-rate setting exists outside GFX. Switching from the session window (bar button or menu **Подключение → Экстремальная экономия**) asks first, saves the previous profile in `profileBeforeExtreme` (servers.json, not exported), and reconnects; choosing the menu item again restores it. The editor shows a hint per profile, including the separate-session note.

### Fixed in 1.0.9

- Owner report: the RU/EN button and Option+Shift did nothing; only the tray switcher worked, and it could show RU while English was typed. Causes, found on the owner's xrdp 0.9.24 / xorgxrdp 0.9.19 / XFCE server:
  - xorgxrdp `rdpLoadLayout` runs on every (re)connect and rebuilds the keymap from `base/pc104/us` with empty options (the RDP client layout 0x409 maps to `us`; options would only come from root-owned `xrdp_keyboard.ini`). It does not touch `_XKB_RULES_NAMES`, so `setxkbmap -query` still shows `us,ru` + `grp:alt_shift_toggle` while the real keymap (`xkbcomp -xkb $DISPLAY -`) is `pc+us`. Alt+Shift then has nothing to toggle.
  - ibus (autostarted by im-launch, `use-system-keyboard-layout=false`, engines `xkb:us::eng` and `xkb:ru::rus`, `next-engine` = `Alt+Shift_L`) runs `setxkbmap` with its own layout (`ru`, `us`, `ru,us`) on engine changes, and its tray icon shows the ibus engine, not the XKB group. That tray icon was the "tray switcher". There was no XFCE xkb plugin on the panel.
  - An old user autostart entry ran `setxkbmap -layout ru,us`, the opposite group order of the xfconf setting.
- Server setup (still one click, no root) now runs `resources/server/setup.sh` (bundled in `Contents/Resources/server`, the helpers are passed in as base64 variables):
  - `dalny-keyboard --watch` (autostart, flock per display): every 2 s compares the `xkb_symbols` name from `xkbcomp` with `+us+ru:2…alt_shift_toggle` and re-applies `setxkbmap -layout us,ru -variant , -option grp:alt_shift_toggle` (other non-`grp:` options kept). Exits when the display is gone.
  - ibus: `use-system-keyboard-layout true`, keyboard engines reduced to `xkb:us::eng` (non-xkb engines kept), `next-engine`/`next-engine-in-menu`/`prev-engine`/`previous-engine` emptied; old values saved once in `~/.config/dalny/ibus-before.txt`.
  - Other `~/.config/autostart/*.desktop` with `setxkbmap` get `Hidden=true` (backup `.dalny-backup`).
  - XFCE panel: when there is no `xkb` plugin, add one before `systray` in that panel (`display-type 1` text, `group-policy 0` global) and hide the ibus tray icon. The panel reads its plugin list only at start; `xfce4-panel -r` raced with itself and left no panel on the test server, so the script does `--quit`, waits, and starts `xfce4-panel` (twice if needed).
  - Prints `DALNY_IBUS=`, `DALNY_PANEL=added|present|nopanel|skip|fail`, `DALNY_KEYMAP=`, `DALNY_CLIPBOARD=ok|nogtk|nodisplay|fail` besides the old keys. Background helpers are started with a double fork and closed fds so the SSH command returns at once.
  - After the first frame of every connection to a server with `languageSetup == done`, `LanguageSetup ensureForServer:` runs the same script quietly (log only, no host-key prompt).
  - The RU/EN button label stays neutral (the client cannot read the server group over RDP). It sends left Alt + left Shift scancodes; with the keeper in place that combination always exists on the server.
  - Verified on the server: plain `us` keymap uploaded with `xkbcomp` (what a reconnect does) is back to `pc+us+ru:2+group(alt_shift_toggle)` within 2 s; raw XTEST LAlt+LShift (keycodes 64, 50) toggles the group both ways; `ibus engine xkb:ru::rus` no longer changes the keymap. `xdotool key alt+shift` is not a valid test: xdotool locks group 0 around every synthetic key itself.
- Owner report: a picture copied on the Mac did not paste into an Electron chat app on the server. Cause: xrdp 0.9.24 chansrv offers a client `CF_DIB` to X only as `image/bmp`, and ignores `image/png` from X owners; Chromium/Electron on Linux read and write pictures only as `image/png`. Nothing on the client can change what chansrv advertises.
  - `dalny-clipboard` (Python 3 + GTK 3, autostart, flock per display): on CLIPBOARD owner change, when the targets have exactly one of `image/bmp` / `image/png` and no text target, it reads the picture and re-offers it with `Gtk.Clipboard.set_image` (png, bmp, jpeg, tiff, …). Its own offer has both formats, so it never loops.
  - Client: when xrdp announces the helper's re-offer of our own picture (first picture-only server format list within 15 s after the Mac sent a picture without text), the client does not fetch it back (`sentDibMs`), so the Mac pasteboard keeps the original.
  - Client: pictures other than PNG/TIFF (JPEG, HEIC, PDF from Preview) are drawn through `NSImage` when the pasteboard has no text. When the only text next to a picture is a single link (browsers' "Copy Image"), the link is not sent, so server apps get the picture.

### Fixed in 1.0.11 (security)

- Imported `.dalny.json` and the editor validate every value that reaches `ssh`/`ssh-keyscan` argv: hosts are hostnames, IPv4 or IPv6 (never a leading `-`), SSH users are `[A-Za-z0-9._-]` without a leading `-`, ports are 1–65535 (`DalnyServer isSafeHost:/isSafeUsername:/isValidPort:/validationProblem`). A bad file is rejected with the field named; a good one shows a summary (address, user, SSH on/off, fingerprint) before it is added. Imported files never bring an SSH public key.
- `SSHClient` checks host/user/port again before every launch (error code 5, no auto-retry) and puts `--` before the destination for `ssh` and the host for `ssh-keyscan`.

### Fixed in 1.0.12 (security)

- A changed SSH host key no longer deletes the trusted key before the user decides: `forgetHost` is not called on that path; `rememberHostKeyLines` replaces the entry only after «Заменить ключ». Cancel keeps the old key, so the next attempt warns again instead of looking like a first connection.
- Spurious reconnects every 30–60 s: an unanswered Refresh Rect probe was treated as a dead link after 20 s. xorgxrdp does not resend tiles whose content did not change, so on an idle desktop probes often get no reply. Probe silence is no longer a drop reason (the probe only measures RTT for the «Плохое соединение» notice). Dead links are detected by the transport: SSH `ServerAliveInterval=5`/`CountMax=2` ends the tunnel process (`checkAlive`), TCP keepalive ends FreeRDP. After a network-path change with SSH on, the session is kept if the tunnel is still alive after 15 s. Do not re-introduce probe-silence drops.
- The «Плохое соединение» notice is a left title-bar accessory (`_poorAccessory`), not an overlay on the picture: orange text, «Экономия 640×480» and a bordered bold «✕ Скрыть». It never covers the remote desktop and does not change the content size.
- The changed-key dialog shows the new and the previous fingerprint. «Отмена» is the default (Enter); «Заменить ключ» has no key equivalent. The same applies to a changed RDP certificate («Заменить сертификат», previous fingerprint shown).

### Fixed in 1.0.13

- «Плохое соединение: ответ сервера 14.6 с» on a healthy link: the probe delay was used as latency, but xorgxrdp replies to Refresh Rect only when the screen changes, so the "RTT" was the time until the next screen change. Probe replies now only prove liveness (`_lastAnswer`). Latency comes from one ICMP echo every 5 s to the SSH host (or the RDP host without SSH) via `/sbin/ping -c 1 -W 2000`; no reply (ICMP filtered) means no notice. Do not ping or connect to the SSH port for latency: repeated pre-auth connections trip fail2ban.

### Fixed in 1.0.14

- Universal app (x86_64+arm64), native on Apple Silicon. Before, the release was x86_64 only and an M1 Mac without Rosetta could not open it.
- Each library is bundled once, under its install name. The aliases (`libfoo.dylib`, `libfoo.3.33.1.dylib`) were full copies: 23.7 MB of Frameworks held 9.9 MB of distinct code. `verify-bundle.sh` now fails on an alias, on identical files, and on an `@rpath` dependency missing from Frameworks, in every slice.
- CI: the `apple-silicon` job (`macos-15`, arm64) downloads the artifact, runs `codesign --verify --deep --strict`, dlopens every bundled library natively and starts the app with `DYLD_PRINT_LIBRARIES`. The `release` job needs it, so an arm64 slice that does not load is never published.
- Update check survives the anonymous API limit (60 requests/hour per IP, often used up by other users of the same VPN exit): on a 403/429 rate-limit reply without a token, `latestReleaseFromWebWithError:` reads the tag from the `https://github.com/<repo>/releases/latest` redirect and downloads `https://github.com/<repo>/releases/download/<tag>/Dalny-macos.zip`. Neither URL counts against the API limit. Build number is unknown there, so short versions are compared.

### Fixed in 1.1.0

- Certificate fingerprint truncation (`src/Fingerprint.c`, `src/session.mm`): `verify_x509` wrote the first byte at offset 0 (2 chars + NUL) and the second byte at offset 3, leaving a NUL after the first byte so only `b6` was shown/stored. Fixed via `dalny_format_sha256_fingerprint` (exact 95-char lowercase colon-separated SHA-256 in a 96-byte buffer), covered by `tests/test_fingerprint.c` in `check-tree.sh`. Truncated stored fingerprints (<64 hex chars that are a prefix of the presented full fingerprint) migrate silently to the full fingerprint, save to `servers.json`, and log «Отпечаток обновлён до полного.». The changed-certificate alert stacks the full old and new fingerprints.
- Auto-select connection method (`src/NetworkAddress.c`, `src/Server.m`, `src/SessionWindow.m`, `src/ServerEditor.m`): `connectMode` (`auto`/`ssh`/`direct`, default `auto`) and remembered `connectMethod` (`direct`/`sshKey`/`sshPassword`). Tailscale/LAN addresses probe TCP RDP (3 s) before falling back to SSH key and SSH password; public addresses never auto-select direct (`tests/test_network.c`). Old cards with `sshEnabled: true` map to `ssh`.
- Key-only SSH error dialog (`src/SSHClient.m`, `src/SessionWindow.m`): `Permission denied (publickey)` without `password`/`keyboard-interactive` returns `DalnySSHErrorKeyOnly` (code 6), leaves Keychain passwords untouched, and opens a dedicated dialog with the public key, «Создать ключ», «Скопировать ключ», and «Скопировать команду для сервера» (`authorized_keys`). «Создать ключ» in `ServerEditor` no longer mutates `sshAuth` or other card fields.
- Password labels (`src/ServerEditor.m`, `src/SessionWindow.m`, `src/ServerDoctor.m`): every password field and dialog specifies whether it is the server desktop password, separate SSH password, or sudo password; Keychain reads log and display the macOS Keychain prompt notice.
- Card isolation & host key change (`src/SSHClient.m`, `src/AppDelegate.m`): «Дублировать сервер» creates a new UUID and clears password, SSH keys, `certFingerprint`, and `connectMethod`; changed SSH host key alerts show the endpoint address plus full old and new fingerprints.
- AI agent CLI & URL scheme (`src/dalny-cli.c`, `src/DalnyCLI.m`, `src/Info.plist`, `src/AppDelegate.m`): `Dalny.app/Contents/MacOS/dalny` (universal trampoline exec'ing `Dalny` to keep the app's Keychain designation) supports `version`, `list`, `add`, `key`, `check` (reusing `SSHClient` and `ServerDoctor`), `open`, and `remove --yes` (JSON by default, `--text` for Russian). `dalny://add?name=…&host=…&user=…` opens the editor pre-filled without saving and ignores any password parameter. No network port or HTTP server. Passwords are never accepted from CLI args, env vars, or files.
- Documentation & first-run UX: added bilingual `docs/AI-AGENTS.md` (linked from `README.md`), empty-list onboarding card, and a move-to-Applications hint when launched outside `/Applications`.

### Fixed in 1.0.18
- xrdp login box without any letters (labels, buttons, the error line). xrdp draws that text with glyph orders; 1.0.17 let unannounced orders through, but with `GlyphSupportLevel` NONE FreeRDP had no glyph cache and drew nothing. `FreeRDP_GlyphSupportLevel` = `GLYPH_SUPPORT_FULL` for every connection. Seen on a new server where automatic login failed (wrong user in the card), so the login box was shown.

### Fixed in 1.0.17
- SSH key never offered. «Создать ключ» in `ServerEditor` switched «Вход SSH» to «Пароль» (item 1), so a key added to the server by hand was never used. It now switches to «Ключ» (item 0); README step 8 says so. When a password-mode card is rejected and the card has its own key in the Keychain (`ssh-key:<id>`), the session tries the key once (`_sshTryKeyInstead`, `_sshKeyFallbackTried`); if the key is rejected too, it goes back to asking for the password. The journal shows the login method and the filtered `ssh -v` lines (Load key, Offering public key, Authentications that can continue…; `+[SSHClient isAuthDiagnostic:]`), never key material. Before connecting, `+[SSHClient privateKey:matchesPublicKey:]` checks with `ssh-keygen -y` that the stored private key derives the card's public key. Key files always end with a newline (ssh rejects a key without one: "error in libcrypto") and are 0600.
- Drop 0.6 s after login: xrdp sends Cache Glyph orders it never announced, FreeRDP 3 stopped with "SERVER BUG: The support for this feature was not announced!". `FreeRDP_AllowUnanouncedOrdersFromServer` (one «n», FreeRDP's spelling) is TRUE for every connection, same as `/relax-order-checks`.
- A drop with FreeRDP protocol errors in the log (SERVER BUG, order, STATE_RUN_FAILED, fastpath_recv, update_recv, PDU) is no longer counted as «Сеанс открыт в другом месте»: the log shows the real reason, and after `kTakeoverDrops` such drops in a row the loop stops with «Ошибка протокола RDP».
- Killed ssh processes are reaped with a blocking `waitpid` (EINTR-safe); with WNOHANG they stayed as zombies until Dalny quit.
- Certificate check: `FreeRDP_ExternalCertificateManagement` + `VerifyX509Certificate` (`verify_x509` in `session.mm`). FreeRDP stores nothing itself; Dalny takes the SHA-256 of the first certificate of the PEM chain (lowercase hex with colons, the same value `VerifyCertificateEx` got) and compares it with the pinned fingerprint. Before, FreeRDP keyed its own store by host:port, and the tunnel's random local port made it print "host key changed" and leave a `.pem` per port in `~/.config/freerdp/server/`. Returns 2 (accept for this session) or 0 (reject).

### Fixed in 1.0.16
- Stable code signature. Builds were signed ad hoc, so every release had a new designated requirement and the legacy Keychain asked for access to the saved passwords after each update (closing or denying it stopped the connection with OSStatus -25293). Now `scripts/build-macos.sh` signs with the self-signed certificate «Dalny Code Signing» (public part: `resources/signing/dalny-codesign.pem`, SHA-1 pinned in the script and in `build.yml`) from the secrets `DALNY_SIGN_P12` (base64 .p12) and `DALNY_SIGN_P12_PASSWORD`, imported into a throwaway keychain. Tag builds fail without the secrets or with another certificate; other builds fall back to ad hoc. The private key lives only in the repository secrets; the local copy was deleted after upload. The first update from an ad hoc build asks once more; later ones should not. Losing the key means one more prompt after the next release, nothing worse.

### Fixed in 1.0.15

- Owner report: the session reconnected every 2–3 s for 10 minutes. Two session windows (an old one in auto-retry and a new one) were connected to the same xrdp desktop. xrdp gives a session to the newest connection and drops the previous one (`~/.xorgxrdp.N.log`: `rdpClientConGotConnection: marking only clientCon … for disconnect`, two clientCon addresses alternating); the dropped window reconnected within 1–2 s and dropped the other. Every successful connect reset `attempt` and the 5-minute limit, so it never stopped.
  - `AppDelegate -connect:` reuses an open `SessionWindow` for the same server (same identifier, or same host, port, user and colour depth): `-bringToFront` shows it and reconnects at once if it was waiting or stopped.
  - A drop ends only after a connection that held `kStableConnectionSeconds` (30 s). Shorter ones keep the backoff and the give-up timer running.
  - Takeover: a connection that showed a picture and was closed by the other side within `kTakeoverSeconds` (10 s), with the network up and no app-requested stop, `kTakeoverDrops` (2) times in a row, stops the loop with «Сеанс открыт в другом месте» and the button «Забрать сеанс сюда». xrdp 0.9 sends no reason for this disconnect, so lifetime is the only signal.
- Owner report: «⚠ Плохое соединение» stayed in the title bar on a healthy link. A ping with no reply was skipped (`if (ms >= 0)`), so the smoothed average froze at the last bad value and the notice only went away after a reconnect. Replaced by the link indicator (backlog item 1):
  - Left title-bar accessory `_speedAccessory`: a borderless button «● Скорость соединения»; the dot is green/yellow/red/grey. A click toggles live numbers (ping median, screen response median, frames per second). «Экономия 640×480» shows only when the level is poor. No «Скрыть»: the indicator is neutral.
  - `-updateLinkIndicator` is the only place that decides the level, on the main thread, every second (`speedTick:`) and on every sample. Samples live `kSampleFreshSeconds` (20 s), at most `kSampleKeep` (5) per source; medians, not averages. Poor needs 3 fresh pings > 800 ms or 3 screen responses > 1.5 s; fair: ping > 250 ms or 2 responses > 600 ms; no fresh data → grey «нет данных», never a leftover warning. A ping with no reply counts as a miss, not as bad.
  - Screen response: `RDPView.onInput` stamps the first key press or click since the last frame; the next frame within 3 s is a sample. It runs through the tunnel, so it works when ICMP is filtered.
  - Reset on every connect, path change and profile switch. Every level change is logged («Связь: хорошая → плохая (ping …, отклик экрана …)»), and poor → better shows «Связь восстановлена» for 3 s.
  - Still no TCP connects to the SSH port for latency (fail2ban, see 1.0.13).
- xrdp check and repair (backlog item 3), `ServerDoctor`: when the SSH tunnel is up but the desktop fails twice without a frame, the session runs a script over SSH (`systemctl is-active xrdp xrdp-sesman`, `ss -ltn` for the RDP port). A stopped service or a port nobody listens on stops the loop with the reason and «Починить xrdp и переподключиться»: `sudo -n systemctl restart xrdp-sesman xrdp`, which needs the one-line sudoers rule from the README. The server checkbox `autoRepairXrdp` (off by default, never exported or imported) repairs without the button. `check-tree.sh` still forbids sudo in `LanguageSetup.m` and `resources/server/*`; only `ServerDoctor.m` uses it.
- Clipboard: one picture file copied in Finder (png, jpg, jpeg, heic, heif, tif, tiff, gif, bmp, webp, up to 100 MB) is read from disk and sent as a picture; its file name (the text Finder adds) is not sent. Before, any file URL on the pasteboard was refused with a log line only, which looked like "pictures sometimes do not paste". A title-bar note (`_clipNote`, 6 s) says what went into the other side's clipboard or why nothing did.
- `resources/server/setup.sh` picks only live X displays (`/tmp/.X11-unix/X<n>` exists). Before, a process that outlived its X server kept `DISPLAY=:14`, scored highest, and every quiet check ran against a dead display.
- Review item 4: actions pinned by full SHA (Dependabot for github-actions), OpenSSL and FreeRDP archives checked with `shasum -a 256 -c`, the release published with `gh release create` (no third-party action with `contents: write`); release notes carry the zip SHA-256.
- Review item 5: `FreeRDP_RdpSecurity` is FALSE (TLS or NLA only). Without the SSH tunnel the log warns that the desktop is reachable directly.
- Review item 6: key, password and generated key files live in `$TMPDIR/dalny/<uuid>` (0700); `+[SSHClient removeLeftoverFiles]` empties it at launch.
- Review item 7: the update script keeps `<app>.old` until the new copy calls `+[Updater confirmLaunch]` (deletes `~/Library/Application Support/Dalny/update-pending` after the window is up); after 90 s without it the old copy is put back. Log: `~/Library/Logs/Dalny/update.log`.
- Review items 8–9: README explains the Keychain prompt after updates (ad-hoc signature) and has «Защита сервера» (sshd without passwords, `ufw limit`, fail2ban, unattended-upgrades, `sshd -T` check) and «Починка xrdp из Дальнего».
- Still open: review item 1 (signed updates, needs a CI secret from the owner); backlog items 2 (interface languages) and 4 (SSH terminal).

## Known limits

- No sound, drive, or printer redirection.
- No file copy through the clipboard (one picture file from the Mac goes as a picture). xrdp itself moves pictures only as `image/bmp` on the X side; the server helper `dalny-clipboard` adds `image/png` (and back).
- Changing 8/16/32-bit color starts a different xrdp session.
- 8 bpp needs xrdp to accept 8-bit clients (stock xrdp 0.9 does). Not tested live yet.
- Unicode keyboard mode is intentionally absent.
- The build is ad-hoc signed and not notarized.
- GFX and H.264 stay off until the server is xrdp 0.10 or newer.
