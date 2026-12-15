(* Conditional decision theory for a single complete record. All weights
   share one denominator. These hypotheses are not allocator invariants. *)
From Coq Require Import List Arith Lia.
Require Import Security Ambiguity Sharp.
Import ListNotations.

Lemma constant_total {S} (shifts : list S) (mass : S -> nat) unit_mass :
  (forall s, In s shifts -> mass s = unit_mass) ->
  total shifts mass = length shifts * unit_mass.
Proof.
  induction shifts as [|x xs IH]; simpl; intro H; [reflexivity|].
  rewrite (H x (or_introl eq_refl)), IH; auto.
Qed.

(* After removing any largest weight, at least the smaller of two
   distinct members' weights remains. Ties are allowed. *)
Lemma best_plus_pair {T} (xs : list T) (f : T -> nat) (x y : T) :
  In x xs -> In y xs -> x <> y ->
  best xs f + Nat.min (f x) (f y) <= total xs f.
Proof.
  induction xs as [|z zs IH]; [simpl; tauto|].
  assert (B : best zs f <= total zs f).
  { apply best_le. intros. now apply member_total. }
  cbn [In best total]. intros [<-|Hx] [<-|Hy] N.
  - contradiction.
  - pose proof (member_total zs f y Hy). lia.
  - pose proof (member_total zs f x Hx). lia.
  - specialize (IH Hx Hy N). lia.
Qed.

Section Decision.
Context {A S : Type} (actions : list A) (shifts : list S)
        (gain : A -> S -> nat).
Definition optimum s := best actions (fun a => gain a s).
Definition exclusive :=
  forall a, In a actions -> length (active shifts gain a) <= 1.

Theorem exclusive_optimum :
  exclusive -> blind actions shifts gain = best shifts optimum.
Proof.
  intro X. apply Nat.le_antisymm.
  - apply best_le. intros a Ha. rewrite active_total.
    specialize (X a Ha).
    assert (I : incl (active shifts gain a) shifts).
    { intros s H. apply filter_In in H. exact (proj1 H). }
    destruct (active shifts gain a) as [|s [|r tail]]; simpl in *; try lia.
    rewrite Nat.add_0_r. eapply Nat.le_trans.
    + exact (member_best actions (fun b => gain b s) a Ha).
    + apply (member_best shifts optimum s). apply I. now left.
  - apply best_le. intros s Hs. apply best_le. intros a Ha.
    eapply Nat.le_trans; [exact (member_total shifts (gain a) s Hs)|].
    exact (member_best actions (fun b => total shifts (gain b)) a Ha).
Qed.

Theorem strict_gain :
  NoDup shifts -> exclusive ->
  (blind actions shifts gain < revealed actions shifts gain <->
   ambiguous shifts optimum).
Proof.
  intros D X. rewrite (exclusive_optimum X).
  symmetry. apply ambiguity_iff, D.
Qed.

Theorem two_shift_gap (s t : S) :
  exclusive -> In s shifts -> In t shifts -> s <> t ->
  blind actions shifts gain + Nat.min (optimum s) (optimum t)
    <= revealed actions shifts gain.
Proof.
  intro X. rewrite (exclusive_optimum X). apply best_plus_pair.
Qed.

Theorem uniform_sixteen (mass : S -> nat) unit_mass :
  length shifts = 16 ->
  (forall s, In s shifts -> mass s = unit_mass) ->
  (forall a s, In a actions -> In s shifts -> gain a s <= mass s) ->
  exclusive ->
  16 * blind actions shifts gain <= total shifts mass.
Proof.
  intros L U G X. rewrite (constant_total shifts mass unit_mass U), L.
  apply Nat.mul_le_mono_l.
  rewrite (exclusive_optimum X). apply best_le. intros s Hs.
  apply best_le. intros a Ha. rewrite <- (U s Hs). apply G; assumption.
Qed.

Theorem perfect_disclosure (mass : S -> nat) :
  (forall a s, In a actions -> In s shifts -> gain a s <= mass s) ->
  exclusive -> revealed actions shifts gain = total shifts mass ->
  blind actions shifts gain = best shifts mass.
Proof.
  intros G X E. rewrite (exclusive_optimum X).
  assert (L : forall s, In s shifts -> optimum s <= mass s).
  { intros s Hs. apply best_le. intros. apply G; assumption. }
  pose proof (equal_total shifts optimum mass L E) as P.
  apply Nat.le_antisymm; apply best_le; intros s Hs.
  - rewrite P by assumption. now apply member_best.
  - rewrite <- (P s Hs). now apply member_best.
Qed.
End Decision.

Print Assumptions exclusive_optimum.
Print Assumptions strict_gain.
Print Assumptions two_shift_gap.
Print Assumptions uniform_sixteen.
Print Assumptions perfect_disclosure.

(* Here gain uses joint weights including the record. Only the selected
   record needs exclusivity. Disclosure can only help at every other one. *)
Theorem record_gap {O A S} (records : list O) (actions : O -> list A)
    (shifts : list S) (gain : O -> A -> S -> nat) (o : O) (s t : S) :
  In o records -> exclusive (actions o) shifts (gain o) ->
  In s shifts -> In t shifts -> s <> t ->
  total records (fun p => blind (actions p) shifts (gain p)) +
    Nat.min (optimum (actions o) (gain o) s) (optimum (actions o) (gain o) t)
  <= total records (fun p => revealed (actions p) shifts (gain p)).
Proof.
  intros Ho X Hs Ht N.
  pose proof (two_shift_gap (actions o) shifts (gain o) s t X Hs Ht N) as G.
  induction records as [|p ps IH]; [contradiction|].
  cbn [total]. destruct Ho as [<-|Ho].
  - assert (R : total ps (fun r => blind (actions r) shifts (gain r)) <=
                total ps (fun r => revealed (actions r) shifts (gain r))).
    { apply total_le. intros r _. apply disclosure. }
    lia.
  - specialize (IH Ho). pose proof (proj1 (disclosure (actions p) shifts (gain p))).
    lia.
Qed.

Print Assumptions record_gap.

(* Matched prior on the stock position mask. A terminal NULL yields a
   constant transcript, whereas a stock terminal reveals the mask itself. *)
Theorem terminal_mask_gain {M} (eqM : forall a b : M, {a = b} + {a <> b})
    (mass : M -> nat) (masks : list M) (D : NoDup masks) :
  (total [tt] (fun _ => best masks mass) <
   total masks (fun m => best masks (diagonal eqM mass m))) <->
  ambiguous masks mass.
Proof.
  destruct (marginal_endpoints eqM mass masks D) as [_ [C R]].
  rewrite C, R. symmetry. now apply ambiguity_iff.
Qed.

Print Assumptions terminal_mask_gain.
