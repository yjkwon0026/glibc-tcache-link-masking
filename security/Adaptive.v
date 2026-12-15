(* Adaptive finite observation channels. Each history may have its own
   outputs and transition law. D clears all transition denominators. *)
From Coq Require Import List Arith Lia NArith.
Require Import Security Lists Concrete.
Import ListNotations.
Open Scope nat_scope.

Section Adaptive.
Context {S Y : Type} (states : list S) (D : nat).

Fixpoint product (ns : list nat) :=
  match ns with [] => 1 | n :: ns' => n * product ns' end.

(* p is the current unnormalized joint mass. At a leaf choose the best
   exact guess. At each split bound the sum of column maxima by L. *)
Inductive Tree : (S -> nat) -> list nat -> nat -> Prop :=
| Leaf p : Tree p [] (best states p)
| Split p (ys : list Y) (c : Y -> S -> nat) (v : Y -> nat) L costs :
    NoDup ys ->
    (forall s, In s states -> total ys (fun y => c y s) = D) ->
    total ys (fun y => best states (c y)) <= L ->
    (forall y, In y ys ->
        Tree (fun s => p s * c y s) costs (v y)) ->
    Tree p (L :: costs) (total ys v).

Lemma scale {T} (xs : list T) f b :
  total xs (fun x => b * f x) = b * total xs f.
Proof. induction xs; simpl; [lia|]. rewrite IHxs, Nat.mul_add_distr_l. reflexivity. Qed.

Theorem adaptive_bounds p costs value :
  Tree p costs value ->
  D ^ length costs * best states p <= value <= product costs * best states p.
Proof.
  intro t. induction t as [p|p ys c v L costs _ Rows Max Sub IH].
  - simpl. lia.
  - cbn [length product Nat.pow]. split.
    + destruct states as [|x xs]; [simpl; lia|].
      destruct (best_attained (x::xs) p ltac:(discriminate)) as [s [Hs E]].
      rewrite <- E. apply Nat.le_trans with
        (total ys (fun y => (D ^ length costs * p s) * c y s)).
      * rewrite scale, (Rows s Hs). nia.
      * apply total_le. intros y Hy. apply Nat.le_trans with
          (D ^ length costs * best (x::xs) (fun z => p z * c y z)).
        -- rewrite <- Nat.mul_assoc. apply Nat.mul_le_mono_l.
           exact (member_best (x::xs) (fun z => p z * c y z) s Hs).
        -- exact (proj1 (IH y Hy)).
    + apply Nat.le_trans with
        (total ys (fun y => (product costs * best states p) * best states (c y))).
      * apply total_le. intros y Hy.
        eapply Nat.le_trans; [exact (proj2 (IH y Hy))|].
        rewrite <- Nat.mul_assoc. apply Nat.mul_le_mono_l.
        apply best_le. intros s Hs. apply Nat.mul_le_mono; apply member_best; exact Hs.
      * rewrite scale. eapply Nat.le_trans; [apply Nat.mul_le_mono_l, Max|].
        replace (L * product costs * best states p) with
          (product costs * best states p * L) by ring. apply Nat.le_refl.
Qed.

Theorem no_extra_guessing p n value :
  Tree p (repeat D n) value -> value = D ^ n * best states p.
Proof.
  intro H. apply adaptive_bounds in H. rewrite repeat_length in H.
  assert (E : product (repeat D n) = D ^ n).
  { clear H. induction n; simpl; [reflexivity|]. rewrite IHn; auto. }
  rewrite E in H. lia.
Qed.
End Adaptive.

(* A known tail carries the same word in every canonical list. The default
   of last on empty lists must not be interpreted as an actual memory read. *)
Lemma cache_last {A B} (te : A -> A -> B) z xs :
  last (twords te z xs) z = z.
Proof.
  induction xs as [|x xs IH]; [reflexivity|].
  destruct xs; [reflexivity|]. exact IH.
Qed.

Lemma fast_last {A B} (fe : A -> @Ref A -> B) z xs :
  last (fwords fe z xs) z = z.
Proof.
  induction xs as [|x xs IH]; [reflexivity|].
  destruct xs; [reflexivity|]. exact IH.
Qed.

Inductive Known :=
| TCache (slot x : N) (xs : list N)
| Fastbin (arena x : N) (xs : list N).

Definition observe (k : Known) :=
  match k with
  | TCache slot x xs =>
      last (twords (tc_encode (shift slot 12)) 0%N (x::xs)) 0%N
  | Fastbin arena x xs =>
      last (fwords (fb_encode (shift arena 26)) 0%N (x::xs)) 0%N
  end.

Theorem known_terminal {W} (reads : list (W -> Known)) (ws : list W) :
  fold_left (fun worlds r => retain (fun w => N.to_nat (observe (r w))) worlds)
            reads ws = ws.
Proof.
  induction reads as [|r rs IH]; [reflexivity|].
  cbn [fold_left]. rewrite no_new_information; [exact IH|].
  intros w _. destruct (r w); unfold observe;
    [rewrite cache_last|rewrite fast_last]; reflexivity.
Qed.

Print Assumptions adaptive_bounds.
Print Assumptions no_extra_guessing.
Print Assumptions known_terminal.
