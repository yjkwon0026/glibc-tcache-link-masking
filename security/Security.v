(* Finite distributions as natural weights with a common denominator.
   A world may occur with multiplicity. No uniformity or independence. *)
From Coq Require Import List Arith Lia.
Import ListNotations.

(* ws is one prior observation class. Read one known terminal word. *)
Definition retain {W : Type} (read : W -> nat) (ws : list W) :=
  filter (fun w => read w =? 0) ws.

Theorem no_new_information {W} (read : W -> nat) ws :
  (forall w, In w ws -> read w = 0) -> retain read ws = ws.
Proof.
  unfold retain. induction ws as [|w ws IH]; intros H; simpl; auto.
  rewrite (H w (or_introl eq_refl)), IH; auto.
  intros. apply H. now right.
Qed.

Theorem repeated_read {W} (reads : list (W -> nat)) ws :
  (forall r w, In r reads -> In w ws -> r w = 0) ->
  fold_left (fun worlds r => retain r worlds) reads ws = ws.
Proof.
  induction reads as [|r rs IH]; intros H; simpl; auto.
  rewrite no_new_information.
  - apply IH. intros. apply H; auto. now right.
  - intros. apply H; auto. now left.
Qed.

Fixpoint total {T} (xs : list T) (f : T -> nat) : nat :=
  match xs with
  | [] => 0
  | x :: tail => f x + total tail f
  end.

Fixpoint best {T} (xs : list T) (f : T -> nat) : nat :=
  match xs with
  | [] => 0
  | x :: tail => Nat.max (f x) (best tail f)
  end.

Lemma member_best {T} xs (f : T -> nat) x :
  In x xs -> f x <= best xs f.
Proof.
  induction xs; simpl; [tauto | ]. intros [<- | H].
  - apply Nat.le_max_l.
  - eapply Nat.le_trans; [apply IHxs, H | apply Nat.le_max_r].
Qed.

Lemma best_le {T} xs (f : T -> nat) n :
  (forall x, In x xs -> f x <= n) -> best xs f <= n.
Proof.
  induction xs; simpl; intro H; [lia | ].
  apply Nat.max_lub; [apply H | apply IHxs; intros; apply H]; auto.
Qed.

Lemma total_le {T} xs (f g : T -> nat) :
  (forall x, In x xs -> f x <= g x) -> total xs f <= total xs g.
Proof.
  induction xs; simpl; intro H; [lia | ].
  apply Nat.add_le_mono; [apply H | apply IHxs; intros; apply H]; auto.
Qed.

Lemma member_total {T} xs (f : T -> nat) x :
  In x xs -> f x <= total xs f.
Proof.
  induction xs; simpl; [tauto | ]. intros [<- | H]; [lia | ].
  specialize (IHxs H). lia.
Qed.

Lemma total_cap {T} xs (f : T -> nat) n :
  (forall x, In x xs -> f x <= n) -> total xs f <= length xs * n.
Proof.
  induction xs as [|x xs IH]; simpl; intro H; [lia | ].
  apply Nat.add_le_mono; [apply H | apply IH; intros; apply H]; auto.
Qed.

Lemma best_attained {T} xs (f : T -> nat) :
  xs <> [] -> exists x, In x xs /\ f x = best xs f.
Proof.
  induction xs as [|x xs IH]; [contradiction | ]. intro H.
  destruct (le_dec (best xs f) (f x)) as [L|G].
  - exists x. split; [now left | ]. simpl. now rewrite Nat.max_l.
  - assert (xs <> []) by (intro E; subst; simpl in G; lia).
    destruct (IH H0) as [y [Hy E]]. exists y.
    split; [now right | ]. simpl. rewrite Nat.max_r; lia.
Qed.

Lemma equal_total {T} xs (f g : T -> nat) :
  (forall x, In x xs -> f x <= g x) ->
  total xs f = total xs g -> forall x, In x xs -> f x = g x.
Proof.
  induction xs as [|a xs IH]; simpl; [tauto | ].
  intros L E x H. pose proof (L a (or_introl eq_refl)).
  assert (R : forall y, In y xs -> f y <= g y) by (intros; apply L; auto).
  pose proof (total_le xs f g R).
  destruct H as [<-|H]; [lia | apply IH; auto; lia].
Qed.

(* For each fixed public record, gain a s is the joint success mass
   of decision a and hidden value s, not a probability conditional on s. *)
Section Decision.
  Context {A S : Type} (actions : list A) (shifts : list S) (gain : A -> S -> nat).

  Definition blind := best actions (fun a => total shifts (gain a)).
  Definition revealed := total shifts (fun s => best actions (fun a => gain a s)).

  Theorem disclosure : blind <= revealed /\ revealed <= length shifts * blind.
  Proof.
    split.
    - apply best_le. intros a Ha. apply total_le. intros.
      exact (member_best actions (fun b => gain b x) a Ha).
    - apply total_cap. intros s Hs. apply best_le. intros a Ha.
      eapply Nat.le_trans; [apply (member_total shifts (gain a) s Hs) | ].
      exact (member_best actions (fun b => total shifts (gain b)) a Ha).
  Qed.

  Theorem shift16 : length shifts <= 16 -> blind <= revealed /\ revealed <= 16 * blind.
  Proof.
    intro H. destruct disclosure as [L R]. split; [exact L | ].
    eapply Nat.le_trans; [exact R | ]. apply Nat.mul_le_mono_r, H.
  Qed.

  (* A common optimizer means that disclosing S has exactly zero benefit. *)
  Theorem same_decision a :
    In a actions ->
    (forall s b, In s shifts -> In b actions -> gain b s <= gain a s) ->
    blind = revealed.
  Proof.
    intros Ha H. apply Nat.le_antisymm; [exact (proj1 disclosure) | ].
    apply Nat.le_trans with (total shifts (gain a)).
    - apply total_le. intros. apply best_le. intros. now apply H.
    - exact (member_best actions (fun b => total shifts (gain b)) a Ha).
  Qed.

  Theorem no_gain_iff (nonempty : actions <> []) :
    blind = revealed <->
    exists a, In a actions /\
      forall s b, In s shifts -> In b actions -> gain b s <= gain a s.
  Proof.
    split.
    - intro E.
      destruct (best_attained actions (fun a => total shifts (gain a)) nonempty)
        as [a [Ha H]]. exists a. split; [exact Ha | ].
      assert (P : forall s, In s shifts ->
        gain a s <= best actions (fun b => gain b s)).
      { intros s _. exact (member_best actions (fun b => gain b s) a Ha). }
      intros s b Hs Hb. rewrite (equal_total shifts (gain a)
        (fun r => best actions (fun c => gain c r)) P (eq_trans H E) s Hs).
      exact (member_best actions (fun c => gain c s) b Hb).
    - intros [a [Ha H]]. exact (same_decision a Ha H).
  Qed.

  Theorem mass_cap (mass : S -> nat) :
    (forall a s, In a actions -> In s shifts -> gain a s <= mass s) ->
    revealed <= total shifts mass.
  Proof.
    intro H. apply total_le. intros. apply best_le. intros. now apply H.
  Qed.

  (* Conditional on a separately established overlap bound k. *)
  Definition active a := filter (fun s => negb (gain a s =? 0)) shifts.

  Lemma active_total a : total shifts (gain a) = total (active a) (gain a).
  Proof.
    unfold active. induction shifts as [|s ss IH]; simpl; auto.
    destruct (gain a s =? 0) eqn:E; simpl.
    - apply Nat.eqb_eq in E. now rewrite E.
    - now rewrite IH.
  Qed.

  Theorem one_shot_bound (mass : S -> nat) k m :
    (forall a s, In a actions -> In s shifts -> gain a s <= mass s) ->
    (forall s, In s shifts -> mass s <= m) ->
    (forall a, In a actions -> length (active a) <= k) ->
    blind <= k * m.
  Proof.
    intros G M K. apply best_le. intros a Ha. rewrite active_total.
    apply Nat.le_trans with (length (active a) * m).
    - apply total_cap. intros s Hs. apply filter_In in Hs as [Hs _].
      exact (Nat.le_trans _ _ _ (G a s Ha Hs) (M s Hs)).
    - apply Nat.mul_le_mono_r, K, Ha.
  Qed.
End Decision.

Theorem shift_guess_floor {S} (shifts : list S) (mass : S -> nat) :
  length shifts <= 16 -> total shifts mass <= 16 * best shifts mass.
Proof.
  intro H. apply Nat.le_trans with (length shifts * best shifts mass).
  - apply total_cap. intros. now apply member_best.
  - apply Nat.mul_le_mono_r, H.
Qed.

(* Sum over public records before normalizing by the common denominator. *)
Theorem average_bound {O} (obs : list O) (v w : O -> nat) d :
  (forall o, In o obs -> v o <= w o /\ w o <= d * v o) ->
  total obs v <= total obs w /\ total obs w <= d * total obs v.
Proof.
  induction obs as [|o os IH]; simpl; intro H; [lia | ].
  specialize (IH (fun x Hx => H x (or_intror Hx))).
  specialize (H o (or_introl eq_refl)). rewrite Nat.mul_add_distr_l. lia.
Qed.

Print Assumptions no_new_information.
Print Assumptions repeated_read.
Print Assumptions disclosure.
Print Assumptions shift16.
Print Assumptions same_decision.
Print Assumptions no_gain_iff.
Print Assumptions mass_cap.
Print Assumptions one_shot_bound.
Print Assumptions shift_guess_floor.
Print Assumptions average_bound.
