#!/bin/sh
# Milestone 3 Verification Gate for omega-post (Linux AArch64 / DGX Spark).
# Exercises: dual-mode discovery, two-node mutual-Ed25519 + X25519 + ChaCha20-Poly1305
# OMPOST01 exchange, bounded droid-to-droid PROPOSE -> ACCEPT negotiation, T-002 trinary wakes,
# hostile peer / wrong-pin / replay refusals, and zero-JS Pi 5 edge gatekeeper HTTP endpoints.
set -eu
cd "$(dirname "$0")/.."

PASS=0
FAIL=0
TMP=$(mktemp -d "${TMPDIR:-/tmp}/omega-post-m3.XXXXXX")
SRV_PID=""
EDGE_PID=""
cleanup() {
  [ -n "$SRV_PID" ] && kill "$SRV_PID" 2>/dev/null || true
  [ -n "$EDGE_PID" ] && kill "$EDGE_PID" 2>/dev/null || true
  rm -rf "$TMP"
}
trap cleanup EXIT

pass() { echo "PASS $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL $1: $2" >&2; FAIL=$((FAIL + 1)); }

echo "=== 0. M1 + M2 Regression Gate ==="
sh tests/gate_m2.sh
BIN=./build/omega-post

mkdir -p "$TMP/srv_store/native" "$TMP/edge_state" "$TMP/cli_state"

SRV_SEED="1111111111111111111111111111111111111111111111111111111111111111"
CLI_SEED="9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60"
BAD_SEED="2222222222222222222222222222222222222222222222222222222222222222"

SRV_PK=$("$BIN" keygen "$SRV_SEED")
CLI_PK=$("$BIN" keygen "$CLI_SEED")
BAD_PK=$("$BIN" keygen "$BAD_SEED")

CAP_NEG="00112233445566778899aabbccddeeff"
CAP_EMERG="55555555555555555555555555555555"
CAP_BOND="66666666666666666666666666666666"
CAP_REV="11111111111111111111111111111111"

cat > "$TMP/peers.tsv" <<EOF
# domain	host	port	ed25519_pubkey
peer.aienos.com	127.0.0.1	19291	${SRV_PK}
client1.aienos.com	127.0.0.1	19290	${CLI_PK}
EOF

cat > "$TMP/caps.tsv" <<EOF
${CAP_NEG}	droid-negot	0	ff	10	0	2	0	0
${CAP_EMERG}	emerg-lane	3	ff	5	0	1	0	0
${CAP_BOND}	public-door	1	ff	10	0	1	10	0
${CAP_REV}	revoked-cap	2	ff	10	0	1	0	1
EOF

echo "=== 1. Dual-Mode Peer Discovery ==="
D1=$("$BIN" discover "peer.aienos.com" "$TMP/peers.tsv")
echo "$D1" | grep -q "^NATIVE 127.0.0.1 19291 ${SRV_PK}$" && pass "m3_discover_native_peer" || fail "m3_discover_native_peer" "$D1"
D2=$("$BIN" discover "gmail.com" "$TMP/peers.tsv")
echo "$D2" | grep -q "^LEGACY_FALLBACK mailhand$" && pass "m3_discover_legacy_fallback" || fail "m3_discover_legacy_fallback" "$D2"

echo "=== 2. Two-Node Mutual-Ed25519 + X25519 + ChaCha20-Poly1305 Exchange ==="
OBJ_ID="abcdef0123456789abcdef0123456789"
ZERO32="0000000000000000000000000000000000000000000000000000000000000000"
{ printf '\001\000\004\000'; dd if=/dev/zero bs=32 count=1 2>/dev/null; printf 'slot'; } > "$TMP/prop.bin"
"$BIN" seal "$TMP/p1.post" "$CLI_SEED" "$CAP_NEG" 0 2 1 4 3000 1 0 "$TMP/prop.bin" "$OBJ_ID" "$ZERO32" >/dev/null
P1_SHA=$(sha256sum "$TMP/p1.post" | cut -d' ' -f1)

printf 'urgent: thermal limit\n' > "$TMP/emerg.bin"
"$BIN" seal "$TMP/em1.post" "$CLI_SEED" "$CAP_EMERG" 3 1 2 0 3005 1 0 "$TMP/emerg.bin" >/dev/null

"$BIN" peer-serve 19291 "$SRV_SEED" "$TMP/peers.tsv" "$TMP/caps.tsv" "$TMP/srv_store" 3010 5 >"$TMP/srv.log" 2>&1 &
SRV_PID=$!
sleep 1

# 2A: Valid native PROPOSE -> ACCEPT negotiation over encrypted channel
PS1=$("$BIN" peer-send 127.0.0.1 19291 "$CLI_SEED" "$SRV_PK" "$TMP/p1.post" "$TMP/reply_acc.post")
echo "$PS1" | grep -q "PEER_SEND OK rc=0" && pass "m3_native_propose_admitted ($PS1)" || fail "m3_native_propose_admitted" "$PS1"
[ -s "$TMP/reply_acc.post" ] && "$BIN" verify "$TMP/reply_acc.post" >/dev/null && pass "m3_droid_negot_accept_verified" || fail "m3_droid_negot_accept_verified" "missing or invalid reply"
"$BIN" admit "$TMP/reply_acc.post" "$TMP/caps.tsv" "$TMP/cli_state" 3010 "$P1_SHA" >/dev/null && pass "m3_droid_negot_dag_chained" || fail "m3_droid_negot_dag_chained" "DAG tip mismatch"
[ -f "$TMP/srv_store/native/${P1_SHA}.post" ] && pass "m3_durable_native_stored" || fail "m3_durable_native_stored" "missing native file"
grep -q "^1$" "$TMP/srv_store/wake.trit" && pass "m3_trinary_wake_1_emitted" || fail "m3_trinary_wake_1_emitted" "no wake 1"

# 2B: Replay of same capsule over encrypted tunnel -> rc=11
rc=0; "$BIN" peer-send 127.0.0.1 19291 "$CLI_SEED" "$SRV_PK" "$TMP/p1.post" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 11 ] && pass "m3_nc_replay_over_tunnel_rejected (rc=11)" || fail "m3_nc_replay_over_tunnel_rejected" "rc=$rc"

# 2C: Hostile unknown client key rejected at handshake
rc=0; "$BIN" peer-send 127.0.0.1 19291 "$BAD_SEED" "$SRV_PK" "$TMP/p1.post" >/dev/null 2>&1 || rc=$?
[ "$rc" -ne 0 ] && pass "m3_nc_hostile_peer_rejected (rc=$rc)" || fail "m3_nc_hostile_peer_rejected" "hostile peer succeeded"

# 2D: Wrong server pin rejected by client handshake (rc=4)
rc=0; "$BIN" peer-send 127.0.0.1 19291 "$CLI_SEED" "$BAD_PK" "$TMP/p1.post" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 4 ] && pass "m3_nc_wrong_server_pin_rejected (rc=4)" || fail "m3_nc_wrong_server_pin_rejected" "rc=$rc"

# 2E: Verified Emergency capsule emits T-002 wake 2
PS2=$("$BIN" peer-send 127.0.0.1 19291 "$CLI_SEED" "$SRV_PK" "$TMP/em1.post")
echo "$PS2" | grep -q "PEER_SEND OK rc=0" && grep -q "^2$" "$TMP/srv_store/wake.trit" && pass "m3_verified_emergency_wake_2" || fail "m3_verified_emergency_wake_2" "$PS2"

wait "$SRV_PID" 2>/dev/null || true
SRV_PID=""

echo "=== 3. Pi 5 Edge Capability Perimeter & Zero-JS Challenge Server ==="
printf 'public outreach\n' > "$TMP/pub.bin"
"$BIN" seal "$TMP/b_ok.post" "$CLI_SEED" "$CAP_BOND" 1 3 1 0 3001 1 10 "$TMP/pub.bin" >/dev/null
"$BIN" seal "$TMP/b_no.post" "$CLI_SEED" "$CAP_BOND" 1 3 1 0 3002 2 0 "$TMP/pub.bin" >/dev/null
"$BIN" seal "$TMP/b_rev.post" "$CLI_SEED" "$CAP_REV" 1 3 1 0 3003 1 0 "$TMP/pub.bin" >/dev/null

"$BIN" edge-serve 19292 "$TMP/caps.tsv" "$TMP/edge_state" 3010 7 >"$TMP/edge.log" 2>&1 &
EDGE_PID=$!
sleep 1

# 3A: GET /health -> 200
H_CODE=$(curl -sS -o "$TMP/h.out" -w "%{http_code}" http://127.0.0.1:19292/health)
[ "$H_CODE" = "200" ] && grep -q '"omega-post-edge"' "$TMP/h.out" && pass "m3_edge_health_200" || fail "m3_edge_health_200" "$H_CODE"

# 3B: GET /challenge/<bonded_cap> -> 200 zero-JS zero-tracker HTML
C_CODE=$(curl -sS -D "$TMP/c.hdr" -o "$TMP/c.html" -w "%{http_code}" "http://127.0.0.1:19292/challenge/${CAP_BOND}")
if [ "$C_CODE" = "200" ] && grep -q "Proof-of-Care Gate" "$TMP/c.html" && ! grep -qiE "<script|http://|https://" "$TMP/c.html"; then
  pass "m3_edge_challenge_200_zero_js_zero_trackers"
else
  fail "m3_edge_challenge_200_zero_js_zero_trackers" "code=$C_CODE"
fi

# 3C: GET /challenge/<revoked_cap> -> 403
CR_CODE=$(curl -sS -o "$TMP/cr.out" -w "%{http_code}" "http://127.0.0.1:19292/challenge/${CAP_REV}")
[ "$CR_CODE" = "403" ] && grep -q '"code":6' "$TMP/cr.out" && pass "m3_edge_challenge_revoked_403" || fail "m3_edge_challenge_revoked_403" "code=$CR_CODE"

# 3D: POST /ingress valid bonded capsule -> 200 admitted
I1_CODE=$(curl -sS -o "$TMP/i1.out" -w "%{http_code}" -X POST --data-binary "@$TMP/b_ok.post" http://127.0.0.1:19292/ingress)
[ "$I1_CODE" = "200" ] && grep -q '"admitted":true' "$TMP/i1.out" && pass "m3_edge_ingress_bonded_200" || fail "m3_edge_ingress_bonded_200" "code=$I1_CODE body=$(cat "$TMP/i1.out")"

# 3E: POST /ingress replay -> 409
I2_CODE=$(curl -sS -o "$TMP/i2.out" -w "%{http_code}" -X POST --data-binary "@$TMP/b_ok.post" http://127.0.0.1:19292/ingress)
[ "$I2_CODE" = "409" ] && grep -q '"code":11' "$TMP/i2.out" && pass "m3_edge_ingress_replay_409" || fail "m3_edge_ingress_replay_409" "code=$I2_CODE"

# 3F: POST /ingress missing bond -> 402
I3_CODE=$(curl -sS -o "$TMP/i3.out" -w "%{http_code}" -X POST --data-binary "@$TMP/b_no.post" http://127.0.0.1:19292/ingress)
[ "$I3_CODE" = "402" ] && grep -q '"code":10' "$TMP/i3.out" && pass "m3_edge_ingress_nobond_402" || fail "m3_edge_ingress_nobond_402" "code=$I3_CODE"

# 3G: POST /ingress revoked cap -> 403
I4_CODE=$(curl -sS -o "$TMP/i4.out" -w "%{http_code}" -X POST --data-binary "@$TMP/b_rev.post" http://127.0.0.1:19292/ingress)
[ "$I4_CODE" = "403" ] && grep -q '"code":6' "$TMP/i4.out" && pass "m3_edge_ingress_revoked_403" || fail "m3_edge_ingress_revoked_403" "code=$I4_CODE"

wait "$EDGE_PID" 2>/dev/null || true
EDGE_PID=""

echo "=== M3 GATE SUMMARY: PASS=$PASS FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
