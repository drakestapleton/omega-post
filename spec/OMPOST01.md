# `OMPOST01` Wire & Policy Specification (v1)

## 1. Purpose

`OMPOST01` is the canonical, proof-carrying wire capsule for **omega-post**, a droid-native replacement for legacy email. Every native message, Living State Object transition, or sanitized legacy email bridge item is serialized into one bounded `OMPOST01` capsule with deterministic offsets, strict Ed25519 authentication, scoped capability admission, and monotonic replay protection.

## 2. Binary Wire Layout (Little-Endian)

Total capsule length: `128 + 4 + payload_len + 96 + bond_len` bytes, with `payload_len <= 65536` (`64 KiB` inline cap) and `bond_len` in `{0, 40}`.

### 2.1 Fixed Header (128 Bytes)

| Offset | Size | Type | Field | Semantics |
|---:|---:|---|---|---|
| `0` | `8` | `u8[8]` | `magic` | ASCII `"OMPOST01"` (`4f 4d 50 4f 53 54 30 31`) |
| `8` | `2` | `u16` | `version` | Must be `1` |
| `10` | `2` | `u16` | `flags` | `0x0001` ENCRYPTED, `0x0002` REQUIRES_HUMAN, `0x0004` STATE_PATCH, `0x0008` LEGACY_BRIDGE, `0x0010` HAS_BOND, `0x0020` HAS_BLOBS |
| `12` | `1` | `u8` | `plane` | `0` UTILITY, `1` DECISION, `2` SALON, `3` EMERGENCY |
| `13` | `1` | `u8` | `encoding` | `0` OMEGESE_OMK, `1` TRINARY_OCB2, `2` STATE_PATCH_BIN, `3` HUMAN_UTF8, `4` LEGACY_SANITIZED |
| `14` | `2` | `u16` | `intent_code` | Intent bit index `0..63` (bit `1 << intent_code` checked against capability `allowed_intents`) |
| `16` | `8` | `u64` | `timestamp_ns` | Sender monotonic UTC timestamp in nanoseconds |
| `24` | `8` | `u64` | `sender_seq` | Strictly increasing sequence number per `(sender_pubkey, cap_id)` (`>= 1`) |
| `32` | `16` | `u8[16]` | `cap_id` | 128-bit Scoped Capability Address ID |
| `48` | `16` | `u8[16]` | `obj_id` | 128-bit Living State Object ID (`0x00..00` for standalone stateless note) |
| `64` | `32` | `u8[32]` | `parent_hash` | SHA-256 of the preceding capsule in `obj_id` (`0x00..00` for root) |
| `96` | `32` | `u8[32]` | `payload_hash` | SHA-256 of `payload[0..payload_len)` |

### 2.2 Payload & Authentication Trailer

| Offset | Size | Type | Field | Semantics |
|---:|---:|---|---|---|
| `128` | `4` | `u32` | `payload_len` | Inline payload byte count (`<= 65536`) |
| `132` | `payload_len` | `u8[]` | `payload` | Canonical payload bytes (`SHA-256(payload) == payload_hash`) |
| `132+N` | `32` | `u8[32]` | `sender_pubkey` | RFC 8032 Ed25519 32-byte public key |
| `164+N` | `64` | `u8[64]` | `signature` | RFC 8032 Ed25519 signature over `signing_preimage` |
| `228+N` | `0` or `40` | `bond_block` | `bond` | Present iff `flags & 0x0010 != 0`: `difficulty_bits (u32) || reserved (u32) || nonce (u64) || reserved2 (u64) || target_cap_hash (u8[16])` (total `40 B`) |

### 2.3 Domain-Separated Signing Preimage (180 Bytes)

Every signature signs the fixed-size 180-byte domain-separated preimage:

```text
preimage[0..16)    = "OMPOST01-SIGN-V1" (16 ASCII bytes)
preimage[16..144)  = header[0..128)
preimage[144..148) = payload_len (u32 little-endian)
preimage[148..180) = bond_hash[0..32)  (SHA-256(bond_block) if HAS_BOND else 32 zero bytes)
```

Signing the fixed 180-byte preimage (which already commits to `payload_hash = SHA-256(payload)`) guarantees bounded signing time and clean fit inside `edverify`'s `65536`-byte input buffer regardless of payload size.

### 2.4 Proof-of-Care Bond Verification (`HAS_BOND`)

For public front-door capabilities requiring `bond_min_bits > 0`:

```text
bond_digest = SHA-256("OMPOST01-BOND-V1" || cap_id[0..16) || sender_pubkey[0..32) || payload_hash[0..32) || nonce_le[0..8))
```

Admission requires `leading_zero_bits(bond_digest) >= max(cap.bond_min_bits, bond.difficulty_bits)` and `bond.difficulty_bits >= cap.bond_min_bits`.

## 3. Living State Object Transition Payload (`encoding=2`, `STATE_PATCH_BIN`)

When `flags & 0x0004` (`STATE_PATCH`) is set, the first 36 bytes of `payload` carry a structured transition header:

| Offset | Size | Field | Values |
|---:|---:|---|---|
| `0` | `1` | `op` | `1=PROPOSE`, `2=COUNTER`, `3=ACCEPT`, `4=REJECT`, `5=CANCEL`, `6=SUPERSEDE`, `7=NOTE` |
| `1` | `1` | `state_flags` | Reserved (`0`) |
| `2` | `2` | `body_len` | Length of UTF-8 / Omegese patch body following byte `36` |
| `4` | `32` | `prev_state_hash` | Expected current state hash (`0x00..00` for `PROPOSE` root) |
| `36` | `body_len` | `body` | Patch body bytes |

Invariant: `op == PROPOSE` on a new object requires `parent_hash == 0` and `prev_state_hash == 0`. Every subsequent transition (`COUNTER`, `ACCEPT`, `REJECT`, `CANCEL`, `SUPERSEDE`) requires `parent_hash != 0` and `parent_hash == expected_tip_hash`.

## 4. Scoped Capability Policy (`caps.tsv`)

Tab-separated policy rows (one capability per line, `#` comments ignored):

```text
cap_id_hex	label	max_plane	allowed_intents_hex	rate_limit	expires_ns	autonomy_mode	bond_min_bits	revoked
```

- `max_plane`: `0` (UTILITY), `1` (DECISION), `2` (SALON), `3` (EMERGENCY).
- `autonomy_mode`:
  - `0` = `SILENT_LOG` (utility ledger only; zero wake, zero send)
  - `1` = `DRAFT_ONLY` (`OMCG01` default; stage draft with `requires_human_send: true`)
  - `2` = `DROID_NEGOTIATE` (trusted native peer bounded utility negotiation; **forbidden** for `LEGACY_BRIDGE`)
  - `3` = `HUMAN_ONLY` (direct delivery to Human Salon; zero droid mediation)

## 5. Admission & `OMCG01` Invariants (Fail-Closed)

A capsule is admitted (`rc=0`) if and only if ALL of the following hold:
1. Header `magic == "OMPOST01"`, `version == 1`, `plane <= 3`, `encoding <= 4`, `intent_code < 64`, `payload_len <= 65536`.
2. `SHA-256(payload) == header.payload_hash` (constant-time `ot_ct_eq32`).
3. RFC 8032 strict Ed25519 signature over the 180-byte preimage verifies (`edverify(..., mode=0) == 1`). (For `LEGACY_BRIDGE` capsules wrapped locally by `mailhand_bridge`, signed by the local bridge key and permanently tainted with `LEGACY_BRIDGE`.)
4. `cap_id` exists in `caps.tsv`, `revoked == 0`, and (`expires_ns == 0` or `now_ns <= expires_ns`).
5. `header.plane <= cap.max_plane`.
6. `(cap.allowed_intents >> header.intent_code) & 1 == 1`.
7. If `cap.bond_min_bits > 0`, `HAS_BOND` is set and the Proof-of-Care bond clears `cap.bond_min_bits`.
8. Monotonic replay check passes: `header.sender_seq > last_seq` and `header.timestamp_ns >= last_ts` for `(sender_pubkey, cap_id)`.
9. Rate budget check passes: `used_in_window < cap.rate_limit`.
10. **Send Gate (`OMCG01`):** Outbound delivery is permitted iff EITHER (a) a valid `HUMAN_SIGNED_APPROVAL` matches `SHA-256(outbound_bytes)`, OR (b) `!LEGACY_BRIDGE` AND `cap.autonomy_mode == DROID_NEGOTIATE` AND `plane == UTILITY`.

### Deterministic Error Exit Codes (`omega-post` CLI)

| Exit | Code | Meaning |
|---:|---|---|
| `0` | `OK` | Admitted / verified / succeeded |
| `1` | `USAGE` | Invalid CLI arguments |
| `2` | `MALFORMED` | Bad magic, version, bounds, or truncated capsule |
| `3` | `BAD_HASH` | `payload_hash` mismatch |
| `4` | `BAD_SIG` | Ed25519 signature invalid |
| `5` | `CAP_UNKNOWN` | Capability ID not found |
| `6` | `CAP_REVOKED` | Capability revoked |
| `7` | `CAP_EXPIRED` | Capability expired |
| `8` | `PLANE_ESCALATION` | `plane > cap.max_plane` |
| `9` | `INTENT_DENIED` | Intent bit not permitted by capability |
| `10` | `BOND_FAILED` | Missing or insufficient Proof-of-Care bond |
| `11` | `REPLAY` | Non-monotonic `sender_seq` or backwards `timestamp_ns` |
| `12` | `RATE_LIMIT` | Capability rate budget exhausted |
| `13` | `SEND_LOCKED` | `OMCG01` send gate refused (missing human approval or tainted `LEGACY_BRIDGE`) |
| `14` | `STATE_DAG_ERR` | Invalid Living State Object transition (`parent_hash` / `op` violation) |
| `15` | `IO_ERR` | File open / lock / atomic write / fsync failure |
