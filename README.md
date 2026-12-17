# PlugGuard

A tiny, fully native macOS menu bar app (Swift, AppKit + SwiftUI, no dependencies) that
turns your MacBook into an anti-theft alarm. Arm it while you step away at a café; if
someone unplugs the charger or closes the lid, it blasts a siren at full volume (even if
the Mac was muted), covers every screen with a flashing warning, and keeps going until you
disarm with Touch ID or your password.

## Features

- **Triggers:** charger unplugged, lid closed (either or both). Also catches the charger
  being pulled while the Mac was asleep.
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

### About the lid trigger

A MacBook always sleeps when its lid closes, which would silence the alarm. So while
armed with "Lid is closed", PlugGuard runs `pmset -a disablesleep 1` and puts it back to
`0` when you disarm (and on next launch if it ever crashed while armed). That needs admin
rights: by default you get a password prompt when arming and disarming. **Install lid
helper** in the menu adds `/etc/sudoers.d/plugguard`, which lets admin users run exactly
those two `pmset` commands without a password. Remove it from the same menu.

While sleep is disabled, a closed MacBook in a bag stays awake and warm, so disarm when
you pack up.

## Limits

No software alarm stops a determined thief: holding the power button, or force-quitting
from an admin account, ends it. It is a deterrent and an attention-getter.
