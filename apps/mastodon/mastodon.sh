#!/bin/sh

exec lwapp "Mastodon" "https://mastodon.social/home"

# chromium --user-data-dir="$XDG_DATA_HOME/chromium-webapps" \
#          --profile-directory="appify" \
#          --app=https://mastodon.social/home
