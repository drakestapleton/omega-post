# Milestone 3 Verification Receipt (`omega-post`)

- **Date (UTC):** 2026-12-14
- **Host:** DGX Spark Linux AArch64
- **Compiler Pin (`PIN`):** `omega-mv` `2d0d23498f9c57d9d3b3fe98bc6ddc350fc09703`, `omc` SHA-256 `6ac2b1e7bd9b37f8800a0199960f9cb8170707d9fc58f51f3f00125a2d070173`
- **Output Artifact:** `build/omega-post` (static Linux AArch64 ELF, SHA-256 `59be933b2ae0e12125ae8376be3af25906585f2cc9a8e0a795dfe23aa92301fc`)

## Reproduction Command

```sh
sh tests/gate_m3.sh
```

## Gate Results (`45/45` M1 + `22/22` M2 + `18/18` M3 PASS, `0` FAIL)

1. **M1 + M2 Regression + Static Audit + Lean 4.36.0:**
   - `M1 GATE SUMMARY: PASS=45 FAIL=0`
   - `M2 GATE SUMMARY: PASS=22 FAIL=0`
   - `omega-inspector`: `scanned=27 clean=19 advisory=8 blocked=0`
   - `proofs/PostSafety.lean`: `sorry_count: 0`, `native_decide_count: 0`, `axioms: [propext, Classical.choice, Quot.sound]`, `broken_model_controls: 5/5 refuted: true (REFUTED_AS_EXPECTED)`
2. **Dual-Mode Peer Discovery (`src/net/peer_transport.om`):**
   - `PASS m3_discover_native_peer` (`NATIVE 127.0.0.1 19291 <pubkey>`)
   - `PASS m3_discover_legacy_fallback` (`LEGACY_FALLBACK mailhand`)
3. **Two-Node Mutual-Ed25519 + X25519 + ChaCha20-Poly1305 Native Exchange:**
   - Uses constant-time `omtls` primitives (`ct_x25`, `x25519`, `ct_cc`, `ct_p1`, `chacha`, `poly`, `ct_cmp`) + `getrandom` ephemeral keys + RFC 8032 Ed25519 mutual pinning (`peers.tsv`).
   - `PASS m3_native_propose_admitted (PEER_SEND OK rc=0 reply_bytes=274)`
   - `PASS m3_droid_negot_accept_verified` + `PASS m3_droid_negot_dag_chained` (signed `ACCEPT` reply chained to `PROPOSE` `parent_hash`)
   - `PASS m3_durable_native_stored` + `PASS m3_trinary_wake_1_emitted` + `PASS m3_verified_emergency_wake_2`
   - Negative controls: `PASS m3_nc_replay_over_tunnel_rejected (rc=11)`, `PASS m3_nc_hostile_peer_rejected (rc=4)`, `PASS m3_nc_wrong_server_pin_rejected (rc=4)`
4. **Pi 5 `omega-edge` Capability Perimeter & Zero-JS Proof-of-Care Server (`src/net/edge_gate.om`):**
   - `PASS m3_edge_health_200`
   - `PASS m3_edge_challenge_200_zero_js_zero_trackers` (`Content-Security-Policy: default-src 'none'`, zero `<script>`, zero external URLs)
   - `PASS m3_edge_challenge_revoked_403`
   - `PASS m3_edge_ingress_bonded_200` (`{"admitted":true,"trit":1,"sha256":"..."}`)
   - `PASS m3_edge_ingress_replay_409` (`code=11`), `PASS m3_edge_ingress_nobond_402` (`code=10`), `PASS m3_edge_ingress_revoked_403` (`code=6`)

## Honest Scope & Limits

- Verified over live loopback TCP on DGX Spark Linux AArch64 (`edge-serve` and `peer-serve`). Deploying `edge-serve` onto production Raspberry Pi 5 `omega-edge` behind public DNS is left to operator deployment cutover so live public sites are never disturbed unprompted.
