# Security

## Never commit
- SSH private keys, adbkey, tokens, passwords, cookies, API keys
- Real server IP/domain, tunnel topology, real usernames
- Device serial, IMEI, MAC, Android ID, account names
- Screenshots, logcat, shell history, HTTP request/response dumps
Scan the WHOLE git history before going public, not just current files.
If a credential ever leaked: rotate it; rewriting history alone is not enough.

## Defaults that must stay
- adb and the agent bind 127.0.0.1 only. Never 0.0.0.0, never public.
- Tunnel account: no shell, no agent forwarding, reverse-forward to
  127.0.0.1:5555 only, dedicated revocable key.
- Agent requires a random token and an action whitelist; no arbitrary shell,
  no file read/write endpoints.
- Root scripts: fixed, auditable, user-installed. No curl|sh, no unsigned
  auto-update, no setenforce 0. Provide uninstall + a kill switch.
- The Skill is not a security boundary: it must call whitelisted wrappers
  only and confirm before send/delete/install/payment actions.

## Scope
Use only on devices you own or are authorized to test.


## PC / unattended access (added 2026-12-05)
- Unattended remote access + autonomous execution is high risk: anyone with
  the channel controls the machine. SSH: public-key only, password auth off.
- Desktop agent: loopback only + random token + action whitelist; reach it
  via SSH -L or Tailscale, never a public port forward.
- Tailscale: login keys expire (~6 months) - re-authorize promptly and audit
  the device list when you do; use ACLs to limit which devices can talk.
- The same stop-and-ask red lines apply on PC: payment, captchas, sliders,
  banking - the agent stops and asks the user.
