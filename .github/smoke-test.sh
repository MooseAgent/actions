#!/usr/bin/env bash
# smoke-test.sh <image>: runs image once.
set -euo pipefail
docker run --rm "$1"
