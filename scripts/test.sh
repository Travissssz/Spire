#!/usr/bin/env bash
# Runs the unit tests. Integration tests get added here in a later phase.
set -euo pipefail
cd "$(dirname "$0")/.."
swift test "$@"
