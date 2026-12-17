# PlugGuard

A tiny, fully native macOS menu bar app (Swift, AppKit + SwiftUI, no dependencies) that
turns your MacBook into an anti-theft alarm. Arm it while you step away at a café; if
someone unplugs the charger or closes the lid, it blasts a siren at full volume (even if
the Mac was muted), covers every screen with a flashing warning, and keeps going until you
disarm with Touch ID or your password.

## Features

- **Triggers:** charger unplugged. Also catches the charger being pulled while the Mac
  was asleep.
- **Lid closed:** stay awake and keep watching the charger (default), sound the alarm, or
  let the Mac sleep.
- **Wi-Fi auto-arm:** pick networks (your usual café) where locking the screen arms
  PlugGuard, and get a reminder when you join one.
- **Siren:** synthesized, looping, forced to 100% volume and unmuted every 0.3 s, and
  (optionally) routed to the built-in speakers so headphones or Bluetooth can't swallow it.
- **Full-screen warning** on every display.
- **Disarm with Touch ID or password** (LocalAuthentication). Quitting while armed needs
  it too.
- **Photo** of whoever set it off (optional), saved to iCloud Drive > PlugGuard, so it syncs off the Mac and survives even if the Mac is taken (falls back to `~/Pictures/PlugGuard` when iCloud Drive is off).
- **Phone alerts** (optional) through [ntfy](https://ntfy.sh): free, no account. Paste a
  topic URL and you get an urgent push, plus the photo if that is on.
- Keeps the Mac from idle-sleeping while armed; launch at login.

## Build and run

Requires macOS 13+ and Xcode or the Swift toolchain (`xcode-select --install`).

```sh
./scripts/build-app.sh            # builds build/PlugGuard.app
./scripts/build-app.sh --install  # also copies to ~/Applications and launches it
```

Or `swift run` for a quick debug run, or open `Package.swift` in Xcode.

## Using it

1. Plug in the charger, click the lock in the menu bar, pick triggers, then **Arm**.
2. Use **Test siren** first so you know how loud it is.
3. Lock the screen (⌃⌘Q) and walk away.
4. When you come back, unlocking the Mac disarms it, so you won't set it off when you
   later unplug and leave. Turn off **Disarm when I unlock my Mac** in the menu if you'd
   rather disarm by hand (then disarm before you unplug or close the lid yourself).

### When the lid closes

A MacBook normally sleeps when its lid closes, which would silence the alarm. Pick one
under **When the lid closes**:

- **Stay awake, keep watching the charger** (default): closing the lid doesn't set it off,
  but unplugging the charger with the lid closed still does.
- **Sound the alarm:** closing the lid sets it off.
- **Let the Mac sleep:** no admin rights needed; an unplug during sleep is only caught
  when the Mac wakes.

The first two run `pmset -a disablesleep 1` while armed and put it back to `0` when you
disarm (and on next launch if PlugGuard ever crashed while armed). That needs admin
rights. **Needs one-time admin setup…** in the menu adds `/etc/sudoers.d/plugguard`, which
lets admin users run exactly those two `pmset` commands without a password; after that,
arming never asks. Without it you get a password prompt each time you arm, and Wi-Fi
auto-arm (which happens while the screen is locked) lets the Mac sleep instead. Undo it
from **Admin setup done ✓ > Remove admin setup**.

While sleep is disabled, a closed MacBook in a bag stays awake and warm, so disarm when
you pack up (unlocking does it for you).

### Wi-Fi auto-arm

Under **Auto-arm when I lock my screen**, choose **Turn on Wi-Fi auto-arm…**. macOS only
shows apps the Wi-Fi network name if they have Location permission, so allow Location
(PlugGuard never reads or stores your actual location) and notifications. Then:

- **Auto-arm on <network>** adds the current network. On a listed network, locking the
  screen arms PlugGuard, and unlocking disarms it. When you join one you get a reminder:
  "Lock your screen to arm PlugGuard."
- When you join a network that isn't listed, a notification asks: **Auto-arm here** or
  **Not here** (never asked again). Turn that off with **Ask when I join a new network**.
- **Saved networks** lists them, with Remove.

If arming fails on lock (say the charger isn't plugged in), you get a notification
saying why. The app is ad-hoc signed, so after a rebuild macOS may ask for Location or
notification permission again.

## Limits

No software alarm stops a determined thief: holding the power button, or force-quitting
from an admin account, ends it. It is a deterrent and an attention-getter.
