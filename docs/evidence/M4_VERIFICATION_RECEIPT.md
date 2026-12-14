# Milestone 4 Verification Receipt (`omega-post`)

- **Date (UTC):** 2026-12-14
- **Host:** DGX Spark Linux AArch64
- **Compiler Pin (`PIN`):** `omega-mv` `2d0d23498f9c57d9d3b3fe98bc6ddc350fc09703`, `omc` SHA-256 `6ac2b1e7bd9b37f8800a0199960f9cb8170707d9fc58f51f3f00125a2d070173`
- **Output Artifact:** `build/omega-post` (`577,608` bytes, `ELF 64-bit LSB executable, ARM aarch64, statically linked, no section header`), SHA-256 `0d7f4b19f7a2f344bb7faff4f8d5b64975a9faeb22e827f3e2a54b40948bb5e8`

## Reproduction Command

```sh
sh tests/gate_m4.sh
```

## Full M1 through M4 Gate Results (`105/105` PASS, `0` FAIL)

1. **M1 + M2 + M3 Regression + Static Audit + Lean 4.36.0:**
   - `M1 GATE SUMMARY: PASS=45 FAIL=0`
   - `M2 GATE SUMMARY: PASS=22 FAIL=0` (`CORTEX_HTTP=201`, `0` unprompted GPU wakes)
   - `M3 GATE SUMMARY: PASS=18 FAIL=0` (mutual-Ed25519 + X25519/ChaCha20-Poly1305 tunnel, droid negotiation, `T-002` wakes, zero-JS edge gate)
   - `omega-inspector`: `scanned=28 clean=19 advisory=9 blocked=0`
   - `proofs/PostSafety.lean`: `sorry_count: 0`, `native_decide_count: 0`, `axioms: [propext, Classical.choice, Quot.sound]`, `broken_model_controls: 5/5 refuted: true (REFUTED_AS_EXPECTED)`
2. **AienOS Brand & Zero-Tracker Web Audit (`web/`):**
   - `brand-check.sh web`: `0 failure(s), 0 warning(s)` (4 themes: dark, light, contrast, cvd via `tokens.css`; official `aienos-mark.svg`)
   - `PASS m4_web_zero_external_urls` (zero third-party URLs, fonts, trackers, or embeds in `web/`)
3. **Pure-OM-2 Loopback HUD Server & Omega Studio Panel (`src/ui/hud_api.om`, `web/studio-panel.mjs`):**
   - `PASS m4_hud_root_200_csp` (`Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'`)
   - `PASS` HTTP `200` on all 5 local assets (`tokens.css`, `hud.css`, `hud.mjs`, `studio-panel.mjs`, `aienos-mark.svg`)
   - `PASS` HTTP `200` on all 5 JSON API endpoints (`/api/post/health`, `/decisions`, `/salon`, `/utility`, `/caps`)
4. **End-to-End `OMCG01` SHA-256 Human Approval & Negative Controls:**
   - `PASS m4_nc_approve_path_traversal_400` (`../etc/passwd` rejected `400`)
   - `PASS m4_nc_approve_wrong_sha_409` (`draft_sha256_mismatch`, `omcg01: blocked`)
   - `PASS m4_approve_exact_sha_200_receipt` (`omcg01_verified: true` + durable `approvals.jsonl` entry)
5. **1-Click Capability Mint & Instant Revoke Propagation:**
   - `PASS m4_cap_mint_201` (`getrandom` 128-bit capability ID appended to `caps.tsv`)
   - `PASS m4_minted_cap_admits_rc0` (minted capability admits valid capsule `rc=0`)
   - `PASS m4_cap_revoke_200` + `PASS m4_api_caps_shows_revoked` (atomic `.tmp` + `fsync` + `renames` update)
   - `PASS m4_revoke_propagates_cap_revoked (rc=6)` (admission immediately rejects revoked capability)

## Honest Scope & Limits

- All 4 milestones are host-verified on DGX Spark Linux AArch64 (`105/105` checks PASS).
- Two operator-only deployment steps remain intentionally manual and unexecuted until you supply credentials or choose live cutover:
  1. Supplying live IMAP/SMTP credentials in `~/.mailhand/accounts` (mode `0600`) to enable live read-only mirroring and outbound SMTP delivery.
  2. Binding `edge-serve` on production Raspberry Pi 5 `omega-edge` behind a public domain.
