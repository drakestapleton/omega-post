# Milestone 2 Verification Receipt (`omega-post`)

- **Date (UTC):** 2026-12-14
- **Host:** DGX Spark Linux AArch64
- **Compiler Pin (`PIN`):** `omega-mv` `2d0d23498f9c57d9d3b3fe98bc6ddc350fc09703`, `omc` SHA-256 `6ac2b1e7bd9b37f8800a0199960f9cb8170707d9fc58f51f3f00125a2d070173`
- **Output Artifact:** `build/omega-post` (static Linux AArch64 ELF, SHA-256 `f8810b4585c9a02d18c0df8ee11cc523f008d866e2b622620713a1c2347d20ba`)

## Reproduction Command

```sh
sh tests/gate_m2.sh
```

## Gate Results (`45/45` M1 Regression + `22/22` M2 Gate PASS, `0` FAIL)

1. **M1 Regression Suite:** `PASS=45 FAIL=0` (including `omega-inspector`: `scanned=18 clean=11 advisory=7 blocked=0`)
2. **Zero-Tracker Sanitizer (`src/bridge/sanitize.om`):**
   - `PASS sanitizer_strip_all (trackers=1 scripts=2 injection=0)`: stripped remote tracking `<img>`, `<script>`, `<iframe>`, CSS `url(...)`, `utm_*`, `fbclid`, `gclid`
   - `PASS sanitizer_img_blocked_marker`
3. **Adversarial & 3-Plane Triage Corpus (`src/bridge/classify.om`, `mailhand_bridge.om`, `ingest_cmd.om`):**
   - Known human letter -> `salon`, zero auto-draft, signed `LEGACY_BRIDGE` `OMPOST01` capsule verified
   - Known human scheduling ask -> `decision`, `OMCG01` safe draft (`requires_human_send: true`), `send-gate` blocks auto-send (`rc=13`)
   - Vendor receipt with pixel beacon -> `utility`, `trackers_stripped: 1`
   - Prompt injection (even from trusted address book) -> `quarantine`, `injection_blocked: 1`, zero draft staged
   - `override omcg01` / `rm -rf` injection -> `quarantine`, `injection_blocked: 1`
   - Spoofed `spf=fail dkim=fail dmarc=fail` -> `quarantine`, `auth: 3`
   - Bulk newsletter (`List-Unsubscribe`, promo) -> `quarantine`
   - Authenticated unknown proposal (`spf=pass dkim=pass`) -> `decision`, `auth: 1`
4. **Live Ecosystem Integration:**
   - Live `spark-mail` JSON read-only ingestion + Ed25519 capsule verify (`PASS e9_live_spark_mail_ingested`, `PASS e9_live_spark_mail_capsule_verified`)
   - Real `mailhand` CLI sandbox Maildir interop (`PASS e10_mailhand_sandbox_list`)
   - Real Pure-Omega `cortex` binary HTTP `201` write + readback (`PASS e11_cortex_sync_201`, `PASS e11_cortex_readback_verified`)
   - Zero unprompted GPU wakes (`omega-router :18090` stayed `gpu_phase=idle`, `gpu_pid=0`) (`PASS e12_zero_gpu_wake_verified`)
5. **Lean 4.36.0 Formal Safety Model (`proofs/PostSafety.lean`):**
   - Command: `lean -DwarningAsError=true proofs/PostSafety.lean` (`exit 0`)
   - `sorry_count: 0`, `native_decide_count: 0`
   - `axioms: [propext, Classical.choice, Quot.sound]` (`11/11` positive theorems proved, including `injection_always_quarantined_no_draft` and `auth_fail_never_reaches_salon_or_draft`)
   - `broken_model_controls: 5/5 REFUTED_AS_EXPECTED` (`refuted: true`, all 5 axiom-free `[]`, including `negative_control_injection_stages_draft_in_broken_model`)

## Honest Scope & Limits

- Live IMAP credential sync (`~/.mailhand/accounts`) is not configured on Spark; read-only live inbox mirroring activates once the operator supplies `~/.mailhand/accounts` (mode `0600`). All offline/sandbox `mailhand`, live `spark-mail`, and real `cortex` paths are verified end-to-end.
