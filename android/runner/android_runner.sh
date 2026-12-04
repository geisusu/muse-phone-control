#!/system/bin/sh
# Phone-local agent, Android half (template; live version measured working).
# Root shell loop: polls cmd.json in the agent dir inside the proot rootfs,
# executes the action with real Android binaries, writes resp.json.
# Actions: tap | swipe | key | shot | start | text | ime
#   start {"pkg","act"}  -> am start -n pkg/act   (pkg/act charset-validated)
#   text  {"msg"}        -> switch to ADBKeyboard, broadcast ADB_INPUT_TEXT
#                           (the only reliable way to type CJK text via adb)
#   ime   {"ime"}        -> ime set <ime>  (use it to restore the user's IME)
[ -f /data/adb/phone_tunnel/mpc.env ] && . /data/adb/phone_tunnel/mpc.env
ROOTFS="${PHONE_ROOTFS:-/data/data/YOUR_PROOT_APP/files/runtime/rootfs}"
DIR="$ROOTFS/root/workspace/agent"
CMD=$DIR/cmd.json
RESP=$DIR/resp.json
mkdir -p "$DIR"
LOCK=/data/adb/phone_tunnel/runner.lock
if ! mkdir "$LOCK" 2>/dev/null; then
  op=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -n "$op" ] && kill -0 "$op" 2>/dev/null; then exit 0; fi
  rm -rf "$LOCK"; mkdir "$LOCK" || exit 0
fi
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT
echo '{"id":0,"ok":true,"note":"runner start"}' > "$RESP"
last_id=0
while true; do
  if [ -f "$CMD" ]; then
    id=$(sed -n 's/.*"id": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
    if [ -n "$id" ] && [ "$id" != "$last_id" ]; then
      last_id=$id
      type=$(sed -n 's/.*"type": *"\([^"]*\)".*/\1/p' "$CMD" | head -1)
      ok=true
      case "$type" in
        tap)
          x=$(sed -n 's/.*"x": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          y=$(sed -n 's/.*"y": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          /system/bin/input tap "$x" "$y" || ok=false ;;
        swipe)
          x1=$(sed -n 's/.*"x1": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          y1=$(sed -n 's/.*"y1": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          x2=$(sed -n 's/.*"x2": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          y2=$(sed -n 's/.*"y2": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          ms=$(sed -n 's/.*"ms": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          /system/bin/input swipe "$x1" "$y1" "$x2" "$y2" "${ms:-300}" || ok=false ;;
        key)
          code=$(sed -n 's/.*"code": *\([0-9]*\).*/\1/p' "$CMD" | head -1)
          /system/bin/input keyevent "$code" || ok=false ;;
        start)
          pkg=$(sed -n 's/.*"pkg": *"\([^"]*\)".*/\1/p' "$CMD" | head -1)
          act=$(sed -n 's/.*"act": *"\([^"]*\)".*/\1/p' "$CMD" | head -1)
          case "$pkg" in *[!A-Za-z0-9._]*) ok=false ;; esac
          case "$act" in *[!A-Za-z0-9._/$]*) ok=false ;; esac
          if [ "$ok" = true ]; then /system/bin/am start -n "$pkg/$act" >/dev/null 2>&1 || ok=false; fi ;;
        text)
          msg=$(sed -n 's/.*"msg": *"\([^"]*\)".*/\1/p' "$CMD" | head -1)
          /system/bin/ime enable com.android.adbkeyboard/.AdbIME >/dev/null 2>&1
          /system/bin/ime set com.android.adbkeyboard/.AdbIME >/dev/null 2>&1 || ok=false
          sleep 0.5
          /system/bin/am broadcast -a ADB_INPUT_TEXT --es msg "$msg" >/dev/null 2>&1 || ok=false ;;
        ime)
          imev=$(sed -n 's/.*"ime": *"\([^"]*\)".*/\1/p' "$CMD" | head -1)
          case "$imev" in *[!A-Za-z0-9._/$]*) ok=false ;; esac
          if [ "$ok" = true ]; then /system/bin/ime set "$imev" >/dev/null 2>&1 || ok=false; fi ;;
        shot)
          /system/bin/screencap -p /data/local/tmp/_agent_shot.png || ok=false
          cp /data/local/tmp/_agent_shot.png "$DIR/_s.png" || ok=false
          chroot $ROOTFS /usr/bin/env -i PATH=/usr/bin:/bin /usr/bin/ffmpeg -y -loglevel error -i /root/workspace/agent/_s.png -vf scale=900:-1 -q:v 6 /root/workspace/agent/_s.jpg 2>/dev/null || ok=false
          base64 "$DIR/_s.jpg" > "$DIR/shot.b64" 2>/dev/null || ok=false
          rm -f /data/local/tmp/_agent_shot.png "$DIR/_s.png" "$DIR/_s.jpg" ;;
        *)
          ok=false ;;
      esac
      echo "{\"id\": $id, \"ok\": $ok, \"type\": \"$type\"}" > "$RESP.tmp"
      mv "$RESP.tmp" "$RESP"
    fi
  fi
  sleep 0.1
done
