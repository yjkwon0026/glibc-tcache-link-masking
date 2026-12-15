(* Absolute value of disclosing a finite secret. Weights share a denominator.
   No assumption on the correlation between the secret and other variables. *)
From Coq Require Import List Arith Lia.
Require Import Security.
Import ListNotations.

Lemma peak_gap {S} (xs : list S) (f mass : S -> nat) x :
  (forall s, In s xs -> f s <= mass s) ->
  In x xs -> total xs f + mass x <= total xs mass + f x.
Proof.
  induction xs as [|s xs IH]; simpl; [tauto | ].
  intros H I.
  assert (L : forall y, In y xs -> f y <= mass y) by (intros; apply H; auto).
  destruct I as [<-|I].
  - pose proof (total_le xs f mass L). lia.
  - specialize (IH L I). specialize (H s (or_introl eq_refl)). lia.
Qed.

Theorem additive_disclosure {A S} (actions : list A) (xs : list S)
    (g : A -> S -> nat) (mass : S -> nat) :
  (forall a s, In a actions -> In s xs -> g a s <= mass s) ->
  revealed actions xs g + best xs mass <= blind actions xs g + total xs mass.
Proof.
  intros G. destruct xs as [|s tail]; [unfold revealed; simpl; lia | ].
  set (xs := s :: tail).
  destruct (best_attained xs mass ltac:(discriminate)) as [x [Hx E]].
  set (v := fun y => best actions (fun a => g a y)).
  assert (L : forall y, In y xs -> v y <= mass y).
  { intros y Hy. apply best_le. intros. now apply G. }
  assert (B : v x <= blind actions xs g).
  { apply best_le. intros a Ha. eapply Nat.le_trans.
    - exact (member_total xs (g a) x Hx).
    - exact (member_best actions (fun b => total xs (g b)) a Ha). }
  change (total xs v + best xs mass <= blind actions xs g + total xs mass).
  pose proof (peak_gap xs v mass x L Hx). lia.
Qed.

Section Extremes.
  Context {S : Type} (eqS : forall a b : S, {a = b} + {a <> b}) (mass : S -> nat).
  Definition diagonal (a s : S) := if eqS a s then mass s else 0.

  Lemma diagonal_sum a xs :
    NoDup xs -> total xs (diagonal a) = if in_dec eqS a xs then mass a else 0.
  Proof.
    induction xs as [|s tail IH]; intro H.
    - destruct (in_dec eqS a []); [contradiction|reflexivity].
    - inversion H as [|? ? Fresh D]; subst.
      change (diagonal a s + total tail (diagonal a) =
              if in_dec eqS a (s :: tail) then mass a else 0).
      rewrite (IH D). unfold diagonal.
      destruct (in_dec eqS a (s :: tail)) as [I|I];
        destruct (eqS a s); destruct (in_dec eqS a tail); subst;
        simpl in *; try lia; intuition congruence.
  Qed.

  Lemma diagonal_best xs s :
    In s xs -> best xs (fun a => diagonal a s) = mass s.
  Proof.
    intro H. apply Nat.le_antisymm.
    - apply best_le. intros. unfold diagonal. destruct (eqS _ _); lia.
    - pose proof (member_best xs (fun a => diagonal a s) s H) as L.
      unfold diagonal in *. destruct (eqS s s); [exact L|contradiction].
  Qed.

  Lemma diagonal_total xs :
    total xs (fun s => best xs (fun a => diagonal a s)) = total xs mass.
  Proof.
    apply Nat.le_antisymm; apply total_le; intros s H;
      rewrite (diagonal_best xs s H); auto.
  Qed.

  Theorem sharp_guess xs :
    NoDup xs ->
    blind xs xs diagonal = best xs mass /\ revealed xs xs diagonal = total xs mass.
  Proof.
    intro D. split; [|apply diagonal_total].
    assert (E : forall a, In a xs -> total xs (diagonal a) = mass a).
    { intros a Ha. rewrite diagonal_sum by assumption.
      destruct (in_dec eqS a xs); [reflexivity | contradiction]. }
    unfold blind. apply Nat.le_antisymm.
    - apply best_le. intros a Ha. rewrite E by assumption. now apply member_best.
    - apply best_le. intros a Ha. rewrite <- (E a Ha).
      exact (member_best xs (fun b => total xs (diagonal b)) a Ha).
  Qed.

  Theorem common_endpoint xs :
    blind [tt] xs (fun _ => mass) = total xs mass /\
    revealed [tt] xs (fun _ => mass) = total xs mass.
  Proof.
    assert (E : blind [tt] xs (fun _ => mass) = total xs mass).
    { unfold blind. simpl. now rewrite Nat.max_0_r. }
    split; [exact E|]. rewrite <- E. symmetry.
    apply (same_decision _ _ _ tt); simpl; auto.
  Qed.

  (* Rows are complete observations. Each column has the same mass in
     the single constant row and in the fully revealing diagonal table. *)
  Theorem marginal_endpoints xs :
    NoDup xs ->
    (forall s, In s xs ->
       total [tt] (fun _ => mass s) = mass s /\
       total xs (fun o => diagonal o s) = mass s) /\
    total [tt] (fun _ => best xs mass) = best xs mass /\
    total xs (fun o => best xs (diagonal o)) = total xs mass.
  Proof.
    intro D.
    assert (sym : forall a s, diagonal a s = diagonal s a).
    { intros. unfold diagonal. destruct (eqS a s), (eqS s a); congruence. }
    split.
    - intros s H. split; [simpl; lia | ].
      replace (mass s) with (total xs (diagonal s)).
      + apply Nat.le_antisymm; apply total_le; intros x _; now rewrite sym.
      + rewrite diagonal_sum by assumption.
        destruct (in_dec eqS s xs); [reflexivity | contradiction].
    - split; [simpl; lia | ]. rewrite <- diagonal_total.
      apply Nat.le_antisymm; apply total_le; intros o _;
        apply best_le; intros a Ha.
      + rewrite sym. exact (member_best xs (fun b => diagonal b o) a Ha).
      + rewrite sym. exact (member_best xs (diagonal o) a Ha).
  Qed.
End Extremes.

Print Assumptions additive_disclosure.
Print Assumptions sharp_guess.
Print Assumptions common_endpoint.
Print Assumptions marginal_endpoints.
