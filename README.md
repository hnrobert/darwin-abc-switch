# darwin-abc-switch

Switch to ABC on ctrl / option / command being pressed.

A tiny macOS daemon (single Swift file) that switches the keyboard input source
to **ABC** the moment the **left Control**, **left Option** or **left Command**
key goes down, and switches back to the previous input source once the last of
those keys is released. The switch happens on key-down, not on key-up, and
costs about 0.3–0.5 ms.

## Requirements

- macOS with the **ABC** keyboard layout enabled
  (System Settings > Keyboard > Input Sources).
- Xcode Command Line Tools (`swiftc`, `codesign`).
- One-time **Input Monitoring** permission.

Built and verified on macOS 27.3 (arm64).

## Install

```bash
./install.sh
```

This builds `build/ABC Switch.app`, copies it to `~/Applications/ABC Switch.app`,
writes `~/Library/LaunchAgents/com.hnrobert.abc-switch.plist` and loads it. The
agent starts at login and is restarted by launchd if it exits.

Then grant the permission by hand (one-time):

1. Open **System Settings > Privacy & Security > Input Monitoring**.
2. If **ABC Switch** is listed, turn it on. Otherwise press **+**, press
   `⇧⌘G` in the file dialog, enter `~/Applications`, and add **ABC Switch**.
3. Restart the agent, because a process that started before the grant never
   receives events:

   ```bash
   launchctl kickstart -k gui/$(id -u)/com.hnrobert.abc-switch
   ```

## Verify

Switch to another input source (for example Pinyin), press left Command, and
type. The letters should come out as plain ASCII.

Every switch is logged with its duration:

```bash
tail -5 ~/Library/Logs/abc-switch.log
```

```text
2026-12-31 06:32:52 +0000 switch #1 status=0 387328us now=com.apple.keylayout.ABC
2026-12-31 06:32:53 +0000 switch #2 status=0    468us now=com.apple.keylayout.ABC
2026-12-31 06:32:53 +0000 switch #3 status=0    300us now=com.apple.keylayout.ABC
2026-12-31 06:32:53 +0000 restore #1 status=0   310us now=com.apple.inputmethod.SCIM.ITABC
```

`status=0` means `TISSelectInputSource` succeeded. `switch` lines are the
key-down switches to ABC; `restore` lines are the key-up switches back (only
written when the input source before the press was not ABC). The first call
after launch takes about 400–700 ms (lazy initialization of the text input
system); every later call takes 300–800 µs.

## Uninstall

```bash
./uninstall.sh
```

Remove the **ABC Switch** entry from Input Monitoring by hand; TCC entries
cannot be deleted from a script.

## How it works

```mermaid
flowchart LR
    K["Keyboard"] --> H["HID"] --> T["Session event tap<br>ABC Switch"] --> A["Frontmost app"]
    T -. "flagsChanged, left ⌃ / ⌥ / ⌘ newly down" .-> S["TISSelectInputSource(ABC)<br>~0.3 ms"]
    T -. "flagsChanged, last of them released" .-> R["TISSelectInputSource(saved)<br>only if it was not ABC"]
```

1. **Event tap.** `CGEvent.tapCreate` installs a listen-only tap on
   `.cgSessionEventTap` at `.headInsertEventTap`, interested only in
   `flagsChanged`. Modifier keys arrive as `flagsChanged` events, and the tap
   runs before the event is delivered to the frontmost application.

2. **Left vs. right.** The low 16 bits of `CGEventFlags` are the
   device-dependent modifier bits from `IOLLEvent.h`. Left Control, Command
   and Option are `0x01`, `0x08` and `0x20`. The program keeps the set of
   trigger keys currently held and triggers on keys that are newly set
   (`pressed = now & ~previous`), so it fires exactly once per key-down.

3. **Switch.** When the first trigger key of a chord goes down and the current
   input source is not ABC, the current source is remembered in `saved`. The
   callback then calls `TISSelectInputSource` synchronously with the
   `TISInputSource` whose `kTISPropertyInputSourceID` is
   `com.apple.keylayout.ABC`. The source is resolved once at launch. Nothing is
   forked or exec'd on the hot path.

4. **Restore.** When the last held trigger key comes up and `saved` is set, it
   is selected again. If ABC was already current before the press, nothing is
   restored. Holding several trigger keys at once counts as one press: only the
   first key-down switches and only the final key-up restores.

5. **Keep-alive.** A 2-second timer re-enables the tap if the system disabled
   it (timeout, or missing Input Monitoring permission) and retries tap
   creation if it failed at launch. Because a disabled tap may have missed a
   key-up, `saved` is restored at that point.

The switch on key-down is unconditional: every press of one of the three
modifiers selects ABC, even if ABC is already current. That keeps the hot path
small; the restore only reads the current source once per press.

## Why not the alternatives

| Approach | Why not |
| --- | --- |
| Karabiner-Elements rule with `shell_command` | Spawns a shell plus an external tool per keypress; tens of milliseconds. Also takes over every keyboard device. |
| `im-select` / `macism` on a hotkey | Same shell cost; these are command-line tools, not listeners. |
| `NSEvent.addGlobalMonitorForEvents` | Monitor callbacks are delivered asynchronously after the event; still needs Input Monitoring. |
| Active (filtering) event tap | Can modify or swallow events; unneeded here and a bigger blast radius. |

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| Log shows `tap was disabled, re-enabled (no Input Monitoring permission yet?)` | Input Monitoring is not granted. Grant it, then `launchctl kickstart -k gui/$(id -u)/com.hnrobert.abc-switch`. |
| Permission granted, still nothing | The process predates the grant. Run the `kickstart -k` above; the PID must change. |
| Log shows `FATAL: com.apple.keylayout.ABC not found` | Add the ABC keyboard layout in System Settings > Keyboard > Input Sources. launchd restarts the agent on its own. |
| `Killed: 9` when launched | The binary is signed with an identity amfid rejects. Build with `build.sh`, which signs ad-hoc. |
| One switch is slow (about 400 ms) | Only the first call after launch. Harmless; the next key-down is fast. |
| Right-hand modifiers also trigger | A few keyboards report left and right modifiers as the same key. Nothing the program can tell apart. |

## Known limitations

- **Secure input.** While a password field has focus (or an app enables secure
  keyboard entry), macOS delivers no key events to event taps. The program
  stays running and resumes afterwards.
- **Ad-hoc signature.** On this machine an `Apple Development` identity made
  `amfid` log `The signature on the file is invalid` and SIGKILL the binary at
  exec, so `build.sh` signs ad-hoc. TCC binds the grant to the code hash, so
  **every rebuild requires re-granting Input Monitoring** and a `kickstart -k`.
- **Other input-source tools.** Anything else that switches input sources
  (`im-select`, Input Source Pro, a shortcut) is not blocked; the next press
  of a left modifier switches to ABC, and its release goes back to whatever
  was current right before that press.
- **Left only.** Right Control, Option and Command are deliberately ignored.

## Files

| Path | Purpose |
| --- | --- |
| `main.swift` | The whole program. |
| `build.sh` | Compiles and signs `build/ABC Switch.app`. |
| `install.sh` | Builds, installs to `~/Applications`, writes and loads the LaunchAgent. |
| `uninstall.sh` | Unloads the agent and removes app and logs. |
| `~/Library/Logs/abc-switch.log` | One line per switch. Truncated at startup when above 5 MB. |
| `~/Library/Logs/abc-switch.err` | launchd's stderr capture for the agent. |

## License

See [LICENSE](LICENSE).
