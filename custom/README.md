# Mik's custom IINA settings

Personal settings for the IINA build of this `custom` branch. They are not
part of the app code: IINA reads them from the user's Library folder.

## Key bindings: `input_conf/INA Mik Custom.conf`

Copy of `~/Library/Application Support/com.colliderli.iina/input_conf/INA Mik Custom.conf`.

Differences from the IINA defaults worth knowing:

| Shortcut | Action |
| --- | --- |
| ⇧⌥D (`Alt+D`) | Delete current file (move to Trash) |
| ⌫ (`BS`) | Reset speed to 1.0 (replaces ⌘\\) |
| ⌥X / ⌥C / ⌥S | Clip: mark in / mark out / save (needs this branch's build) |
| ⇧⌥S (`Alt+S`) | Clip: save for sharing, as an MP4 Telegram plays, subtitles drawn on the video (needs this branch's build) |

In this format an uppercase letter means Shift: `Alt+D` is ⇧⌥D, `Meta+D` is ⌘⇧D.

### Install on a machine (instructions for an agent)

1. Quit IINA (`osascript -e 'quit app "IINA"'`): it rewrites its preferences on exit.
2. Copy the file, backing up any existing one with the same name:

   ```sh
   DIR="$HOME/Library/Application Support/com.colliderli.iina/input_conf"
   mkdir -p "$DIR"
   [ -f "$DIR/INA Mik Custom.conf" ] && cp "$DIR/INA Mik Custom.conf" "$DIR/INA Mik Custom.conf.bak"
   cp "custom/input_conf/INA Mik Custom.conf" "$DIR/"
   ```

3. Make it the active configuration (the name is the file name without `.conf`):

   ```sh
   defaults write com.colliderli.iina currentInputConfigName "INA Mik Custom"
   ```

4. Open IINA and check under Settings → Key Bindings that "INA Mik Custom" is selected,
   and that the File menu shows ⇧⌥D next to "Delete Current File".

### Update this copy

After changing shortcuts in IINA, copy the file back from the Library folder to
`custom/input_conf/` and commit it on the `custom` branch.

## Reopen the videos at launch (this branch's build)

When IINA quits, `SavedSession` (`iina/SavedSession.swift`) saves the files open in a window, whether each one was paused,
in full screen or in music mode, and the frame of its window. When IINA is launched without a file to open, it opens them
again in place of the welcome window. The playback position is not part of it: mpv's watch later files already restore it.

Both only work with Settings → General → History → "Resume last playback position" on
(`defaults write com.colliderli.iina resumeLastPosition -bool true`, turned on for Mik on 2026-12-02). With this setting
off, nothing is saved or reopened. The list is stored in the `iinaSavedSession` preference and forgotten as soon as it is
read, so that a file making IINA crash is not opened again at every launch.

## Delete the current file once it is left (this branch's build)

`delete-current-file` (⇧⌥D, also File → Delete Current File) no longer moves the file to the trash at once: it marks it,
playback goes on, and the OSD says so (without the file name) until the file is left or the deletion cancelled (other
messages show over it, then it comes back). The file is moved to the trash once it is no longer played: another file is
played (next, previous, end of the file), its window is closed or IINA quits. Its playlist entry is removed once the
next file has started, and once it plays the OSD shows "Moved to Trash : <name of the trashed file>" for 4 seconds (not
when the file is trashed because its window is closed or IINA quits). Pressing ⇧⌥D again on the same file cancels the
deletion. A marked file is not saved in the session reopened at launch. Code:
`PlayerCore.toggleDeletionMarkOfCurrentFile()` and the calls of `trashFileMarkedForDeletion()`.
`delete-current-file-hard` still deletes at once.

## Close the window at the end of the last file (this branch's build)

The default of Settings → General → "Keep window open after playback finishes" (`keepOpenOnFileEnd`) is off: once the last
file of the playlist has been played, its window closes. If no other player window is open, IINA then shows what it shows
when launched without a file (the welcome window, as set in "Action after launch"), instead of staying without a window.
Code: `PlayerCore.idleActiveChanged()`. Turning the setting back on keeps the last frame on screen, as upstream does.

## Library check: `check_bundle_dylibs.sh`

Lists the libraries the built app needs but does not contain, and fails if there are any.
Custom Rebase runs it after the Release build, so that a broken app is never installed.

`other/download_libs.sh` downloads the libraries of the *next* IINA version, not those of the
tag being built. On 2026-11-25 the new set needed `libssl.4.dylib`, which the 1.5.1 project does not
copy into the app, and the installed app could not be opened. The Custom Rebase recipe therefore only
downloads the libraries when upstream changes `iina.xcodeproj` or `other/download_libs.sh`, or when
`deps/lib` is empty. To repair `deps/lib`, copy the dylibs of the official DMG of the tag being built (its
`IINA.app/Contents/Frameworks`, as on 2026-12-02 for 1.5.2), or of a working app built from the same tag.
