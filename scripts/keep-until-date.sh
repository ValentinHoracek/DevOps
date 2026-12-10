#!/usr/bin/env bash
# Prints the date (YYYY-MM-DD) of the night whose nightly destroy should be skipped.
# The nightly destroy window is 02:00-05:59 Prague time. Before 06:00 "tonight" is the current
# night (today's date), from 06:00 it is the coming night (tomorrow's date).
# Usage: keep-until-date.sh [PRAGUE_LOCAL_TIME]   |   keep-until-date.sh --self-test
set -euo pipefail
export TZ=Europe/Prague

keep_until_date() {
  local now="${1:-now}" hour today
  hour="$(date -d "$now" +%H)"
  today="$(date -d "$now" +%F)"
  if (( 10#$hour < 6 )); then
    echo "$today"
  else
    date -d "$today 12:00 + 1 day" +%F
  fi
}

self_test() {
  local pass=0 total=0 input expected got
  while read -r input expected; do
    total=$((total + 1))
    got="$(keep_until_date "$input")"
    if [[ "$got" == "$expected" ]]; then pass=$((pass + 1)); else echo "FAIL: $input -> $got (expected $expected)"; fi
  done <<'CASES'
2026-12-10T21:00 2026-12-11
2026-12-11T00:30 2026-12-11
2026-12-11T01:59 2026-12-11
2026-12-11T03:00 2026-12-11
2026-12-11T05:59 2026-12-11
2026-12-11T06:00 2026-12-12
2027-03-28T01:30 2027-03-28
2027-10-31T02:30 2027-10-31
CASES
  echo "$pass/$total passed"
  [[ "$pass" -eq "$total" ]]
}

if [[ "${1:-}" == "--self-test" ]]; then self_test; else keep_until_date "${1:-}"; fi
