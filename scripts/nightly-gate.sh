#!/usr/bin/env bash
# Decides what the scheduled "down" runs do. Prints one word, never the token.
#
#   nightly-gate.sh             nightly destroy gate: destroy | skip:not-in-window | skip:no-server | skip:keep-until-<date>
#   nightly-gate.sh --watchdog  daytime check:        ok:no-server | ok:keep-until-<date> | ok:started-today | alert:missed-destroy
#   nightly-gate.sh --self-test
#
# Env: LINODE_TOKEN (read-only is enough), SERVER_LABEL (default devops-server).
# Testing: NOW (Prague local time, e.g. 2026-12-11T02:30), INSTANCES_JSON (Linode API answer instead of a real call).
set -euo pipefail
export TZ=Europe/Prague

# Linode API answer for the platform server (filtered by label), or the test answer.
instances() {
  if [[ -n "${INSTANCES_JSON:-}" ]]; then
    echo "$INSTANCES_JSON"
    return
  fi
  : "${LINODE_TOKEN:?LINODE_TOKEN is not set}"
  curl --silent --show-error --fail \
    -H "Authorization: Bearer ${LINODE_TOKEN}" \
    -H "X-Filter: {\"label\": \"${SERVER_LABEL:-devops-server}\"}" \
    https://api.linode.com/v4/linode/instances
}

decide() {
  local mode="$1" now="${NOW:-now}" hour today json label tag count created cutoff
  hour="$(date -d "$now" +%H)"
  today="$(date -d "$now" +%F)"
  label="${SERVER_LABEL:-devops-server}"
  tag="keep-until-${today}"

  # Nightly window: 02:00-05:59 Prague. Schedule runs at other hours do nothing.
  if [[ "$mode" == "nightly" ]] && (( 10#$hour < 2 || 10#$hour > 5 )); then
    echo "skip:not-in-window"
    return
  fi

  # Plain assignments, so a failed API call or jq stops the script (set -e) instead of looking like "no server".
  json="$(instances)"
  count="$(jq --arg l "$label" '[.data[] | select(.label == $l)] | length' <<<"$json")"
  if (( count == 0 )); then
    [[ "$mode" == "nightly" ]] && echo "skip:no-server" || echo "ok:no-server"
    return
  fi

  if jq -e --arg l "$label" --arg t "$tag" 'any(.data[] | select(.label == $l) | .tags[]; . == $t)' <<<"$json" >/dev/null; then
    [[ "$mode" == "nightly" ]] && echo "skip:${tag}" || echo "ok:${tag}"
    return
  fi

  if [[ "$mode" == "nightly" ]]; then
    echo "destroy"
    return
  fi

  # Watchdog: a server created before today's last nightly run (05:00 Prague) should be gone.
  created="$(jq -r --arg l "$label" '[.data[] | select(.label == $l) | .created] | min' <<<"$json")"
  cutoff="$(date -d "$today 05:00" +%s)"
  if (( $(date -u -d "$created" +%s) < cutoff )); then
    echo "alert:missed-destroy"
  else
    echo "ok:started-today"
  fi
}

self_test() {
  local pass=0 total=0 mode now json expected got
  # Linode API answers; "created" is UTC like in the real API.
  local -A answer=(
    [none]='{"data":[]}'
    [plain]='{"data":[{"label":"devops-server","created":"2026-12-10T19:00:00","tags":["devops","platform"]}]}'
    [keep_today]='{"data":[{"label":"devops-server","created":"2026-12-10T19:00:00","tags":["devops","platform","keep-until-2026-12-11"]}]}'
    [keep_yesterday]='{"data":[{"label":"devops-server","created":"2026-12-09T19:00:00","tags":["devops","platform","keep-until-2026-12-10"]}]}'
    [morning]='{"data":[{"label":"devops-server","created":"2026-12-11T08:00:00","tags":["devops","platform"]}]}'
  )
  while IFS='|' read -r mode now json expected; do
    total=$((total + 1))
    got="$(NOW="$now" INSTANCES_JSON="${answer[$json]}" decide "$mode")"
    if [[ "$got" == "$expected" ]]; then pass=$((pass + 1)); else echo "FAIL: $mode $now $json -> $got (expected $expected)"; fi
  done <<'CASES'
nightly|2026-12-11T01:30|plain|skip:not-in-window
nightly|2026-12-11T06:00|plain|skip:not-in-window
nightly|2026-12-11T02:00|none|skip:no-server
nightly|2026-12-11T02:00|plain|destroy
nightly|2026-12-11T05:00|plain|destroy
nightly|2026-12-11T03:00|keep_today|skip:keep-until-2026-12-11
nightly|2026-12-11T02:00|keep_yesterday|destroy
nightly|2027-03-28T03:00|plain|destroy
watchdog|2026-12-11T12:00|none|ok:no-server
watchdog|2026-12-11T12:00|plain|alert:missed-destroy
watchdog|2026-12-11T12:00|keep_today|ok:keep-until-2026-12-11
watchdog|2026-12-11T12:00|keep_yesterday|alert:missed-destroy
watchdog|2026-12-11T12:00|morning|ok:started-today
CASES
  echo "$pass/$total passed"
  [[ "$pass" -eq "$total" ]]
}

case "${1:-}" in
  --self-test) self_test ;;
  --watchdog)  decide watchdog ;;
  *)           decide nightly ;;
esac
