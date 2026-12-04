#!/bin/sh
# Call the phone-local agent: agent.sh ping | shot | input ... | task ...
# Task lifecycle subcommands drive the overlay capsule (docs/OVERLAY.md):
#   agent.sh state
#   agent.sh task-start  '{"task_title":"...","target_pkg":"...","target_app":"...","total_steps":7}'
#   agent.sh task-update '{"action_text":"...","step":3}'
#   agent.sh task-need-user '{"need_user_type":"payment","action_text":"..."}'
#   agent.sh task-finish '{"result":"..."}'
#   agent.sh pause | resume | stop
set -eu
cd "$(dirname "$0")/../.." && [ -f .env ] && . ./.env
P="${AGENT_PORT:-18080}"
"$(dirname "$0")/adb.sh" forward "tcp:$P" "tcp:$P" >/dev/null
AUTH="Authorization: Bearer ${AGENT_TOKEN:-}"
post() { curl -fs -H "$AUTH" -H 'Content-Type: application/json' -d "${2:-{\}}" "http://127.0.0.1:$P$1"; }
case "${1:-}" in
  ping) curl -fs -H "$AUTH" "http://127.0.0.1:$P/ping" ;;
  shot) curl -fs -H "$AUTH" "http://127.0.0.1:$P/shot" -o shot.jpg && echo shot.jpg ;;
  input) shift; curl -fs -H "$AUTH" -H 'Content-Type: application/json' -d "$1" "http://127.0.0.1:$P/input" ;;
  seq) shift; curl -fs -H "$AUTH" -H 'Content-Type: application/json' -d "{\"steps\":$1}" "http://127.0.0.1:$P/seq" ;;
  state) curl -fs -H "$AUTH" "http://127.0.0.1:$P/state" ;;
  task-start) shift; post /task/start "${1:-}" ;;
  task-update) shift; post /task/update "${1:-}" ;;
  task-need-user) shift; post /task/need-user "${1:-}" ;;
  task-finish) shift; post /task/finish "${1:-}" ;;
  task-heartbeat) post /task/heartbeat ;;
  pause) post /pause "${2:-}" ;;
  resume) post /resume ;;
  stop) post /stop ;;
  *) echo "usage: agent.sh ping|shot|input '<json>'|seq '<json steps array>'|state|task-start|task-update|task-need-user|task-finish|task-heartbeat|pause|resume|stop"; exit 2 ;;
esac
