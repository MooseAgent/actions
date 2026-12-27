#!/usr/bin/env bash
# smoke.sh <image>: runs image once.
set -euo pipefail
docker run --rm "$1"
