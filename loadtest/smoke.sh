#!/usr/bin/env bash
# Сквозной сценарий: отель -> номер -> бронь -> отзыв. BASE=https://domain ./loadtest/smoke.sh
set -euo pipefail
H="${HOTEL_URL:-${BASE:-http://localhost:8001}}"; B="${BOOKING_URL:-${BASE:-http://localhost:8002}}"; R="${REVIEW_URL:-${BASE:-http://localhost:8003}}"
ROOM=$(curl -fsS "$H/api/hotels/1/rooms" | python3 -c 'import sys,json;print(json.load(sys.stdin)[0]["id"])')
BID=$(curl -fsS -X POST "$B/api/bookings" -H 'Content-Type: application/json' \
  -d "{\"room_id\":$ROOM,\"guest_name\":\"John Smith\",\"guest_email\":\"john@example.com\",\"check_in\":\"2027-03-01\",\"check_out\":\"2027-03-04\"}" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])')
echo "booking: $BID"
curl -fsS -X POST "$R/api/reviews" -H 'Content-Type: application/json' \
  -d "{\"booking_id\":$BID,\"guest_name\":\"John\",\"rating\":5,\"text\":\"Wonderful stay, the staff was very friendly!\"}"
echo
