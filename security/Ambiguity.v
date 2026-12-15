(* The public transcript and all side information are already fixed.
   Positive weights identify the possible targets in this record. *)
From Coq Require Import List Arith Lia.
Require Import Security.
Import ListNotations.

Definition ambiguous {A} (xs : list A) (p : A -> nat) :=
  exists x y, In x xs /\ In y xs /\ x <> y /\ 0 < p x /\ 0 < p y.

Example skewed n : 0 < n ->
  ambiguous [false; true] (fun b => if b then n else 1) /\
  best [false; true] (fun b => if b then n else 1) = n /\
  total [false; true] (fun b => if b then n else 1) = n + 1.
Proof. intro H. split.
- exists false, true. simpl. intuition (try discriminate; lia).
- simpl. destruct n; simpl; lia.
Qed.

Theorem ambiguity_iff {A} (xs : list A) (p : A -> nat) :
  NoDup xs -> (ambiguous xs p <-> best xs p < total xs p).
Proof.
  intro D. induction D as [|x xs Fresh D IH].
  - split; [intros [a [b [H _]]]; inversion H | simpl; lia].
  - assert (B : best xs p <= total xs p).
    { apply best_le. intros. now apply member_total. }
    cbn [total best]. split.
    + intros [a [b [[<-|Ha] [[<-|Hb] [N [Pa Pb]]]]]]; try contradiction.
      * pose proof (member_total xs p b Hb). lia.
      * pose proof (member_total xs p a Ha). lia.
      * assert (ambiguous xs p) by (exists a, b; auto).
        apply IH in H. lia.
    + intro H. destruct (lt_dec (best xs p) (total xs p)) as [L|L].
      * apply IH in L as [a [b [Ha [Hb R]]]]. exists a,b. simpl; auto.
      * assert (Pos : 0 < total xs p) by lia.
        assert (Ne : xs <> []) by (intro E; rewrite E in Pos; inversion Pos).
        destruct (best_attained xs p Ne) as [a [Ha E]].
        exists x,a. split; [now left|]. split; [now right|].
        split; [intro Eq; subst; contradiction|lia].
Qed.

Print Assumptions ambiguity_iff.
Print Assumptions skewed.
