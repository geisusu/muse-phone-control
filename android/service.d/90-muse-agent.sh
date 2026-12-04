#!/bin/sh
# KSU service.d entry (late_start service): start tunnel runner + agent runner.
# Place in /data/adb/service.d/ with mode 755. Also keeps adbd on tcp 5555.
[ "$(getprop service.adb.tcp.port)" = "5555" ] || { setprop service.adb.tcp.port 5555; stop adbd; start adbd; }
/data/adb/phone_tunnel/run.sh &
/data/adb/phone_tunnel/agent_run.sh &
/data/adb/phone_tunnel/android_runner.sh &
