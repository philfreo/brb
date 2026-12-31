# BRB

**Be right back. Your Mac will scream if anyone touches the charger while you're gone.**

BRB is a free, open-source anti-theft alarm for your MacBook that lives in the menu bar.
Arm it before you step away at a café. If someone unplugs the charger, a siren blasts at full
volume (even if the Mac was muted) and a warning covers every screen until you disarm it
with Touch ID or your password.

https://github.com/user-attachments/assets/eef0c4fb-1e70-47e5-906b-9369cff88c54

| The alarm screen | The menu |
| :---: | :---: |
| <img src="docs/screenshots/alarm-screen.png" width="480" alt="The alarm screen: &quot;This Mac is protected by an alarm&quot;, with Touch ID to disarm"> | <img src="docs/screenshots/menu.png" width="260" alt="The BRB menu: Arm, triggers, lid behavior, Wi-Fi auto-arm, disarm on unlock, alarm options"> |

Fully native (Swift, AppKit and SwiftUI), no dependencies, no account, no tracking.
Requires macOS 13 Ventura or later, on Apple silicon or Intel.

## Features

- **Charger unplugged → alarm**, including when it's pulled while the Mac is asleep or the
  lid is closed.
- **Lid closed:** keep the Mac awake and keep watching the charger (default), sound the
  alarm, or just let it sleep.
- **Loud:** a looping siren forced to 100% volume and unmuted several times a second, and
  routed to the built-in speakers so headphones or Bluetooth can't swallow it.
- **Full-screen warning** on every display.
- **Touch ID right on the alarm screen**, no click needed, with a password fallback.
- **Unlocking your Mac disarms it**, so you never set it off yourself when you pack up.
- **Wi-Fi auto-arm:** save your usual café's network once; there, locking your screen arms
  BRB.
- **Photo of whoever set it off** (optional), saved to iCloud Drive so it survives even if
  the Mac doesn't.
- **Phone alerts** (optional) through [ntfy](https://ntfy.sh), free and with no account.

## Install

1. Download `BRB.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move `BRB.app` to your Applications folder.
3. Open it. BRB isn't notarized by Apple (it's a free hobby project), so the first
   time macOS will refuse to open it. Either:
   - open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**
     next to the BRB message (on older macOS, right-click the app and choose
     **Open**), or
   - run `xattr -dr com.apple.quarantine /Applications/BRB.app` in Terminal.

A lock icon appears in the menu bar. There is no Dock icon.

## Build from source

You need Xcode or the Swift command-line tools (`xcode-select --install`).

```sh
git clone https://github.com/philfreo/brb.git
cd brb
./scripts/build-app.sh            # builds build/BRB.app (universal)
./scripts/build-app.sh --install  # also copies it to ~/Applications and opens it
```

`swift run` works for a quick debug run, or open `Package.swift` in Xcode.

## Quick start

1. Click the lock in the menu bar and choose **Test siren (2 seconds)** so you know how
   loud it is.
2. Plug in the charger and choose **Arm**. The icon turns into a closed lock.
3. Lock your screen (⌃⌘Q) and walk away.
4. When you come back, unlock your Mac as usual. That disarms BRB.

If someone unplugs the charger while it's armed, the siren starts and the alarm screen
appears. Touch the Touch ID sensor (or click **Use password…**) to stop it.

### What the alarm screen says

Under the reason ("The charger was unplugged."), the screen warns the thief:

- **Location tracked with Find My.** BRB doesn't track location itself, so turn on
  **Find My Mac** (System Settings > your name > iCloud > Find My Mac) to make this true.
- **Your photo was taken and uploaded to iCloud**, only when **Take a photo with the
  camera** is on (it says just "Your photo was taken" if iCloud Drive is off).
- **The owner has been alerted**, only once the ntfy server has accepted the phone alert.
- **Put it back and walk away.**

## Settings

Everything is in the menu bar menu.

### Sound the alarm when

- **Charger is unplugged** (on by default). You need the charger plugged in to arm.
  BRB also checks when the Mac wakes, in case the charger was pulled while it slept.

### When the lid closes

A MacBook normally sleeps when its lid closes, which would silence the alarm. Pick one:

| Option | What happens |
| --- | --- |
| **Stay awake, keep watching the charger** (default) | Closing the lid does nothing, but unplugging the charger with the lid closed still sounds the alarm. |
| **Sound the alarm** | Closing the lid sets it off (you need the lid open to arm). |
| **Let the Mac sleep (unplugs caught on wake)** | The Mac sleeps normally. An unplug is only noticed when it wakes. No admin rights needed. |

The first two keep the Mac awake by running `pmset -a disablesleep 1` while armed and
`pmset -a disablesleep 0` when you disarm (and at the next launch, if BRB ever quit
while armed). That needs admin rights, so the menu shows **Needs one-time admin setup…**.
It asks for your password once and installs `/etc/sudoers.d/brb`, which lets admin
users run exactly those two commands, and nothing else, without a password:

```
%admin ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0
```

Without it, BRB asks for your password each time you arm, and Wi-Fi auto-arm (which
happens while the screen is locked, where no password prompt can appear) lets the Mac sleep
instead. Remove it any time from **Admin setup done ✓ > Remove admin setup**.

While sleep is disabled, a closed MacBook in a bag stays awake and warm, so disarm when you
pack up. Unlocking does that for you.

### Disarm

- **Disarm when I unlock my Mac** (on by default): unlocking the screen, or switching back
  to your user account, disarms BRB without asking again. Unlocking already proves
  it's you.
- **From the menu:** when it's armed but not sounding and your Mac is unlocked, **Disarm**
  turns it off right away. When the alarm is sounding or the screen is locked, it asks for
  Touch ID or your password (**Disarm…**).
- **On the alarm screen:** Touch ID is built into the screen and starts listening on its
  own. A wrong finger or a cancel just makes it listen again; the siren keeps going.
  **Use password…** opens the standard password prompt. On Macs without Touch ID (or with
  the lid closed on an external display) the password prompt appears by itself.
- **Quitting** BRB while it's armed asks for Touch ID or your password too.

### When it sounds

- **Max volume, even if muted** (on by default): sets output volume to 100% and unmutes,
  over and over, while the alarm sounds, then puts your volume back.
- **Play through built-in speakers** (on by default): switches output to the Mac's
  speakers, so unplugging headphones or a Bluetooth speaker doesn't help.
- **Take a photo with the camera** (off by default): takes one photo when the alarm goes
  off and saves it to **iCloud Drive > BRB**, so it syncs off the Mac. If iCloud
  Drive is off, it goes to `~/Pictures/BRB`. **Open photos folder** opens it.
- **Phone alerts (ntfy)…**: install the free [ntfy](https://ntfy.sh) app on your phone,
  subscribe to a long, hard-to-guess topic, and paste its URL (like
  `https://ntfy.sh/some-long-random-name`). You get an urgent push when the alarm goes off,
  plus the photo if that's on. Anyone who knows the topic name can read it, so make it
  long and random, or use your own ntfy server. **Send test** tells you whether the server
  accepted a test alert, and why not if it failed. If the text alert (not the photo) fails
  during a real alarm, BRB tells you once you've disarmed it. macOS blocks `http://` to
  public names, so BRB changes it to `https://`, or asks for an `https://` address if yours
  has a port number. For a server on your own network, `http://` works with a `.local` or
  single-word name. Some macOS versions block it for IP addresses, so check those with
  **Send test**.

### Auto-arm when I lock my screen

Save the Wi-Fi networks where you want BRB to arm itself, like your usual café.

- Click **Auto-arm on this Wi-Fi network…**. The first time, macOS asks for Location and
  notification permission (see below). Once you allow, the network is saved.
- After that the item reads **Auto-arm on “network name”** with a checkmark. Click it to
  add or remove the network you're on.
- **Saved networks** lists them, with Remove.

On a saved network, locking your screen arms BRB and unlocking disarms it. When you
join a saved network you get a reminder: "Lock your screen to arm BRB." If it can't
arm when you lock (say the charger isn't plugged in), a notification tells you why.

### Other

- **Launch at login** starts BRB when you log in.
- **Open BRB on GitHub** opens this page, for updates, help and the source.

## Permissions

| Permission | Why | When it's asked |
| --- | --- | --- |
| Touch ID / password | To disarm and to quit while armed | When you disarm |
| Admin password (once) | To keep the Mac awake with the lid closed (see above) | When you pick a lid option that needs it, or arm |
| Location | macOS only shows apps the Wi-Fi network name if they have Location permission. BRB never reads or stores your location. | When you first use Wi-Fi auto-arm |
| Notifications | Auto-arm reminders and "didn't arm" messages | When you first use Wi-Fi auto-arm |
| Camera | The optional photo | When you turn on the photo |

## Privacy

Nothing leaves your Mac, except a phone alert (and photo) to the ntfy topic you set up, if
you set one up. Photos are saved to your own iCloud Drive or Pictures folder. Saved Wi-Fi
names and settings stay in BRB's preferences on your Mac. There is no analytics,
no account and no network access otherwise.

## Limitations

No software alarm stops a determined thief. Holding the power button, or force-quitting
from another admin account, ends it. BRB is a deterrent and an attention-getter: it
makes grabbing your laptop loud and embarrassing.

## Troubleshooting

- **The menu says "Phone alerts (ntfy): fix address…".** The saved address can't work, so
  phone alerts are off. Click it and enter the full topic URL.
- **macOS asks for Location, notification or camera permission again after an update.**
  The app is signed ad hoc rather than with an Apple Developer ID, so macOS can treat a new
  build as a new app. Allow it again.
- **"Allow Location for BRB in System Settings…" in the menu.** You declined
  Location. Click **Open Location Services Settings…** and turn BRB on.
- **Arming asks for my password every time.** You picked a lid option that keeps the Mac
  awake. Do the one-time admin setup, or choose **Let the Mac sleep**.
- **Nothing happens when I lock my screen on my café's network.** Check that the network
  is checked in the menu and the charger is plugged in.

### Uninstall

1. If you did the admin setup, choose **Admin setup done ✓ > Remove admin setup** first
   (or run `sudo rm /etc/sudoers.d/brb /etc/sudoers.d/plugguard`).
2. Quit BRB and drag it from Applications to the Trash.
3. If BRB ever quit while armed with a lid option on, make sure lid sleep is back
   on: `sudo pmset -a disablesleep 0`.
4. Optionally remove its settings: `defaults delete com.philfreo.BRB`.

BRB used to be called PlugGuard. Upgrading carries over its settings, photos folder and
admin setup automatically. Afterwards you can delete `PlugGuard.app` and run
`defaults delete com.philfreo.PlugGuard`, and turn **Launch at login** back on in BRB's
menu if you had it on.

## Contributing

Issues and pull requests are welcome. Build with `./scripts/build-app.sh` and test with
`swift test`; CI does both for every push and pull request, and tags named `v*` publish a
release with `BRB.zip`.

**Keep this README current:** every user-visible change (a new setting, a renamed menu
item, a new permission) updates the README in the same pull request, and the screenshots
when the screens change. `BRB_RENDER_SCREENSHOTS=docs/screenshots
build/BRB.app/Contents/MacOS/BRB` re-renders the alarm screen without showing
it or making a sound. It also redraws `docs/screenshots/menu.png` from the app's real menu code, with sample
settings (a saved "Starbucks" network) held only in memory, and `scripts/demo/render.sh` re-renders the cartoon at the top (`docs/brb-demo.mp4` with sound, `docs/demo.gif` as the silent preview). `open --env BRB_PREVIEW_OVERLAY=1 build/BRB.app` shows
the real alarm screen silently (dismiss it with Touch ID).

## License

[MIT](LICENSE)
