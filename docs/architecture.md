# Architecture

## Data flow
1. Phone boots -> KSU `service.d/90-muse-agent.sh` starts the root runner.
2. Runner (PPID 1, detached from any app) chroots into the proot Ubuntu rootfs
   and runs `reverse-ssh.sh`, which keeps an SSH reverse tunnel alive:
   server `127.0.0.1:2222` -> phone `127.0.0.1:5555` (adbd).
3. Server sshd gives the tunnel account no shell, reverse-forward only, and
   `ClientAliveInterval 30 / ClientAliveCountMax 2` so dead sessions are
   reaped in ~60s instead of squatting on port 2222.
4. The agent host side connects with `adb connect 127.0.0.1:2222`.
5. A phone-local agent (Python HTTP on 127.0.0.1:18080, started by the same
   runner) serves /ping /input /shot through a file-IPC runner executing the
   real /system/bin/input and screencap as root. The host reaches it via
   `adb forward tcp:18080 tcp:18080`.

## Optional layers (v3, Mika fusion — see docs/MIKA_FUSION.md)

The core above is Tier A and stays the trunk. Optional layers attach around
it; none of them replaces the code-level path or the red lines.

```
                         [Muse / Agent]
                              |
              +---------------+----------------+
              |                                |
     Skill + scripts (existing)        MCP Server (planned, P1)
     scripts/host/*.sh                 same actions as MCP tools,
              |                        auth = existing token + whitelist
              +---------------+----------------+
                              |
        +---------------------+----------------------+
        |                                            |
  Tier A · root (default)                    Tier B · no-root (planned)
  reverse SSH tunnel                         wireless-debugging pairing
  server 127.0.0.1:2222 -> adb 5555          -> adb channel (shell level)
  + phone agent 127.0.0.1:18080              subset: adb + verified Intent
  + KSU boot persistence / self-heal         + UI-tree locate fallback
        |                                    no agent, no persistence
        +---------------------+----------------------+
                              |
                     Control ladder (both tiers)
     Intent > adb/agent > UI-tree locate > OCR/vision locate
     screenshot = verification only; fallback steps logged
     as "unverified path" in the redacted run record (JSON export, P1)
```

- **Tier B** lowers the entry barrier (no root, no server) at the cost of
  persistence and the root agent; the doctor/self-check reports which tier
  is usable instead of failing outright.
- **MCP Server** is a second front door to the same whitelisted actions,
  not a new control path: same policy file, same stop points.
- **Virtual display** (Mika's background screen) is noted as a possible
  Tier B execution surface in the far future only; not in the current design.

## Vision layer & overlay capsule (v3.1 — see docs/VISION_LAYER.md, docs/OVERLAY.md)

Both attach to the phone-local agent; neither changes the trunk above.

**Vision layer** (fallback execution when the code path cannot proceed —
triggers, no-go zones and model order are specified in
docs/VISION_LAYER.md). The agent grows four pieces:

- `/shot` gains downsampling (width 720–1080, JPEG q≈70) before a frame
  leaves the phone; coordinates are scaled back to full resolution, with
  an optional second-pass crop for precise locating.
- `/seq` steps carry an **expected anchor** (text/element that should
  appear after the step); the end of a sequence is verified against the
  anchors and reported as settled / uncertain / stale.
- A **local scroll-read loop** runs on the phone: swipe → screenshot →
  on-device OCR → item text, repeated until the list ends or a screen cap
  is hit, returning one compact text list per call. OCR text never leaves
  the phone in this loop; the cloud side only picks from the list.
- The control ladder the agent serves is the one in the diagram above,
  extended at the tail: Intent > adb/agent > UI tree > OCR > vision.

**Overlay capsule** (the agent's local status surface + physical stop
button, specified in docs/OVERLAY.md). The agent holds a state machine
(IDLE / OPERATING / PAUSED / NEED_USER / DONE / ERROR) and double-writes
every transition to a state file
(`/data/adb/phone_tunnel/agent_state.json`, atomic rename) — the file is
the recovery source after an agent restart. New endpoints: `/state`,
`/task/start|update|need-user|finish|heartbeat`, `/pause|resume|stop`;
`/seq` checks the pause flag between steps, and the runner checks a
`PAUSE` flag file before every input (dual-channel stop). A small
companion app (implemented, real-device verified, `android/companion/`) only **reads** `/state`
over loopback (500ms poll) and calls pause/resume/stop — it holds no
execution capability, and it does not depend on the tunnel: if the server
heartbeat stops for 15s the agent pauses itself and the capsule shows
ERROR ("lost contact, stopped on its own").

## Why code-level first
Deterministic commands (adb, Intent, HTTP) are verifiable and repeatable.
Coordinate tapping from screenshots is the fallback for when no state can be
read, not the default.

## Measured on the author's device (reference only)
- agent /ping ~0.1s server-side; one merged adb session for 3 commands ~0.25s
  vs ~0.45s separate; the real bottleneck was one ssh round trip per step
  (3-6s), so batch steps into a single call.


## Multi-device (2026-12-05 expansion)
Three device classes, one control plane:
- **Phone (primary, rooted)**: full stack as above - tunnel 2222, root runner, agent.
- **Tablet (secondary, no root)**: reverse tunnel 2224 -> tablet adb 3455,
  best-effort keep-alive (plugged-in + battery-optimization off), no root
  runner, lock-screen (real PIN) makes screenshots black. See docs/TABLET.md.
- **PC (Windows)**: Tailscale + SSH for terminal/files (Session 0, no mouse),
  plus an interactive-session desktop agent for mouse/keyboard over
  loopback + SSH -L / Tailscale. See docs/COMPUTER_CONTROL.md.
