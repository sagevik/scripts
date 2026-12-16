#!/bin/sh

exec lwapp "WhatsApp" "https://web.whatsapp.com/"

# chromium --user-data-dir="${XDG_DATA_HOME:-$HOME/.local/share}/chromium-webapps" \
#          --profile-directory="whatsapp" \
#          --app="https://web.whatsapp.com/"
