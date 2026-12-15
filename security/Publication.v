From Coq Require Import List NArith Lia.
Require Import Lists Concrete Atomic.
Open Scope N_scope.

Definition word (h : option (@Ref N)) :=
  match h with None => 0 | Some r => raw r end.

Example empty_distinct : word None <> word (Some (0,true)).
Proof. discriminate. Qed.

Example mark_distinct x : word (Some (x,false)) <> word (Some (x,true)).
Proof. unfold word, raw. cbn [fst snd]. lia. Qed.

Theorem head_equality a b : word a = word b <-> a = b.
Proof.
  split; [|now intros ->].
  destruct a as [[x i]|], b as [[y j]|]; cbn [word].
  - intro E. destruct (normalization x i) as [X [I _]].
    destruct (normalization y j) as [Y [J _]].
    rewrite E in X, I. assert (x = y) by (unfold header in X,Y; lia).
    now replace i with j by congruence; subst.
  - pose proof (normalization x i). lia.
  - pose proof (normalization y j). lia.
  - auto.
Qed.

Definition compare_heads (a b : option (@Ref N)) : {a = b} + {a <> b}.
Proof.
  destruct (N.eq_dec (word a) (word b)) as [E|E].
  - left. now apply head_equality.
  - right. intro H. apply E. now rewrite H.
Defined.

Section Published.
Variable arena : N.
Let fe := fb_encode (shift arena 26).
Let fd := fb_decode (shift arena 26).
Theorem valid_publication xs ops rs ys (plan : Schedule 0 fe xs ops rs ys) :
  replay 0 fe fd compare_heads ops (fast fe 0 xs) = (rs, fast fe 0 ys).
Proof.
  exact (canonical_history 0 fe fd (fb_inverse _) compare_heads xs ops rs ys plan).
Qed.

Theorem marked_snapshots xs ops rs ys (plan : Schedule 0 fe xs ops rs ys) z :
  fst (replay 0 fe fd compare_heads ops (fast fe z xs)) =
  fst (replay 0 fe fd compare_heads (map (erase_terminal 0) ops) (fast fe 0 xs)).
Proof.
  exact (atomic_terminal_only 0 fe fd (fb_inverse _) compare_heads xs ops rs ys plan z).
Qed.
End Published.

Print Assumptions head_equality.
Print Assumptions valid_publication.
Print Assumptions marked_snapshots.
