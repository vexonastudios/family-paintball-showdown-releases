# Chromebook build

Family Paintball Showdown has a separate Android export for Chromebooks that
support Google Play. It does not replace or modify the Windows export preset,
Windows executable, installer, updater, save location, or LAN protocol.

## Test build

The local test package is:

`builds/chromebook/FamilyPaintballShowdown-Chromebook.apk`

It is a debug-signed APK for private testing. Build it with:

```powershell
.\tools\package_chromebook_build.ps1
```

Godot 4.6.3 export templates, JDK 17 or newer, the Android SDK, and a configured
debug keystore are required. The script creates only the ignored
`builds/chromebook/` output and its SHA-256 file.

## Install on a Chromebook for testing

1. Confirm the Chromebook supports Android apps and install/update Google Play.
2. Enable the Linux development environment and ADB debugging in ChromeOS
   developer settings. ChromeOS may require a restart.
3. Copy the APK to Linux files and run:

   ```bash
   sudo apt install adb
   adb connect arc
   adb install -r FamilyPaintballShowdown-Chromebook.apk
   ```

4. Open **Family Paintball Showdown** from the ChromeOS launcher.

All computers in one LAN match must use compatible game versions. Automatic LAN
discovery uses local UDP broadcast/multicast and the Android package includes the
required Wi-Fi multicast permission. If a router or ChromeOS policy filters
broadcast traffic, use **Direct Connect** with the host's local IPv4 address.

Use a mouse and keyboard for the current FPS controls. The first physical-device
check should cover pointer capture, keyboard movement, fullscreen, audio, local
portrait selection, hosting, discovery, direct connect, and a complete match.

## Public installation and updates

For normal families, publish a release-signed Android App Bundle through Google
Play with Chromebook availability enabled. Google Play then installs and updates
the game normally. The Chromebook Updates screen therefore reports Google Play
as the update channel; it never runs the Windows executable-replacement updater.

The private release keystore and its passwords must be backed up securely and
must never be committed to this repository. Losing that key can prevent future
updates to the same Play Store app identity.
