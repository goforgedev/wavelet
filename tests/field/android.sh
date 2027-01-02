#!/usr/bin/env bash
exec python3 -B "$(dirname "$0")/targets.py" "$1" android
