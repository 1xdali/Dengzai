#!/bin/zsh
# Build only; never package, commit or push.
set -eu
cd "${0:A:h:h}"
DENGZAI_BUILD_MODE="${DENGZAI_BUILD_MODE:-fast}" zsh build.sh
APP="$PWD/dist/灯仔.app"
osascript <<'APPLESCRIPT'
if application id "local.dali.dengzai" is running then
    tell application id "local.dali.dengzai" to quit
    repeat 300 times
        if application id "local.dali.dengzai" is not running then return
        delay 0.1
    end repeat
    error "灯仔未正常退出，停止启动新版；未强制终止。"
end if
APPLESCRIPT
env -u ELECTRON_RUN_AS_NODE open "$APP"
