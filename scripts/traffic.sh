#!/usr/bin/env bash
# Generates traffic against the demo app so dashboards and traces have data.
# Usage: scripts/traffic.sh [seconds] [base_url]
set -euo pipefail
DURATION=${1:-60}
URL=${2:-http://localhost:8000}
ITEMS=(book laptop coffee keyboard)
END=$((SECONDS + DURATION))
n=0
echo "Sending traffic to $URL for ${DURATION}s ..."
while [ $SECONDS -lt $END ]; do
  item=${ITEMS[$((RANDOM % ${#ITEMS[@]}))]}
  curl -s -o /dev/null -XPOST "$URL/orders" -H 'content-type: application/json' \
       -d "{\"item\":\"$item\",\"quantity\":$((RANDOM % 5 + 1)),\"price\":$((RANDOM % 50 + 5))}"
  curl -s -o /dev/null "$URL/orders/$((RANDOM % 20 + 1))"
  (( RANDOM % 5 == 0 )) && curl -s -o /dev/null "$URL/slow"
  (( RANDOM % 8 == 0 )) && curl -s -o /dev/null "$URL/error"
  n=$((n + 1))
  sleep 0.2
done
echo "Done: $n rounds of requests."
