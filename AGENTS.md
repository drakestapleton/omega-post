# omega-post (AGENTS.md)

Pure Seeded Omega (`OM-2`) droid-native communication protocol (`OMPOST01`), scoped capability admission engine, Living State Object DAG, and `mailhand` legacy email bridge.

## Non-Negotiable Rules

1. **Pure Seeded Omega only:** Zero `.c`, `.h`, `gcc`, OpenSSL, or Python/Node runtime code. Compile exclusively with the pinned AArch64 `omc` recorded in `PIN`.
2. **Droids, never bots:** Call autonomous Omega agents `droids` across code, CLI, docs, and UI.
3. **`OMCG01` Hard Send Lock:** Any capsule carrying `LEGACY_BRIDGE` (`0x0008`) is strictly untrusted data and can never trigger an outbound send without an explicit `HUMAN_SIGNED_APPROVAL` token matching the exact SHA-256 of the outbound bytes.
4. **Plane Ceiling & Fail-Closed Admission:** No sender may escalate `plane` above the capability's `max_plane`. Revoked, expired, replayed, tampered, or over-budget capsules are always rejected. Damaged `EMERGENCY` (`plane=3`) capsules never execute emergency actions; they reject or demote safely.
5. **Verification before landing:** Before landing any commit on Interplane `main` (`spark:git/omega-post.git`) and syncing GitHub:
   - Run `sh tests/gate_m1.sh` on Spark AArch64 (all positive vectors + all negative controls pass).
   - Run `lean -DwarningAsError=true proofs/PostSafety.lean` (`0 sorry`, `0 native_decide`, standard axioms only, broken-model negative controls verified).
   - Run `omega-inspector scan --strict` (`0` blocked hazards across `src/`).
   - Run `omega-receipt-lint check` on receipts and `shasum -a 256 -c docs/evidence/SHA256SUMS.txt` from the repo root.
6. **Zero duplicate primitives:** Reuse `mailhand` for Maildir/MIME/IMAP/SMTP, `omtls` for TLS 1.3 transport, `tools/trit` for trinary wakes, and `cortex` (`CXLOG001`) for persistent state indexing.
