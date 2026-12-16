#!/bin/sh

exec lwapp "LeChat" "https://chat.mistral.ai/chat"

# chromium --user-data-dir="${XDG_DATA_HOME:-$HOME/.local/share}/chromium-webapps" \
#          --profile-directory="lechat" \
#          --app="https://chat.mistral.ai/chat"
