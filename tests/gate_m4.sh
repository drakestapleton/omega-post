#!/bin/sh
# Milestone 4 Verification Gate for omega-post (Linux AArch64 / DGX Spark).
# Exercises: full M1-M3 regression, zero-tracker web asset audit, loopback HUD HTTP/JSON API,
# all 4 planes + Capability Manager, path-traversal refusal, tampered draft SHA-256 refusal (409),
# exact SHA-256 human approval receipt (200), 1-click mint (201) + live admit (rc=0),
# and 1-click revoke (200) + immediate CAP_REVOKED propagation (rc=6).
set -eu
cd "$(dirname "$0")/.."

PASS=0
FAIL=0
TMP=$(mktemp -d "${TMPDIR:-/tmp}/omega-post-m4.XXXXXX")
HUD_PID=""
cleanup() {
  [ -n "$HUD_PID" ] && kill "$HUD_PID" 2>/dev/null || true
  rm -rf "$TMP"
}
trap cleanup EXIT

pass() { echo "PASS $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL $1: $2" >&2; FAIL=$((FAIL + 1)); }

echo "=== 0. Full M1 + M2 + M3 Regression Gate ==="
sh tests/gate_m3.sh
BIN=./build/omega-post

echo "=== 1. Zero-Tracker Web Asset Audit ==="
if grep -qiE "https?://|googletagmanager|analytics|doubleclick|fonts\.googleapis" web/index.html web/hud.css web/hud.mjs web/studio-panel.mjs; then
  fail "m4_web_zero_external_urls" "found external URL or tracker in web/"
else
  pass "m4_web_zero_external_urls"
fi

echo "=== 2. Seed Live Sandbox Store & Launch Loopback HUD ==="
mkdir -p "$TMP/store/capsules" "$TMP/drafts" "$TMP/state" "$TMP/in"
SEED1="9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60"
CAP_INIT="00112233445566778899aabbccddeeff"

cat > "$TMP/book.txt" <<'EOF'
alice@trusted.org
bob@partner.dev
EOF

cat > "$TMP/caps.tsv" <<EOF
# cap_id	label	max_plane	allowed_intents_hex	rate_limit	expires_ns	autonomy_mode	bond_min_bits	revoked
${CAP_INIT}	initial-cap	2	ff	50	0	1	0	0
EOF

cat > "$TMP/in/d1.json" <<'EOF'
{"id":"dec-42","from":"bob@partner.dev","subject":"Approve release budget","body":"Please confirm the Q1 hardware budget proposal."}
EOF
cat > "$TMP/in/s1.json" <<'EOF'
{"id":"sal-1","from":"alice@trusted.org","subject":"Sunday dinner","body":"Looking forward to seeing you this weekend."}
EOF
cat > "$TMP/in/u1.json" <<'EOF'
{"id":"utl-9","from":"billing@host.example","subject":"Invoice #901","body":"Receipt attached. <img src=\"https://trk.host.example/px.png\">"}
EOF

"$BIN" ingest-mail "$TMP/in/d1.json" "$TMP/book.txt" "$TMP/store" "$TMP/drafts" "$SEED1" "$CAP_INIT" 4001 1 >/dev/null
"$BIN" ingest-mail "$TMP/in/s1.json" "$TMP/book.txt" "$TMP/store" "$TMP/drafts" "$SEED1" "$CAP_INIT" 4002 2 >/dev/null
"$BIN" ingest-mail "$TMP/in/u1.json" "$TMP/book.txt" "$TMP/store" "$TMP/drafts" "$SEED1" "$CAP_INIT" 4003 3 >/dev/null

DRAFT_FILE="$TMP/drafts/droid-draft-dec-42.json"
DRAFT_SHA=$(sha256sum "$DRAFT_FILE" | cut -d' ' -f1)
WRONG_SHA="ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

"$BIN" hud-serve 19293 "$TMP/caps.tsv" "$TMP/store" "$TMP/drafts" "$PWD/web" 17 >"$TMP/hud.log" 2>&1 &
HUD_PID=$!
sleep 1

echo "=== 3. Static Zero-Tracker Assets & CSP ==="
R_CODE=$(curl -sS -D "$TMP/r.hdr" -o "$TMP/r.html" -w "%{http_code}" http://127.0.0.1:19293/)
[ "$R_CODE" = "200" ] && grep -q "Omega Post" "$TMP/r.html" && grep -qi "Content-Security-Policy: default-src 'self'" "$TMP/r.hdr" && pass "m4_hud_root_200_csp" || fail "m4_hud_root_200_csp" "code=$R_CODE"

for asset in tokens.css hud.css hud.mjs studio-panel.mjs aienos-mark.svg; do
  AC=$(curl -sS -o /dev/null -w "%{http_code}" "http://127.0.0.1:19293/$asset")
  [ "$AC" = "200" ] && pass "m4_asset_${asset}_200" || fail "m4_asset_${asset}_200" "code=$AC"
done

echo "=== 4. 3-Plane JSON APIs ==="
HC=$(curl -sS -o "$TMP/hlth.json" -w "%{http_code}" http://127.0.0.1:19293/api/post/health)
[ "$HC" = "200" ] && grep -q '"omcg01_send_lock":true' "$TMP/hlth.json" && pass "m4_api_health_200" || fail "m4_api_health_200" "$HC"

DC=$(curl -sS -o "$TMP/dec.json" -w "%{http_code}" http://127.0.0.1:19293/api/post/decisions)
[ "$DC" = "200" ] && grep -q '"id":"dec-42"' "$TMP/dec.json" && pass "m4_api_decisions_200" || fail "m4_api_decisions_200" "$DC"

SC=$(curl -sS -o "$TMP/sal.json" -w "%{http_code}" http://127.0.0.1:19293/api/post/salon)
[ "$SC" = "200" ] && grep -q '"id":"sal-1"' "$TMP/sal.json" && pass "m4_api_salon_200" || fail "m4_api_salon_200" "$SC"

UC=$(curl -sS -o "$TMP/utl.json" -w "%{http_code}" http://127.0.0.1:19293/api/post/utility)
[ "$UC" = "200" ] && grep -q '"id":"utl-9"' "$TMP/utl.json" && pass "m4_api_utility_200" || fail "m4_api_utility_200" "$UC"

CC=$(curl -sS -o "$TMP/caps1.json" -w "%{http_code}" http://127.0.0.1:19293/api/post/caps)
[ "$CC" = "200" ] && grep -q "${CAP_INIT}" "$TMP/caps1.json" && pass "m4_api_caps_200" || fail "m4_api_caps_200" "$CC"

echo "=== 5. OMCG01 SHA-256 Human Approval & Negative Controls ==="
# Path traversal refused (400)
PT_CODE=$(curl -sS -o "$TMP/pt.out" -w "%{http_code}" -X POST -H "Content-Type: application/json" \
  -d "{\"id\":\"../etc/passwd\",\"expected_sha256\":\"${DRAFT_SHA}\",\"action\":\"approve\"}" \
  http://127.0.0.1:19293/api/post/approve)
[ "$PT_CODE" = "400" ] && pass "m4_nc_approve_path_traversal_400" || fail "m4_nc_approve_path_traversal_400" "code=$PT_CODE"

# Wrong draft SHA-256 refused (409)
BAD_CODE=$(curl -sS -o "$TMP/bad.out" -w "%{http_code}" -X POST -H "Content-Type: application/json" \
  -d "{\"id\":\"dec-42\",\"expected_sha256\":\"${WRONG_SHA}\",\"action\":\"approve\"}" \
  http://127.0.0.1:19293/api/post/approve)
[ "$BAD_CODE" = "409" ] && grep -q '"draft_sha256_mismatch"' "$TMP/bad.out" && pass "m4_nc_approve_wrong_sha_409" || fail "m4_nc_approve_wrong_sha_409" "code=$BAD_CODE"

# Exact draft SHA-256 approved (200) + durable receipt
OK_CODE=$(curl -sS -o "$TMP/ok.out" -w "%{http_code}" -X POST -H "Content-Type: application/json" \
  -d "{\"id\":\"dec-42\",\"expected_sha256\":\"${DRAFT_SHA}\",\"action\":\"approve\"}" \
  http://127.0.0.1:19293/api/post/approve)
[ "$OK_CODE" = "200" ] && grep -q '"omcg01_verified":true' "$TMP/ok.out" && grep -q "${DRAFT_SHA}" "$TMP/store/approvals.jsonl" && pass "m4_approve_exact_sha_200_receipt" || fail "m4_approve_exact_sha_200_receipt" "code=$OK_CODE"

echo "=== 6. 1-Click Capability Mint & Instant Revoke Propagation ==="
MINT_CODE=$(curl -sS -o "$TMP/mint.out" -w "%{http_code}" -X POST -H "Content-Type: application/json" \
  -d '{"label":"acme-receipts","preset":"vendor_90d"}' \
  http://127.0.0.1:19293/api/post/cap/mint)
MINT_ID=$(sed -n 's/.*"cap_id":"\([0-9a-f]\{32\}\)".*/\1/p' "$TMP/mint.out")
[ "$MINT_CODE" = "201" ] && [ "${#MINT_ID}" -eq 32 ] && pass "m4_cap_mint_201 ($MINT_ID)" || fail "m4_cap_mint_201" "code=$MINT_CODE body=$(cat "$TMP/mint.out")"

# Confirm minted capability immediately admits a valid UTILITY receipt capsule (rc=0)
printf 'receipt ok\n' > "$TMP/rpay.bin"
"$BIN" seal "$TMP/mc1.post" "$SEED1" "$MINT_ID" 0 0 0 0 5000 1 0 "$TMP/rpay.bin" >/dev/null
"$BIN" admit "$TMP/mc1.post" "$TMP/caps.tsv" "$TMP/state" 5000 >/dev/null && pass "m4_minted_cap_admits_rc0" || fail "m4_minted_cap_admits_rc0" "admit failed"

# 1-Click Revoke via HUD API (200)
REV_CODE=$(curl -sS -o "$TMP/rev.out" -w "%{http_code}" -X POST -H "Content-Type: application/json" \
  -d "{\"cap_id\":\"${MINT_ID}\"}" \
  http://127.0.0.1:19293/api/post/cap/revoke)
[ "$REV_CODE" = "200" ] && grep -q '"revoked":1' "$TMP/rev.out" && pass "m4_cap_revoke_200" || fail "m4_cap_revoke_200" "code=$REV_CODE"

# Confirm caps API now shows revoked:1
CC2=$(curl -sS -o "$TMP/caps2.json" -w "%{http_code}" http://127.0.0.1:19293/api/post/caps)
[ "$CC2" = "200" ] && grep -q "\"cap_id\":\"${MINT_ID}\".*\"revoked\":1" "$TMP/caps2.json" && pass "m4_api_caps_shows_revoked" || fail "m4_api_caps_shows_revoked" "$(cat "$TMP/caps2.json")"

# Confirm revocation propagates IMMEDIATELY to admission engine (rc=6 CAP_REVOKED)
"$BIN" seal "$TMP/mc2.post" "$SEED1" "$MINT_ID" 0 0 0 0 5001 2 0 "$TMP/rpay.bin" >/dev/null
rc=0; "$BIN" admit "$TMP/mc2.post" "$TMP/caps.tsv" "$TMP/state" 5001 >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 6 ] && pass "m4_revoke_propagates_cap_revoked (rc=6)" || fail "m4_revoke_propagates_cap_revoked" "rc=$rc"

wait "$HUD_PID" 2>/dev/null || true
HUD_PID=""

echo "=== M4 GATE SUMMARY: PASS=$PASS FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
