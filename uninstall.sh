#!/bin/bash
# Remove the ABC Switch LaunchAgent, the app, and its logs.
set -uo pipefail

label="com.hnrobert.abc-switch"
app="$HOME/Applications/ABC Switch.app"
plist="$HOME/Library/LaunchAgents/$label.plist"

launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
rm -f "$plist"
rm -rf "$app"
rm -f "$HOME/Library/Logs/abc-switch.log" "$HOME/Library/Logs/abc-switch.err"

# The Input Monitoring entry is stored by TCC and cannot be removed from here;
# drop "ABC Switch" from System Settings > Privacy & Security > Input Monitoring by hand.
echo "Removed $plist, $app and the logs."
