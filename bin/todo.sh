#!/bin/sh
chromium --user-data-dir="$XDG_DATA_HOME/chromium-webapps" \
         --profile-directory="appify" \
         --app=https://to-do.live.com/tasks/myday
