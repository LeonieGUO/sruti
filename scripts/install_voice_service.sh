#!/bin/zsh
# Install / uninstall the Śruti local voice cloning service as a macOS LaunchAgent.
# Usage:
#   ./scripts/install_voice_service.sh            # install & start (clone mode)
#   ./scripts/install_voice_service.sh uninstall  # stop & remove
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LABEL="com.vyutpatti.sruti-voice"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
VENV_PY="${SRUTI_VOICE_PY:-$HOME/.local/venvs/sruti-voice/bin/python}"
MODEL="${SRUTI_VOICE_MODEL:-mlx-community/Qwen3-TTS-12Hz-0.6B-Base-8bit}"
HF_DIR="$HOME/.cache/sruti-voice/hf"
LOG_DIR="$HOME/Library/Logs/sruti"

if [[ "${1:-}" == "uninstall" ]]; then
  launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
  rm -f "$PLIST"
  echo "Removed ${LABEL}"
  exit 0
fi

[[ -x "$VENV_PY" ]] || { echo "Missing $VENV_PY — create the venv and pip install mlx-audio first."; exit 1; }
mkdir -p "$HF_DIR" "$LOG_DIR" "$(dirname "$PLIST")"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${VENV_PY}</string>
        <string>${ROOT_DIR}/scripts/voice_server.py</string>
        <string>--mode</string><string>clone</string>
        <string>--model</string><string>${MODEL}</string>
        <string>--preload</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>HF_HOME</key><string>${HF_DIR}</string>
        <key>HF_HUB_DISABLE_TELEMETRY</key><string>1</string>
    </dict>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>ProcessType</key><string>Background</string>
    <key>StandardOutPath</key><string>${LOG_DIR}/voice_server.log</string>
    <key>StandardErrorPath</key><string>${LOG_DIR}/voice_server.log</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
# bootout is asynchronous; retry bootstrap until the old job is gone
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null; then break; fi
  sleep 1
done
launchctl print "gui/$(id -u)/${LABEL}" >/dev/null 2>&1 || { echo "Failed to start ${LABEL}"; exit 1; }
echo "Installed & started ${LABEL} (model: ${MODEL})"
echo "Logs: ${LOG_DIR}/voice_server.log"
