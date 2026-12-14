# Milestone 1 Verification Receipt (`omega-post`)

- **Date (UTC):** 2026-12-14
- **Host:** DGX Spark Linux AArch64
- **Compiler Pin (`PIN`):** `omega-mv` `2d0d23498f9c57d9d3b3fe98bc6ddc350fc09703`, `omc` SHA-256 `6ac2b1e7bd9b37f8800a0199960f9cb8170707d9fc58f51f3f00125a2d070173`
- **Output Artifact:** `build/omega-post` (`123,032` bytes, `ELF 64-bit LSB executable, ARM aarch64, statically linked, not a dynamic executable`), SHA-256 `272e96ac10cbfa883a44685fa0692e6b1a652cf74785c39bb68fcf88a2789456`
- **Magic Header:** `OMPOST01` (`spec/OMPOST01.md`)

## Reproduction Command

```sh
sh tests/gate_m1.sh
```

## Gate Results (`45/45` PASS, `0` FAIL)

1. **Built-in Selftest:** `PASS builtin_selftest (rc=0)`
2. **RFC 8032 Section 7.1 Test Vector 1:** `PASS rfc8032_vec1_pubkey` (`d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a`)
3. **Wire, Proof-of-Care Bond, Durable Replay & Rate Limit:**
   - `PASS seal_bonded_seq1 (rc=0)`, `PASS verify_bonded_seq1 (rc=0)`, `PASS admit_bonded_seq1 (rc=0)`
   - `PASS nc_replay_same_seq (rc=11)`
   - `PASS nc_replay_backwards_ts (rc=11)`
   - `PASS admit_seq2_ok (rc=0)`
   - `PASS nc_rate_limit_exceeded (rc=12)`
4. **Tamper & Truncation Negative Controls:**
   - `PASS nc_payload_tamper_bad_hash (rc=3)`
   - `PASS nc_sig_tamper_bad_sig (rc=4)`
   - `PASS nc_truncated_malformed (rc=2)`
5. **Scoped Capability Policy Negative Controls:**
   - `PASS nc_cap_unknown (rc=5)`
   - `PASS nc_cap_revoked (rc=6)`
   - `PASS nc_cap_expired (rc=7)`
   - `PASS nc_plane_escalation (rc=8)`
   - `PASS nc_intent_denied (rc=9)`
   - `PASS nc_missing_bond (rc=10)`
6. **Living State Object DAG Transitions:**
   - `PASS admit_state_propose_root (rc=0)`
   - `PASS admit_state_accept_chain (rc=0)`
   - `PASS nc_state_wrong_tip (rc=14)`
   - `PASS nc_state_nonpropose_root (rc=14)`
7. **`OMCG01` Hard Send Lock:**
   - `PASS nc_legacy_no_approval (rc=13)`
   - `PASS nc_legacy_wrong_approval (rc=13)`
   - `PASS send_legacy_exact_approval (rc=0)`
   - `PASS send_native_util_negot (rc=0)`
   - `PASS nc_salon_no_auto_send (rc=13)`
   - `PASS nc_draft_only_no_auto_send (rc=13)`
8. **Static `.om` Hazard Audit (`omega-inspector`):**
   - `[omega-inspector] scanned=13 clean=8 advisory=5 blocked=0`
   - `PASS omega_inspector_scan_strict`
9. **Lean 4.36.0 Formal Safety Model (`proofs/PostSafety.lean`):**
   - Command: `lean -DwarningAsError=true proofs/PostSafety.lean` (`exit 0`)
   - `sorry_count: 0`, `native_decide_count: 0`
   - `axioms: [propext, Classical.choice, Quot.sound]` (positive theorems `9/9` proved; broken-model controls `4/4` axiom-free `[]`)
   - `broken_model_controls: 4/4 REFUTED_AS_EXPECTED` (proving non-vacuity):
     - `negative_control_revoked_admitted_in_broken_model` (`refuted: true`, `REFUTED_AS_EXPECTED`)
     - `negative_control_plane_escalated_in_broken_model` (`refuted: true`, `REFUTED_AS_EXPECTED`)
     - `negative_control_legacy_autosends_in_broken_model` (`refuted: true`, `REFUTED_AS_EXPECTED`)
     - `negative_control_replay_succeeds_in_broken_model` (`refuted: true`, `REFUTED_AS_EXPECTED`)

## Honest Scope & Limits

- This receipt establishes **host-verified Milestone 1** (`VERIFIED`) on DGX Spark Linux AArch64.
- Legacy IMAP/SMTP bridging (`mailhand` + `spark-mail`), native mTLS 1.3 peer transport (`omtls`), Pi 5 `omega-edge` deployment, and Omega Studio UI surfaces belong to Milestones 2 through 4 (`NOT_RUN` in M1).
- `vendor/crypto/ed_sign.om` and `sha512.om` are variable-time and intended strictly for local owner-controlled signing hosts.
