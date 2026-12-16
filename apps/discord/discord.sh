#!/bin/sh

exec lwapp "Discord" "https://discord.com/channels/@me"

# chromium --user-data-dir="${XDG_DATA_HOME:-$HOME/.local/share}/chromium-webapps" \
#          --profile-directory="discord" \
#          --app="https://discord.com/channels/@me"
