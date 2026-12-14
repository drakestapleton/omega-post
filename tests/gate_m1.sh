#!/bin/sh
# Milestone 1 Verification Gate for omega-post (Linux AArch64 / DGX Spark).
# Exercises: pinned omc build, RFC 8032 Ed25519 vector, OMPOST01 codec, PoW bond,
# scoped capability policy, durable monotonic replay & rate limit, Living State Object DAG,
# OMCG01 hard send lock, negative controls, omega-inspector scan, and Lean 4.36.0 proof.
set -eu
cd "$(dirname "$0")/.."

PASS=0
FAIL=0
TMP=$(mktemp -d "${TMPDIR:-/tmp}/omega-post-m1.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

check_rc() {
  name="$1"
  want="$2"
  shift 2
  rc=0
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -eq "$want" ]; then
    echo "PASS $name (rc=$rc)"
    PASS=$((PASS + 1))
  else
    echo "FAIL $name (want rc=$want, got rc=$rc): $out" >&2
    FAIL=$((FAIL + 1))
  fi
}

echo "=== 1. Pinned Build & Built-in Selftest ==="
sh build.sh
BIN=./build/omega-post
check_rc "builtin_selftest" 0 "$BIN" selftest

echo "=== 2. RFC 8032 Section 7.1 Test Vector 1 (Ed25519 Keygen) ==="
SEED1="9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60"
WANT_PK1="d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a"
GOT_PK1=$("$BIN" keygen "$SEED1")
if [ "$GOT_PK1" = "$WANT_PK1" ]; then
  echo "PASS rfc8032_vec1_pubkey ($GOT_PK1)"
  PASS=$((PASS + 1))
else
  echo "FAIL rfc8032_vec1_pubkey (want $WANT_PK1, got $GOT_PK1)" >&2
  FAIL=$((FAIL + 1))
fi

echo "=== 3. Capability Policy Fixtures ==="
CAP_UTIL="00112233445566778899aabbccddeeff"
CAP_REV="11111111111111111111111111111111"
CAP_EXP="22222222222222222222222222222222"
CAP_DRAFT="33333333333333333333333333333333"
CAP_SALON="44444444445566778899aabbccddeeff"
CAP_UNK="99999999999999999999999999999999"

cat > "$TMP/caps.tsv" <<EOF
# cap_id	label	max_plane	allowed_intents_hex	rate_limit	expires_ns	autonomy_mode	bond_min_bits	revoked
${CAP_UTIL}	droid-util	0	0f	2	5000	2	10	0
${CAP_REV}	revoked-cap	2	ff	10	0	1	0	1
${CAP_EXP}	expired-cap	2	ff	10	900	1	0	0
${CAP_DRAFT}	draft-only	0	ff	10	0	1	0	0
${CAP_SALON}	trusted-salon	2	ff	10	0	2	0	0
EOF

printf 'receipt: order-42 confirmed\n' > "$TMP/pay.bin"
printf 'outbound email body bytes\n' > "$TMP/outbound.txt"
OUT_SHA=$(sha256sum "$TMP/outbound.txt" | cut -d' ' -f1)
WRONG_SHA="0000000000000000000000000000000000000000000000000000000000000000"
mkdir -p "$TMP/state"

echo "=== 4. Seal, Verify, Bond, Replay, Rate Limit ==="
check_rc "seal_bonded_seq1" 0 "$BIN" seal "$TMP/c1.post" "$SEED1" "$CAP_UTIL" 0 0 1 0 1000 1 10 "$TMP/pay.bin"
check_rc "verify_bonded_seq1" 0 "$BIN" verify "$TMP/c1.post"
check_rc "admit_bonded_seq1" 0 "$BIN" admit "$TMP/c1.post" "$TMP/caps.tsv" "$TMP/state" 1000
check_rc "nc_replay_same_seq" 11 "$BIN" admit "$TMP/c1.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_backwards_ts" 0 "$BIN" seal "$TMP/c_back.post" "$SEED1" "$CAP_UTIL" 0 0 1 0 999 2 10 "$TMP/pay.bin"
check_rc "nc_replay_backwards_ts" 11 "$BIN" admit "$TMP/c_back.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_seq2_ok" 0 "$BIN" seal "$TMP/c2.post" "$SEED1" "$CAP_UTIL" 0 0 1 0 1001 2 10 "$TMP/pay.bin"
check_rc "admit_seq2_ok" 0 "$BIN" admit "$TMP/c2.post" "$TMP/caps.tsv" "$TMP/state" 1001

check_rc "seal_seq3_rate" 0 "$BIN" seal "$TMP/c3.post" "$SEED1" "$CAP_UTIL" 0 0 1 0 1002 3 10 "$TMP/pay.bin"
check_rc "nc_rate_limit_exceeded" 12 "$BIN" admit "$TMP/c3.post" "$TMP/caps.tsv" "$TMP/state" 1002

echo "=== 5. Wire & Crypto Tamper Negative Controls ==="
cp "$TMP/c1.post" "$TMP/c1_paytamper.post"
printf '\377' | dd of="$TMP/c1_paytamper.post" bs=1 seek=132 count=1 conv=notrunc 2>/dev/null
check_rc "nc_payload_tamper_bad_hash" 3 "$BIN" verify "$TMP/c1_paytamper.post"

cp "$TMP/c1.post" "$TMP/c1_sigtamper.post"
SIG_OFF=$((164 + $(wc -c < "$TMP/pay.bin")))
printf '\377' | dd of="$TMP/c1_sigtamper.post" bs=1 seek="$SIG_OFF" count=1 conv=notrunc 2>/dev/null
check_rc "nc_sig_tamper_bad_sig" 4 "$BIN" verify "$TMP/c1_sigtamper.post"

dd if="$TMP/c1.post" of="$TMP/c1_trunc.post" bs=1 count=100 2>/dev/null
check_rc "nc_truncated_malformed" 2 "$BIN" verify "$TMP/c1_trunc.post"

echo "=== 6. Capability Policy Negative Controls ==="
check_rc "seal_unknown_cap" 0 "$BIN" seal "$TMP/c_unk.post" "$SEED1" "$CAP_UNK" 0 0 1 0 1000 1 0 "$TMP/pay.bin"
check_rc "nc_cap_unknown" 5 "$BIN" admit "$TMP/c_unk.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_revoked_cap" 0 "$BIN" seal "$TMP/c_rev.post" "$SEED1" "$CAP_REV" 0 0 1 0 1000 1 0 "$TMP/pay.bin"
check_rc "nc_cap_revoked" 6 "$BIN" admit "$TMP/c_rev.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_expired_cap" 0 "$BIN" seal "$TMP/c_exp.post" "$SEED1" "$CAP_EXP" 0 0 1 0 1000 1 0 "$TMP/pay.bin"
check_rc "nc_cap_expired" 7 "$BIN" admit "$TMP/c_exp.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_plane_esc" 0 "$BIN" seal "$TMP/c_esc.post" "$SEED1" "$CAP_UTIL" 2 0 1 0 1000 1 10 "$TMP/pay.bin"
check_rc "nc_plane_escalation" 8 "$BIN" admit "$TMP/c_esc.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_intent_denied" 0 "$BIN" seal "$TMP/c_int.post" "$SEED1" "$CAP_UTIL" 0 0 5 0 1000 1 10 "$TMP/pay.bin"
check_rc "nc_intent_denied" 9 "$BIN" admit "$TMP/c_int.post" "$TMP/caps.tsv" "$TMP/state" 1000

check_rc "seal_no_bond" 0 "$BIN" seal "$TMP/c_nobond.post" "$SEED1" "$CAP_UTIL" 0 0 1 0 1000 1 0 "$TMP/pay.bin"
check_rc "nc_missing_bond" 10 "$BIN" admit "$TMP/c_nobond.post" "$TMP/caps.tsv" "$TMP/state" 1000

echo "=== 7. Living State Object DAG Transitions ==="
OBJ_ID="abcdef0123456789abcdef0123456789"
ZERO32="0000000000000000000000000000000000000000000000000000000000000000"
# Build 36-byte PROPOSE (op=1, flags=0, body_len=4, prev=0) + "slot"
{ printf '\001\000\004\000'; dd if=/dev/zero bs=32 count=1 2>/dev/null; printf 'slot'; } > "$TMP/st_prop.bin"
check_rc "seal_state_propose" 0 "$BIN" seal "$TMP/st1.post" "$SEED1" "$CAP_SALON" 1 2 1 4 1000 1 0 "$TMP/st_prop.bin" "$OBJ_ID" "$ZERO32"
ST1_SHA=$(sha256sum "$TMP/st1.post" | cut -d' ' -f1)
check_rc "admit_state_propose_root" 0 "$BIN" admit "$TMP/st1.post" "$TMP/caps.tsv" "$TMP/state" 1000

# Build chained ACCEPT (op=3, flags=0, body_len=2, prev=ST1_SHA) + "ok"
hex_to_bin() {
  LC_ALL=C awk -v h="$1" 'BEGIN {
    hd = "0123456789abcdef"
    for (i = 1; i <= length(h); i += 2) {
      hi = index(hd, substr(h, i, 1)) - 1
      lo = index(hd, substr(h, i + 1, 1)) - 1
      printf "%c", hi * 16 + lo
    }
  }'
}
{ printf '\003\000\002\000'; hex_to_bin "$ST1_SHA"; printf 'ok'; } > "$TMP/st_acc.bin"
check_rc "seal_state_accept" 0 "$BIN" seal "$TMP/st2.post" "$SEED1" "$CAP_SALON" 1 2 1 4 1001 2 0 "$TMP/st_acc.bin" "$OBJ_ID" "$ST1_SHA"
check_rc "admit_state_accept_chain" 0 "$BIN" admit "$TMP/st2.post" "$TMP/caps.tsv" "$TMP/state" 1001 "$ST1_SHA"
check_rc "nc_state_wrong_tip" 14 "$BIN" admit "$TMP/st2.post" "$TMP/caps.tsv" "$TMP/state" 1001 "$ZERO32"

# Negative control: non-PROPOSE as root must fail rc=14
{ printf '\003\000\002\000'; dd if=/dev/zero bs=32 count=1 2>/dev/null; printf 'no'; } > "$TMP/st_badroot.bin"
check_rc "seal_state_badroot" 0 "$BIN" seal "$TMP/st_bad.post" "$SEED1" "$CAP_SALON" 1 2 1 4 1002 3 0 "$TMP/st_badroot.bin" "$OBJ_ID" "$ZERO32"
check_rc "nc_state_nonpropose_root" 14 "$BIN" admit "$TMP/st_bad.post" "$TMP/caps.tsv" "$TMP/state" 1002

echo "=== 8. OMCG01 Hard Send Lock ==="
check_rc "seal_legacy_cap" 0 "$BIN" seal "$TMP/c_leg.post" "$SEED1" "$CAP_UTIL" 0 4 1 8 1000 1 0 "$TMP/pay.bin"
check_rc "nc_legacy_no_approval" 13 "$BIN" send-gate "$TMP/c_leg.post" "$TMP/caps.tsv" "$TMP/outbound.txt" 1000
check_rc "nc_legacy_wrong_approval" 13 "$BIN" send-gate "$TMP/c_leg.post" "$TMP/caps.tsv" "$TMP/outbound.txt" 1000 "$WRONG_SHA"
check_rc "send_legacy_exact_approval" 0 "$BIN" send-gate "$TMP/c_leg.post" "$TMP/caps.tsv" "$TMP/outbound.txt" 1000 "$OUT_SHA"

check_rc "send_native_util_negot" 0 "$BIN" send-gate "$TMP/c1.post" "$TMP/caps.tsv" "$TMP/outbound.txt" 1000
check_rc "seal_salon_negot" 0 "$BIN" seal "$TMP/c_sal.post" "$SEED1" "$CAP_SALON" 2 3 1 0 1000 1 0 "$TMP/pay.bin"
check_rc "nc_salon_no_auto_send" 13 "$BIN" send-gate "$TMP/c_sal.post" "$TMP/caps.tsv" "$TMP/outbound.txt" 1000
check_rc "seal_draft_only" 0 "$BIN" seal "$TMP/c_drf.post" "$SEED1" "$CAP_DRAFT" 0 0 1 0 1000 1 0 "$TMP/pay.bin"
check_rc "nc_draft_only_no_auto_send" 13 "$BIN" send-gate "$TMP/c_drf.post" "$TMP/caps.tsv" "$TMP/outbound.txt" 1000

echo "=== 9. Static Hazard Audit (omega-inspector) ==="
if [ -x "$HOME/workspace/omega-harness/scripts/check-omega-inspector.sh" ]; then
  if "$HOME/workspace/omega-harness/scripts/check-omega-inspector.sh" --repo .; then
    echo "PASS omega_inspector_scan_strict"
    PASS=$((PASS + 1))
  else
    echo "FAIL omega_inspector_scan_strict" >&2
    FAIL=$((FAIL + 1))
  fi
elif [ -x "$HOME/.local/bin/omega-inspector" ]; then
  INSP_OK=1
  for f in src/wire/*.om src/policy/*.om src/cli/*.om; do
    if ! "$HOME/.local/bin/omega-inspector" scan "$f" >/dev/null; then
      INSP_OK=0
    fi
  done
  if [ "$INSP_OK" -eq 1 ]; then
    echo "PASS omega_inspector_scan_strict"
    PASS=$((PASS + 1))
  else
    echo "FAIL omega_inspector_scan_strict" >&2
    FAIL=$((FAIL + 1))
  fi
else
  echo "FAIL omega_inspector_missing" >&2
  FAIL=$((FAIL + 1))
fi

echo "=== 10. Lean 4.36.0 Formal Proof (0 sorry, 0 native_decide) ==="
if [ -x "$HOME/.elan/bin/lean" ]; then
  if PATH="$HOME/.elan/bin:$PATH" lean -DwarningAsError=true proofs/PostSafety.lean > "$TMP/lean.out" 2>&1; then
    if grep -q "sorryAx\|native_decide\|ofReduceBool\|trustCompiler" "$TMP/lean.out"; then
      echo "FAIL lean_forbidden_axiom" >&2
      cat "$TMP/lean.out" >&2
      FAIL=$((FAIL + 1))
    else
      echo "PASS lean4_post_safety_zero_sorry"
      PASS=$((PASS + 1))
    fi
  else
    echo "FAIL lean4_post_safety_compile" >&2
    cat "$TMP/lean.out" >&2
    FAIL=$((FAIL + 1))
  fi
else
  echo "FAIL lean_missing" >&2
  FAIL=$((FAIL + 1))
fi

echo "=== M1 GATE SUMMARY: PASS=$PASS FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
