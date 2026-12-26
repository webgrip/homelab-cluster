#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
exec python3 -B -m unittest -b tests/test_guard_secrets.py
