#!/bin/bash
# Build ABC Switch, install it to ~/Applications, load it as a LaunchAgent.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
label="com.hnrobert.abc-switch"
app_src="$here/build/ABC Switch.app"
app_dst="$HOME/Applications/ABC Switch.app"
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

"$here/build.sh" > /dev/null

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
rm -rf "$app_dst"
ditto "$app_src" "$app_dst"

cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$app_dst/Contents/MacOS/abc-switch</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>ProcessType</key>
  <string>Interactive</string>
  <key>StandardErrorPath</key>
  <string>$HOME/Library/Logs/abc-switch.err</string>
</dict>
</plist>
EOF

launchctl bootout "$domain/$label" 2> /dev/null || true
launchctl bootstrap "$domain" "$plist"

cat <<MSG
Installed $app_dst
Loaded   $plist

Next (one-time, must be done by hand):
  1. System Settings > Privacy & Security > Input Monitoring
     add "ABC Switch" from ~/Applications and turn it on.
  2. Restart the agent so it picks up the grant:
       launchctl kickstart -k $domain/$label
  3. Switch to another input source, press left Control / Option / Command,
     then check the log:
       tail -5 ~/Library/Logs/abc-switch.log
MSG
