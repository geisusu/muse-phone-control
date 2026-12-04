# Troubleshooting (all hit in real testing)

## Tunnel process keeps dying when hosted by the terminal app
A tunnel ssh started inside a proot terminal app gets reaped with the app's
process group (sometimes within minutes, exit 0, no error).
Fix: run it from a root runner whose PPID is 1 (KSU service.d), not from the app.

## chroot runner spins with rc=127
A bare chroot has no Ubuntu environment, so bash cannot find ssh/date/sleep.
Fix: `chroot $ROOTFS /usr/bin/env -i HOME=/root PATH=/usr/bin:/usr/sbin:/bin:/sbin /bin/bash tunnel.sh`

## Port 2222 squatted by a zombie session ("remote forward failure")
When the phone side dies without a FIN, the server sshd session can hold 2222
for ~2h. Fix on the server: `ClientAliveInterval 30` + `ClientAliveCountMax 2`
for the tunnel user (~60s reaping). Check for zombie sessions before blaming
the phone or adb.

## adb says "more than one device" / emulator-5554
The phone's own adb server auto-registers its local adbd as `emulator-5554`
(same device). Local tools must pass `-s 127.0.0.1:5555`.
NEVER `adb disconnect` the emulator-5554 alias: it tears down the 5555
transport too.

## Health checks that fight the connection
Do not reconnect on a timer unconditionally. Check `adb devices` first;
only `adb connect` when the transport is actually gone.


## Tablet tunnel (2224) down, phone (2222) fine
Usually the tablet side died: unplugged for hours -> lock/sleep kills the
tunnel process and no-root keep-alive cannot restart it. Plug the tablet in,
unlock, restart its tunnel app. Server-side zombie rules are the same as 2222.

## Tablet screenshot is black
Real PIN lock screen: screencap returns black while locked. Unlock first;
do not treat a black frame as an app state.

## PC: SSH works but cannot click anything
Expected. The SSH server runs in Session 0 and cannot see the interactive
desktop. Mouse/keyboard needs the desktop agent running inside the logged-in
user session (docs/COMPUTER_CONTROL.md route B).

## PC: authorized_keys permission errors (Windows OpenSSH)
Admin accounts authenticate against C:\ProgramData\ssh\administrators_authorized_keys,
not the user file. Fix ACLs with icacls from an admin CMD; success looks like
"Successfully processed 1 files".
