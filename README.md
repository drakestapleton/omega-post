# `omega-post`

**A pure Seeded Omega (`OM-2`) droid-native communication protocol (`OMPOST01`), scoped capability admission engine, Living State Object DAG, and `OMCG01` hard send lock. Zero C, zero `gcc`, zero `libc`, zero OpenSSL (`123,032`-byte static Linux AArch64 ELF).**

## What This Unlocks For You

Legacy email works like an unlocked mailbox on the street: any stranger can shove unverified text into your attention queue for fractions of a cent, tracking pixels report back the second you read a message, and 40-email reply chains hide what was actually decided.

Think of `omega-post` like a **cryptographic security desk and chief of staff** in front of your communication:

- **Zero spam by architecture:** Every sender uses a scoped, revocable **Capability Address** (`caps.tsv`) with a hard plane ceiling, intent bitmask, expiry, and rate budget, or must clear a **Proof-of-Care** bond for public front-door addresses.
- **No more `Re: Re: Fwd:` archaeology:** Ongoing coordination syncs as signed **Living State Object** transitions (`PROPOSE -> COUNTER -> ACCEPT / REJECT / SUPERSEDE`) chained by SHA-256 `parent_hash`.
- **Hard human authority (`OMCG01`):** Any message bridged from legacy email (`LEGACY_BRIDGE`) is permanently tainted as untrusted data and can never trigger an outbound send without an explicit human approval matching the exact SHA-256 of the outbound bytes.
- **Standalone verification:** Every protocol invariant is backed by a `45/45`-case runtime gate (including RFC 8032 Ed25519 Test Vector 1 and tamper/replay/escalation negative controls) and a zero-`sorry` Lean 4.36.0 finite-state safety proof (`proofs/PostSafety.lean`).

## Current Status (Milestones 1, 2 & 3 `VERIFIED`)

| Milestone | Scope | Status |
| :--- | :--- | :--- |
| **M1** | `OMPOST01` wire codec, RFC 8032 Ed25519 sign/verify, Proof-of-Care bond, Living State Object DAG, scoped capability engine, atomic replay guard, `OMCG01` send lock, Lean 4.36.0 proof | **VERIFIED** (`45/45` gate pass, `0` blocked hazards, `0 sorry`) |
| **M2** | Legacy email firewall (`mailhand` + `spark-mail` + `cortex`), zero-tracker sanitizer, prompt-injection firewall, 3-plane Tier-0 triage, `OMCG01` safe draft staging, zero GPU wakes | **VERIFIED** (`22/22` M2 gate + `45/45` M1 regression, `CORTEX_HTTP=201`, `0` GPU wakes) |
| **M3** | Native mutual-Ed25519 + X25519/ChaCha20-Poly1305 peer transport, bounded droid-to-droid `PROPOSE -> ACCEPT` negotiation, `T-002` wakes, zero-JS Edge Capability & Proof-of-Care Gatekeeper | **VERIFIED** (`18/18` M3 gate + `67/67` M1/M2 regression, `0` blocked hazards) |
| **M4** | Omega Studio (`omega-verdant`) native panel + Spark local HUD (Decision Queue, Human Salon, Utility Ledger, Capability Manager) | Planned (next) |

## 30-Second Quickstart (Linux AArch64)

Requires only this repository and the pinned `omc` compiler recorded in [`PIN`](PIN) (`build.sh` refuses any compiler whose SHA-256 does not match `PIN`).

```sh
# 1. Build the 120 KiB static Pure-OM-2 executable
OMC=/path/to/pinned/omc sh build.sh

# 2. Run built-in selftest
./build/omega-post selftest

# 3. Run the complete Milestone 1 verification gate (45 checks + inspector + Lean 4)
sh tests/gate_m1.sh
```

### CLI Commands

```sh
omega-post keygen <seed64hex>
omega-post seal <out.post> <seed64hex> <cap32hex> <plane> <enc> <intent> <flags> <ts_ns> <seq> <bond_bits> <payload_file> [obj32hex] [parent64hex]
omega-post verify <capsule.post>
omega-post admit <capsule.post> <caps.tsv> <state_dir> <now_ns> [expected_tip_64hex]
omega-post send-gate <capsule.post> <caps.tsv> <outbound_file> <now_ns> [approval_sha_64hex]
omega-post selftest
```

## Verification Receipts & Honest Boundaries

Full receipts and checksums live in [`docs/evidence/M1_VERIFICATION_RECEIPT.md`](docs/evidence/M1_VERIFICATION_RECEIPT.md), [`docs/evidence/M1_LEAN_RECEIPT.json`](docs/evidence/M1_LEAN_RECEIPT.json), and [`docs/evidence/SHA256SUMS.txt`](docs/evidence/SHA256SUMS.txt).

| Gate | Measured Result | Scope & Honest Limits |
| :--- | :--- | :--- |
| **Static AArch64 ELF (`build/omega-post`)** | `123,032` bytes (`not a dynamic executable`), SHA-256 `272e96ac...89456` | Built on DGX Spark Linux AArch64 with pinned `omc` (`PIN`) |
| **M1 Verification Gate (`tests/gate_m1.sh`)** | **`45/45` PASS, `0` FAIL** (RFC 8032 vec 1, PoW bond, replay, rate limit, tamper, policy, DAG, `OMCG01` send lock) | Host-verified on DGX Spark AArch64; M2-M4 network/UI not yet built |
| **Static `.om` Hazard Audit** | **`scanned=13 clean=8 advisory=5 blocked=0`** (`omega-inspector`) | `5` advisories are vendored `export fn` units from `vendor/crypto/` |
| **Lean 4.36.0 Safety Model (`proofs/PostSafety.lean`)** | **`9/9` positive theorems + `4/4` broken-model negative controls**, `sorry_count: 0`, `native_decide_count: 0`, `axioms: [propext, Classical.choice, Quot.sound]`, `broken_model_controls: 4/4 refuted: true (REFUTED_AS_EXPECTED)` | Proves finite-state policy and transition model; runtime crypto/FS tested by `gate_m1.sh` |

**Cryptographic boundary note:** `vendor/crypto/ct_cmp.om` is constant-time audited via `omtls` `ctscan`; `vendor/crypto/ed25519.om` verifies public inputs; `vendor/crypto/ed_sign.om` and `sha512.om` are variable-time and intended strictly for local owner-controlled signing hosts.

## License

Licensed under `Apache-2.0 WITH LLVM-exception` (see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE)).
