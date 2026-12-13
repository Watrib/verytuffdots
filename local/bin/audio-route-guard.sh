#!/usr/bin/env bash
# Keeps the built-in analog sink on the best available output port,
# re-registers it as the default sink if WirePlumber loses it, and clears
# a stale mute that WirePlumber applies when it restores a muted route.
#
# Workaround for WirePlumber storing incomplete/muted route state for this
# laptop's duplex analog profile. A mute is only cleared when the output
# port has changed (the bug's signature), so a mute the user sets on a
# stable port is left alone.
set -u

CARD_NAME="alsa_card.pci-0000_00_1b.0"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/audio-route-guard"
STATE_FILE="$STATE_DIR/last-port"

fix() {
  python3 - "$CARD_NAME" "$STATE_FILE" <<'PY'
import json
import os
import subprocess
import sys
import time

card_name = sys.argv[1]
state_file = sys.argv[2]


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(0)
    return r.stdout


def find_sink(sinks):
    for s in sinks:
        props = s.get("properties") or {}
        if props.get("device.name") == card_name or card_name in (s.get("name") or ""):
            return s
    return None


try:
    cards = json.loads(run(["pactl", "--format=json", "list", "cards"]))
    sinks = json.loads(run(["pactl", "--format=json", "list", "sinks"]))
except Exception:
    sys.exit(0)

card = next((c for c in cards if c.get("name") == card_name), None)
if card is None:
    sys.exit(0)

# Highest-priority output port that is available (or not yet probed).
best = None
for name, port in (card.get("ports") or {}).items():
    if "output" not in name:
        continue
    avail = (port.get("availability") or "").lower()
    # PipeWire reports these as "available", "not available"
    # and sometimes the literal "availability unknown".
    confirmed = "unknown" not in avail and "not" not in avail and avail.endswith("available")
    if not confirmed and "unknown" not in avail:
        continue
    score = (confirmed, port.get("priority", 0))
    if best is None or score > best[0]:
        best = (score, name)
if best is None:
    sys.exit(0)
target_port = best[1]

sink = find_sink(sinks)
if sink is None:
    sys.exit(0)

first_run = not os.path.exists(state_file)
changed = False

if sink.get("active_port") != target_port:
    subprocess.run(["pactl", "set-sink-port", sink["name"], target_port])
    print("set port %s -> %s" % (sink["name"], target_port), flush=True)
    changed = True
    time.sleep(0.5)
    try:
        sink = find_sink(json.loads(run(["pactl", "--format=json", "list", "sinks"]))) or sink
    except Exception:
        pass
else:
    last_port = None
    try:
        with open(state_file, "r", encoding="utf-8") as fh:
            last_port = fh.read().strip() or None
    except OSError:
        pass
    if last_port and last_port != sink.get("active_port"):
        changed = True
    if first_run:
        changed = True

# Re-register the default sink if WirePlumber's default-nodes API lost it.
if subprocess.run(
    ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], capture_output=True
).returncode != 0:
    try:
        nodes = json.loads(run(["pw-dump"]))
    except Exception:
        sys.exit(0)
    sink_id = None
    for n in nodes:
        props = (n.get("info") or {}).get("props") or {}
        if props.get("node.name") == sink["name"]:
            sink_id = n.get("id")
            break
    if sink_id:
        subprocess.run(["wpctl", "set-default", str(sink_id)])
        print("set default sink id %s" % sink_id, flush=True)

# A mute that arrived with a port change is stale route state, not a choice.
if changed and sink.get("mute"):
    subprocess.run(["pactl", "set-sink-mute", sink["name"], "0"])
    print("cleared stale mute on %s" % sink["name"], flush=True)

os.makedirs(os.path.dirname(state_file), exist_ok=True)
try:
    with open(state_file, "w", encoding="utf-8") as fh:
        fh.write(sink.get("active_port") or target_port)
except OSError:
    pass
PY
}

fix

while true; do
  # React to card/server changes; the outer loop also re-checks every 10s.
  timeout 15 pactl subscribe 2>/dev/null | while IFS= read -r line; do
    case "$line" in
      *"on card"*|*"on server"*)
        sleep 0.2
        fix
        ;;
    esac
  done
  fix
done
