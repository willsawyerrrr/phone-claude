#!/bin/sh
# Compares text-to-speech voices on the same prompts.
#
# Usage:
#   ./audition.sh render [voice ...]          write 16 kHz WAVs to ./audition/
#                                             and print each voice's real-time factor
#   ./audition.sh call [--prompts a,b|all] [--voices voice,...] [--no-shuffle]
#                                             ring the phone and play the voices
#                                             blind, then print which was which
#
# `call` needs the stack up (`./up.sh`) and `pnpm install` run at the repo root;
# it reaches the VM's loopback-only ARI and pipeline API through an SSH tunnel
# to `VPS_SSH` (default `root@phone-claude-vps.tail8e5593.ts.net`), and runs
# under `load-env` with the mounted 1Password Environment file
# `~/willsawyerrrr.dev/phone-claude/.env`.
set -eu
cd "$(dirname "$0")"

case "${1:-}" in
  render)
    shift
    mkdir -p audition
    HOST_LAN_IP="${HOST_LAN_IP:-127.0.0.1}" exec docker compose run --rm --no-deps \
      -v "$PWD/audition:/out" voice-pipeline python -m voice_pipeline.audition /out "$@"
    ;;
  call)
    shift
    vps="${VPS_SSH:-root@phone-claude-vps.tail8e5593.ts.net}"
    sock="$(mktemp -u)"
    ssh -fNM -S "$sock" -o ExitOnForwardFailure=yes \
      -L 8088:127.0.0.1:8088 -L 8080:127.0.0.1:8080 "$vps"
    trap 'ssh -S "$sock" -O exit "$vps" 2>/dev/null' EXIT
    "$HOME/willsawyerrrr.dev/platform/main/scripts/load-env" \
      "$HOME/willsawyerrrr.dev/phone-claude/.env" -- \
      env ARI_URL=http://localhost:8088 PIPELINE_URL=http://localhost:8080 \
      pnpm --dir ../mcp-server audition "$@"
    ;;
  *)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
