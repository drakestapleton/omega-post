# `omega-post`

**A complete Pure Seeded Omega (`OM-2`) droid-native communication protocol (`OMPOST01`), scoped capability admission engine, Living State Object DAG, legacy email firewall (`mailhand` + `spark-mail` + `cortex`), mutual-Ed25519 + X25519/ChaCha20-Poly1305 peer transport, zero-JS edge gatekeeper, and calm local HUD + Omega Studio panel. Zero C, zero `gcc`, zero `libc`, zero OpenSSL (`577,608`-byte static Linux AArch64 ELF).**

## What This Unlocks For You

Legacy email works like an unlocked mailbox on the street: any stranger can shove unverified text into your attention queue for fractions of a cent, tracking pixels report back the second you read a message, and 40-email reply chains hide what was actually decided.

Think of `omega-post` like a **cryptographic security desk and chief of staff** in front of your communication:

- **Zero spam by architecture:** Every sender uses a scoped, revocable **Capability Address** (`caps.tsv`) with a hard plane ceiling, intent bitmask, expiry, and rate budget, or clears a **Proof-of-Care** bond at the edge perimeter.
- **No more `Re: Re: Fwd:` archaeology:** Ongoing coordination syncs as signed **Living State Object** transitions (`PROPOSE -> COUNTER -> ACCEPT / REJECT / SUPERSEDE`) chained by SHA-256 `parent_hash` and indexed in `cortex`.
- **Hard human authority (`OMCG01`):** Any message bridged from legacy email (`LEGACY_BRIDGE`) is permanently tainted as untrusted data, sanitized of tracking pixels and scripts, screened for prompt injection, and blocked from outbound sending without an explicit human approval matching the exact SHA-256 of the draft bytes.
- **Calm three-plane surfaces:** Separate your communication into **Decision Queue** (1-click SHA-256-locked Approve/Reject), **Human Salon** (trusted people, zero trackers), **Utility Ledger** (silent droid filing), and **Capability Manager** (1-click mint/revoke across 4 AienOS themes).

## All 4 Milestones `VERIFIED` (`105/105` Gate Checks PASS)

| Milestone | Scope | Status & Evidence |
| :--- | :--- | :--- |
| **M1** | `OMPOST01` wire codec, RFC 8032 Ed25519 sign/verify, Proof-of-Care bond, Living State Object DAG, scoped capability engine, atomic replay guard, `OMCG01` send lock, Lean 4.36.0 proof | **VERIFIED** (`45/45` PASS, [`M1_VERIFICATION_RECEIPT.md`](docs/evidence/M1_VERIFICATION_RECEIPT.md)) |
| **M2** | Legacy email firewall (`mailhand` + `spark-mail` + `cortex`), zero-tracker sanitizer, prompt-injection firewall, 3-plane Tier-0 triage, `OMCG01` safe draft staging, zero GPU wakes | **VERIFIED** (`22/22` PASS, `CORTEX_HTTP=201`, `0` GPU wakes, [`M2_VERIFICATION_RECEIPT.md`](docs/evidence/M2_VERIFICATION_RECEIPT.md)) |
| **M3** | Native mutual-Ed25519 + constant-time X25519/ChaCha20-Poly1305 peer transport, bounded droid-to-droid `PROPOSE -> ACCEPT` negotiation, `T-002` wakes, zero-JS Edge Gatekeeper | **VERIFIED** (`18/18` PASS, [`M3_VERIFICATION_RECEIPT.md`](docs/evidence/M3_VERIFICATION_RECEIPT.md)) |
| **M4** | Pure-OM-2 loopback HUD API (`hud-serve`), AienOS 4-theme zero-tracker local HUD + `<omega-post-panel>` Omega Studio Web Component, SHA-256 human approval, 1-click mint/revoke | **VERIFIED** (`20/20` PASS, `brand-check: 0 fail`, [`M4_VERIFICATION_RECEIPT.md`](docs/evidence/M4_VERIFICATION_RECEIPT.md)) |

## 30-Second Quickstart (Linux AArch64)

Requires only this repository and the pinned `omc` compiler recorded in [`PIN`](PIN) (`build.sh` refuses any compiler whose SHA-256 does not match `PIN`).

```sh
# 1. Build the static Pure-OM-2 executable
OMC=/path/to/pinned/omc sh build.sh

# 2. Run the complete M1-M4 verification gate (105 checks + inspector + Lean 4)
sh tests/gate_m4.sh

# 3. Launch the calm local HUD on 127.0.0.1:18780
./build/omega-post hud-serve 18780 ./caps.tsv ./store ./drafts ./web 4096
```

### CLI Commands

```sh
omega-post keygen <seed64hex>
omega-post seal <out.post> <seed64hex> <cap32hex> <plane> <enc> <intent> <flags> <ts_ns> <seq> <bond_bits> <payload_file> [obj32hex] [parent64hex]
omega-post verify <capsule.post>
omega-post admit <capsule.post> <caps.tsv> <state_dir> <now_ns> [expected_tip_64hex]
omega-post send-gate <capsule.post> <caps.tsv> <outbound_file> <now_ns> [approval_sha_64hex]
omega-post sanitize <in_file> <out_file>
omega-post ingest-mail <mail_json_or_eml> <book_file> <store_dir> <drafts_dir> <bridge_seed_64hex> <cap32hex> <ts_ns> <seq>
omega-post cortex-sync <space> <canonical_name> <content_file> <port> <token_file>
omega-post discover <domain> <peers_tsv>
omega-post peer-serve <port> <server_seed_64hex> <peers_tsv> <caps_tsv> <store_dir> <now_ns> <max_conns>
omega-post peer-send <host_ip> <port> <client_seed_64hex> <server_pk_64hex> <capsule_file> [reply_out_file]
omega-post edge-serve <port> <caps_tsv> <state_dir> <now_ns> <max_reqs>
omega-post hud-serve <port> <caps_tsv> <store_dir> <drafts_dir> <web_dir> <max_reqs>
omega-post selftest
```

## Verification Receipts & Honest Boundaries

Full receipts and checksums live in [`docs/evidence/SHA256SUMS.txt`](docs/evidence/SHA256SUMS.txt).

| Gate | Measured Result | Scope & Honest Limits |
| :--- | :--- | :--- |
| **Static AArch64 ELF (`build/omega-post`)** | `577,608` bytes (`statically linked, not a dynamic executable`), SHA-256 `0d7f4b19...bb5e8` | Built on DGX Spark Linux AArch64 with pinned `omc` (`PIN`) |
| **Complete M1-M4 Suite (`tests/gate_m4.sh`)** | **`105/105` PASS, `0` FAIL** (`M1=45, M2=22, M3=18, M4=20`) | Host-verified on DGX Spark AArch64; live IMAP creds & Pi 5 DNS cutover are operator steps |
| **Static `.om` Hazard Audit** | **`scanned=28 clean=19 advisory=9 blocked=0`** (`omega-inspector`) | `9` advisories are vendored `export fn` units from `vendor/crypto/` |
| **AienOS Brand & Zero-Tracker UI** | **`0 failure(s), 0 warning(s)`** (`brand-check.sh`), `0` external URLs, strict CSP `default-src 'self'` | Tested live via `hud-serve` HTTP/JSON API + static asset serving |
| **Lean 4.36.0 Safety Model (`proofs/PostSafety.lean`)** | **`11/11` positive theorems + `5/5` broken-model negative controls**, `sorry_count: 0`, `native_decide_count: 0`, `axioms: [propext, Classical.choice, Quot.sound]`, `broken_model_controls: 5/5 refuted: true (REFUTED_AS_EXPECTED)` | Proves finite-state admission, replay, DAG, prompt-injection quarantine, and `OMCG01` send-lock model |

**Cryptographic boundary note:** `vendor/crypto/{ct_cmp,ct_x25,x25519,ct_cc,ct_p1,chacha,poly}.om` are constant-time audited via `omtls` `ctscan`; `ed25519.om` verifies public inputs; `ed_sign.om` and `sha512.om` are variable-time and intended strictly for local owner-controlled signing hosts.

## License

Licensed under `Apache-2.0 WITH LLVM-exception` (see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE)).
