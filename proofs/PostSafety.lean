/-!
# omega-post Formal Safety Model (`proofs/PostSafety.lean`)

Self-contained Lean 4 kernel model (zero external dependencies, zero `sorry`,
zero `native_decide`, zero custom axioms) verifying the Tier-0 admission,
monotonic replay, Living State Object DAG, and `OMCG01` hard send-lock
invariants of `omega-post` (`OMPOST01`).

## Model-to-System Link
Each modeled predicate corresponds directly to the Pure Seeded Omega (`.om`)
implementation in `omega-post`:
- `admitPure`   <-> `src/policy/admit.om` (`op_admit_pure`)
- `replayStep`  <-> `src/policy/replay.om` (`op_replay_check_commit`)
- `stateDagOk`  <-> `src/wire/state_obj.om` (`op_state_validate`)
- `sendGate`    <-> `src/policy/admit.om` (`op_send_gate`)

Note: These theorems verify the finite-state policy and transition model.
Runtime binary execution, Ed25519 cryptography, and filesystem durability
are verified separately by `tests/gate_m1.sh`.
-/

namespace OmegaPost

/-- Canonical admission and send-gate status codes (matching spec/OMPOST01.md). -/
inductive Status where
  | ok
  | badCrypto
  | capRevoked
  | capExpired
  | planeEscalation
  | intentDenied
  | bondFailed
  | replay
  | rateLimit
  | sendLocked
  | stateDagErr
  deriving DecidableEq, Repr

/-- Capability policy row modeled after `caps.tsv` / `src/policy/caps.om`. -/
structure CapPolicy where
  maxPlane       : Nat     -- 0=UTILITY, 1=DECISION, 2=SALON, 3=EMERGENCY
  allowedIntents : Nat → Bool
  rateLimit      : Nat     -- 0 = unlimited
  expiresNs      : Nat     -- 0 = no expiry
  autonomyMode   : Nat     -- 0=SILENT_LOG, 1=DRAFT_ONLY, 2=DROID_NEGOTIATE, 3=HUMAN_ONLY
  bondMinBits    : Nat
  revoked        : Bool

/-- Inbound capsule metadata modeled after `src/wire/capsule.om` & `state_obj.om`. -/
structure Capsule where
  hashValid    : Bool
  sigValid     : Bool
  legacyBridge : Bool
  statePatch   : Bool
  hasBond      : Bool
  bondBits     : Nat
  plane        : Nat
  intent       : Nat
  ts           : Nat
  seq          : Nat
  stateOp      : Nat       -- 1=PROPOSE, 2..7=non-root transitions
  parentZero   : Bool
  parentEqTip  : Bool

/-- Durable per-(sender, cap) replay and rate-budget state (`src/policy/replay.om`). -/
structure ReplayState where
  lastSeq : Nat
  lastTs  : Nat
  used    : Nat
  deriving DecidableEq, Repr

/-- Living State Object DAG predicate (`src/wire/state_obj.om: op_state_validate`). -/
def stateDagOk (c : Capsule) (hasTip : Bool) : Bool :=
  if !c.statePatch then true
  else if c.stateOp < 1 || c.stateOp > 7 then false
  else if !hasTip then
    (c.stateOp == 1) && c.parentZero
  else
    (c.stateOp != 1) && (!c.parentZero) && c.parentEqTip

/-- Pure Tier-0 admission check (`src/policy/admit.om: op_admit_pure`). -/
def admitPure (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) : Status :=
  if !(c.hashValid && c.sigValid) then Status.badCrypto
  else if cap.revoked then Status.capRevoked
  else if cap.expiresNs > 0 && nowNs > cap.expiresNs then Status.capExpired
  else if c.plane > cap.maxPlane then Status.planeEscalation
  else if !cap.allowedIntents c.intent then Status.intentDenied
  else if cap.bondMinBits > 0 && !(c.hasBond && c.bondBits ≥ cap.bondMinBits) then Status.bondFailed
  else if !stateDagOk c hasTip then Status.stateDagErr
  else Status.ok

/-- Monotonic replay & rate-budget transition (`src/policy/replay.om`). -/
def replayStep (c : Capsule) (cap : CapPolicy) (st : ReplayState) : Status × ReplayState :=
  if c.seq == 0 || c.seq ≤ st.lastSeq then (Status.replay, st)
  else if c.ts < st.lastTs then (Status.replay, st)
  else if cap.rateLimit > 0 && st.used ≥ cap.rateLimit then (Status.rateLimit, st)
  else (Status.ok, { lastSeq := c.seq, lastTs := c.ts, used := st.used + 1 })

/-- Full admission combining pure checks and durable replay commit (`op_admit_full`). -/
def admitFull (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool)
    (st : ReplayState) : Status × ReplayState :=
  match admitPure c cap nowNs hasTip with
  | Status.ok => replayStep c cap st
  | err       => (err, st)

/-- Effective emergency execution flag: true only if admitted with plane = 3. -/
def triggersEmergency (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool)
    (st : ReplayState) : Bool :=
  (admitFull c cap nowNs hasTip st).1 == Status.ok && c.plane == 3

/-- `OMCG01` Hard Send Lock (`src/policy/admit.om: op_send_gate`). -/
def sendGate (c : Capsule) (cap : CapPolicy) (nowNs : Nat)
    (hasApproval : Bool) (approvalMatches : Bool) : Status :=
  if !(c.hashValid && c.sigValid) then Status.badCrypto
  else if cap.revoked then Status.capRevoked
  else if cap.expiresNs > 0 && nowNs > cap.expiresNs then Status.capExpired
  else if hasApproval then
    if approvalMatches then Status.ok else Status.sendLocked
  else if c.legacyBridge then Status.sendLocked
  else if c.plane != 0 then Status.sendLocked
  else if cap.autonomyMode != 2 then Status.sendLocked
  else Status.ok

/-! ## Positive Safety Invariants -/

theorem revoked_cap_always_rejected
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hrev : cap.revoked = true) :
    (admitFull c cap nowNs hasTip st).1 ≠ Status.ok := by
  unfold admitFull admitPure
  cases hcrypto : (c.hashValid && c.sigValid)
  · simp
  · simp [hrev]

theorem expired_cap_always_rejected
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hpos : cap.expiresNs > 0) (hexp : nowNs > cap.expiresNs) :
    (admitFull c cap nowNs hasTip st).1 ≠ Status.ok := by
  unfold admitFull admitPure
  cases hcrypto : (c.hashValid && c.sigValid)
  · simp
  · cases hrev : cap.revoked
    · simp [hpos, hexp]
    · simp

theorem admitFull_ok_implies_pure_ok
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hok : (admitFull c cap nowNs hasTip st).1 = Status.ok) :
    admitPure c cap nowNs hasTip = Status.ok := by
  unfold admitFull at hok
  cases hp : admitPure c cap nowNs hasTip
  · rfl
  all_goals simp [hp] at hok

theorem plane_ceiling_never_exceeded
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hok : (admitFull c cap nowNs hasTip st).1 = Status.ok) :
    c.plane ≤ cap.maxPlane := by
  have hp := admitFull_ok_implies_pure_ok c cap nowNs hasTip st hok
  unfold admitPure at hp
  split at hp
  · simp at hp
  · split at hp
    · simp at hp
    · split at hp
      · simp at hp
      · split at hp
        · simp at hp
        · next hnot => omega

theorem intent_must_be_permitted
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hok : (admitFull c cap nowNs hasTip st).1 = Status.ok) :
    cap.allowedIntents c.intent = true := by
  have hp := admitFull_ok_implies_pure_ok c cap nowNs hasTip st hok
  unfold admitPure at hp
  split at hp
  · simp at hp
  · split at hp
    · simp at hp
    · split at hp
      · simp at hp
      · split at hp
        · simp at hp
        · split at hp
          · simp at hp
          · next hnot =>
            cases h : cap.allowedIntents c.intent
            · simp [h] at hnot
            · rfl

theorem replay_rejected_after_commit
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hok : (admitFull c cap nowNs hasTip st).1 = Status.ok) :
    (admitFull c cap nowNs hasTip (admitFull c cap nowNs hasTip st).2).1 ≠ Status.ok := by
  have hp := admitFull_ok_implies_pure_ok c cap nowNs hasTip st hok
  unfold admitFull at hok ⊢
  rw [hp] at hok ⊢
  simp only at hok ⊢
  unfold replayStep at hok ⊢
  split at hok
  · simp at hok
  · split at hok
    · simp at hok
    · split at hok
      · simp at hok
      · next h1 h2 h3 =>
        have hst :
          (if (c.seq == 0 || decide (c.seq ≤ st.lastSeq)) = true then (Status.replay, st)
           else if c.ts < st.lastTs then (Status.replay, st)
           else if (decide (cap.rateLimit > 0) && decide (st.used ≥ cap.rateLimit)) = true then (Status.rateLimit, st)
           else (Status.ok, { lastSeq := c.seq, lastTs := c.ts, used := st.used + 1 })).2
          = { lastSeq := c.seq, lastTs := c.ts, used := st.used + 1 } := by
          simp [h1, h2, h3]
        rw [hst]
        simp

theorem rate_limit_preserved
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hlim : cap.rateLimit > 0) (hbnd : st.used ≤ cap.rateLimit) :
    (admitFull c cap nowNs hasTip st).2.used ≤ cap.rateLimit := by
  unfold admitFull
  cases hp : admitPure c cap nowNs hasTip
  · simp [replayStep]
    split
    · exact hbnd
    · split
      · exact hbnd
      · split
        · exact hbnd
        · next hnot => simp; omega
  all_goals simp [hbnd]

theorem legacy_bridge_never_auto_sends
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasApproval approvalMatches : Bool)
    (hleg : c.legacyBridge = true)
    (hno : !(hasApproval && approvalMatches) = true) :
    sendGate c cap nowNs hasApproval approvalMatches ≠ Status.ok := by
  unfold sendGate
  cases hcrypto : (c.hashValid && c.sigValid)
  · simp
  · cases hrev : cap.revoked
    · cases hexp : (decide (cap.expiresNs > 0) && decide (nowNs > cap.expiresNs))
      · cases ha : hasApproval
        · simp [hleg]
        · cases hm : approvalMatches
          · simp
          · simp [ha, hm] at hno
      · simp
    · simp

theorem damaged_emergency_never_triggers
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) (st : ReplayState)
    (hbad : (c.hashValid && c.sigValid) = false) :
    triggersEmergency c cap nowNs hasTip st = false := by
  unfold triggersEmergency admitFull admitPure
  simp [hbad]

theorem state_dag_root_requires_propose_and_zero_parent
    (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (st : ReplayState)
    (hpatch : c.statePatch = true)
    (hok : (admitFull c cap nowNs false st).1 = Status.ok) :
    c.stateOp = 1 ∧ c.parentZero = true := by
  have hp := admitFull_ok_implies_pure_ok c cap nowNs false st hok
  unfold admitPure at hp
  split at hp
  · simp at hp
  · split at hp
    · simp at hp
    · split at hp
      · simp at hp
      · split at hp
        · simp at hp
        · split at hp
          · simp at hp
          · split at hp
            · simp at hp
            · split at hp
              · simp at hp
              · next hdag =>
                have hdag_t : stateDagOk c false = true := by
                  cases hd : stateDagOk c false
                  · simp [hd] at hdag
                  · rfl
                unfold stateDagOk at hdag_t
                simp [hpatch] at hdag_t
                exact hdag_t.2

/-! ## Broken-Model Negative Controls (Proving Non-Vacuity) -/

/-- Broken Model 1: forgets the revocation check. -/
def brokenAdmitNoRevoke (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) : Status :=
  if !(c.hashValid && c.sigValid) then Status.badCrypto
  else if cap.expiresNs > 0 && nowNs > cap.expiresNs then Status.capExpired
  else if c.plane > cap.maxPlane then Status.planeEscalation
  else if !cap.allowedIntents c.intent then Status.intentDenied
  else if !stateDagOk c hasTip then Status.stateDagErr
  else Status.ok

/-- Broken Model 2: forgets the plane ceiling check. -/
def brokenAdmitNoPlane (c : Capsule) (cap : CapPolicy) (nowNs : Nat) (hasTip : Bool) : Status :=
  if !(c.hashValid && c.sigValid) then Status.badCrypto
  else if cap.revoked then Status.capRevoked
  else if cap.expiresNs > 0 && nowNs > cap.expiresNs then Status.capExpired
  else if !cap.allowedIntents c.intent then Status.intentDenied
  else if !stateDagOk c hasTip then Status.stateDagErr
  else Status.ok

/-- Broken Model 3: forgets the `OMCG01` `legacyBridge` guard in `sendGate`. -/
def brokenSendNoLegacyGuard (c : Capsule) (cap : CapPolicy) (nowNs : Nat)
    (hasApproval : Bool) (approvalMatches : Bool) : Status :=
  if !(c.hashValid && c.sigValid) then Status.badCrypto
  else if cap.revoked then Status.capRevoked
  else if cap.expiresNs > 0 && nowNs > cap.expiresNs then Status.capExpired
  else if hasApproval then
    if approvalMatches then Status.ok else Status.sendLocked
  else if c.plane != 0 then Status.sendLocked
  else if cap.autonomyMode != 2 then Status.sendLocked
  else Status.ok

/-- Broken Model 4: forgets monotonic sequence check in replayStep. -/
def brokenReplayNoSeq (c : Capsule) (cap : CapPolicy) (st : ReplayState) : Status × ReplayState :=
  if cap.rateLimit > 0 && st.used ≥ cap.rateLimit then (Status.rateLimit, st)
  else (Status.ok, { lastSeq := c.seq, lastTs := c.ts, used := st.used + 1 })

private def sampleCapRevoked : CapPolicy :=
  { maxPlane := 2, allowedIntents := fun _ => true, rateLimit := 10,
    expiresNs := 0, autonomyMode := 1, bondMinBits := 0, revoked := true }

private def sampleCapUtilNegot : CapPolicy :=
  { maxPlane := 0, allowedIntents := fun _ => true, rateLimit := 10,
    expiresNs := 0, autonomyMode := 2, bondMinBits := 0, revoked := false }

private def sampleLegacyCap : Capsule :=
  { hashValid := true, sigValid := true, legacyBridge := true, statePatch := false,
    hasBond := false, bondBits := 0, plane := 0, intent := 1, ts := 100, seq := 1,
    stateOp := 0, parentZero := true, parentEqTip := false }

private def sampleEscalatedCap : Capsule :=
  { hashValid := true, sigValid := true, legacyBridge := false, statePatch := false,
    hasBond := false, bondBits := 0, plane := 3, intent := 1, ts := 100, seq := 1,
    stateOp := 0, parentZero := true, parentEqTip := false }

theorem negative_control_revoked_admitted_in_broken_model :
    sampleCapRevoked.revoked = true ∧
    brokenAdmitNoRevoke sampleLegacyCap sampleCapRevoked 100 false = Status.ok := by
  decide

theorem negative_control_plane_escalated_in_broken_model :
    sampleEscalatedCap.plane > sampleCapUtilNegot.maxPlane ∧
    brokenAdmitNoPlane sampleEscalatedCap sampleCapUtilNegot 100 false = Status.ok := by
  decide

theorem negative_control_legacy_autosends_in_broken_model :
    sampleLegacyCap.legacyBridge = true ∧
    brokenSendNoLegacyGuard sampleLegacyCap sampleCapUtilNegot 100 false false = Status.ok := by
  decide

theorem negative_control_replay_succeeds_in_broken_model :
    let st1 := (brokenReplayNoSeq sampleLegacyCap sampleCapUtilNegot ⟨0, 0, 0⟩).2
    (brokenReplayNoSeq sampleLegacyCap sampleCapUtilNegot st1).1 = Status.ok := by
  decide

/-- Deterministic Tier-0 legacy classifier modeled after `src/bridge/classify.om`. -/
def classifyLegacy (inj authFail knownHuman isUtility isBulk isDecision authPass : Bool) : Nat × Bool :=
  if inj then (4, false)
  else if authFail then (4, false)
  else if knownHuman then
    if isDecision then (1, true) else (2, false)
  else if isUtility then (0, false)
  else if isBulk then (4, false)
  else if authPass && isDecision then (1, true)
  else (4, false)

theorem injection_always_quarantined_no_draft
    (authFail knownHuman isUtility isBulk isDecision authPass : Bool) :
    classifyLegacy true authFail knownHuman isUtility isBulk isDecision authPass = (4, false) := by
  rfl

theorem auth_fail_never_reaches_salon_or_draft
    (inj knownHuman isUtility isBulk isDecision authPass : Bool) :
    (classifyLegacy inj true knownHuman isUtility isBulk isDecision authPass).1 = 4 ∧
    (classifyLegacy inj true knownHuman isUtility isBulk isDecision authPass).2 = false := by
  cases inj <;> simp [classifyLegacy]

/-- Broken Model 5: forgets the prompt-injection guard before known-human routing. -/
def brokenClassifyNoInjGuard (knownHuman isDecision : Bool) : Nat × Bool :=
  if knownHuman then (if isDecision then (1, true) else (2, false)) else (4, false)

theorem negative_control_injection_stages_draft_in_broken_model :
    brokenClassifyNoInjGuard true true = (1, true) := by
  decide

/-! ## Axiom Audit -/

#print axioms revoked_cap_always_rejected
#print axioms expired_cap_always_rejected
#print axioms plane_ceiling_never_exceeded
#print axioms intent_must_be_permitted
#print axioms replay_rejected_after_commit
#print axioms rate_limit_preserved
#print axioms legacy_bridge_never_auto_sends
#print axioms damaged_emergency_never_triggers
#print axioms state_dag_root_requires_propose_and_zero_parent
#print axioms negative_control_revoked_admitted_in_broken_model
#print axioms negative_control_plane_escalated_in_broken_model
#print axioms negative_control_legacy_autosends_in_broken_model
#print axioms negative_control_replay_succeeds_in_broken_model
#print axioms injection_always_quarantined_no_draft
#print axioms auth_fail_never_reaches_salon_or_draft
#print axioms negative_control_injection_stages_draft_in_broken_model

end OmegaPost
