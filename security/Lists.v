(* Sequential link semantics. The list of words is ordered by traversal.
   Node denotes a chunk identity, abstracting header vs payload offsets.
   Assume distinct live nodes, correct ownership, room to push and no count
   overflow when interpreting these mathematical states as allocator states.
   No heap aliasing, CAS interleavings or pointer arithmetic is modeled. *)
From Coq Require Import List Arith.
Import ListNotations.

Section Chains.
Context {Node Word : Type} (zero : Word).
Variable te : Node -> Node -> Word.
Variable td : Node -> Word -> option Node.
Hypothesis t_roundtrip : forall x y, td x (te x y) = Some y.

Record Cache := T { count : nat; th : option Node; tw : list Word }.

(* z stands for the final word. Canonical states use zero. *)
Fixpoint twords (z : Word) (xs : list Node) : list Word :=
  match xs with
  | [] => []
  | x :: rest =>
      (match rest with [] => z | y :: _ => te x y end) :: twords z rest
  end.

Definition cache z xs := T (length xs) (hd_error xs) (twords z xs).

Definition tpush x c :=
  let w := match count c, th c with
           | S _, Some y => te x y
           | _, _ => zero
           end in
  T (S (count c)) (Some x) (w :: tw c).

Definition tpop c :=
  match th c, tw c with
  | Some x, w :: ws =>
      let h := match count c with S (S _) => td x w | _ => None end in
      T (pred (count c)) h ws
  | _, _ => c
  end.

(* Each recursive call receives the suffix length, including its head.
   Reconnect only the immediate predecessor. All earlier words stay intact. *)
Fixpoint remove_at (i : nat) (c : Cache) : Cache :=
  match i with
  | 0 => tpop c
  | S j =>
      match th c, tw c with
      | Some x, w :: _ =>
          let r := remove_at j (tpop c) in
          let w' := match j with
                    | 0 => match count c, th r with
                           | 2, _ => zero
                           | _, Some y => te x y
                           | _, None => zero
                           end
                    | S _ => w
                    end in
          T (pred (count c)) (Some x) (w' :: tw r)
      | _, _ => c
      end
  end.

Definition Ref := (Node * bool)%type.
Variable fe : Node -> Ref -> Word.
Variable fd : Node -> Word -> option Ref.
Hypothesis f_roundtrip : forall x p, fd x (fe x p) = Some p.

Record Fast := F { fh : option Ref; fw : list Word }.

Definition incoming (xs : list Node) : option Ref :=
  match xs with
  | [] => None
  | [x] => Some (x, true)
  | x :: _ :: _ => Some (x, false)
  end.

Fixpoint fwords (z : Word) (xs : list Node) : list Word :=
  match xs with
  | [] => []
  | x :: rest =>
      (match incoming rest with None => z | Some p => fe x p end)
        :: fwords z rest
  end.

Definition fast z xs := F (incoming xs) (fwords z xs).

Definition fpush x f :=
  match fh f with
  | None => F (Some (x, true)) (zero :: fw f)
  | Some p => F (Some (x, false)) (fe x p :: fw f)
  end.

Definition fpop f :=
  match fh f, fw f with
  | Some (x, last), w :: ws =>
      F (if last then None else fd x w) ws
  | _, _ => f
  end.

Fixpoint refill (n : nat) (f : Fast) (c : Cache) : Fast * Cache :=
  match n, fh f with
  | S k, Some (x, _) => refill k (fpop f) (tpush x c)
  | _, _ => (f, c)
  end.

Theorem cache_push x xs : tpush x (cache zero xs) = cache zero (x :: xs).
Proof.
  destruct xs; reflexivity.
Qed.

Theorem cache_push_nonempty x y xs z :
  tpush x (cache z (y :: xs)) = cache z (x :: y :: xs).
Proof. reflexivity. Qed.

Theorem cache_pop x xs z : tpop (cache z (x :: xs)) = cache z xs.
Proof.
  destruct xs; [reflexivity|].
  unfold cache, tpop. simpl. rewrite t_roundtrip. reflexivity.
Qed.

Theorem cache_remove_nonfinal pre x y post z :
  remove_at (length pre) (cache z (pre ++ x :: y :: post)) =
  cache z (pre ++ y :: post).
Proof.
  induction pre as [|a pre IH].
  - apply cache_pop.
  - cbn [length app remove_at].
    rewrite cache_pop, IH.
    unfold cache. cbn [th tw count hd_error twords length Nat.pred].
    repeat rewrite length_app. simpl length. rewrite Nat.add_succ_r.
    destruct pre; reflexivity.
Qed.

Theorem cache_remove_last pre x z :
  remove_at (length pre) (cache z (pre ++ [x])) = cache zero pre.
Proof.
  induction pre as [|a pre IH].
  - reflexivity.
  - cbn [length app remove_at].
    rewrite cache_pop, IH.
    unfold cache. cbn [th tw count hd_error twords length Nat.pred].
    rewrite length_app. simpl length. rewrite Nat.add_1_r.
    destruct pre; reflexivity.
Qed.

Theorem cache_remove pre x post :
  remove_at (length pre) (cache zero (pre ++ x :: post)) =
  cache zero (pre ++ post).
Proof.
  destruct post as [|y post].
  - rewrite app_nil_r. apply cache_remove_last.
  - apply cache_remove_nonfinal.
Qed.

Theorem fast_push x xs : fpush x (fast zero xs) = fast zero (x :: xs).
Proof.
  destruct xs as [|a [|b xs]]; reflexivity.
Qed.

Theorem fast_push_nonempty x y xs z :
  fpush x (fast z (y :: xs)) = fast z (x :: y :: xs).
Proof. destruct xs; reflexivity. Qed.

Theorem fast_pop x xs z : fpop (fast z (x :: xs)) = fast z xs.
Proof.
  destruct xs as [|a [|b xs]]; [reflexivity| |];
    unfold fast, fpop; simpl; rewrite f_roundtrip; reflexivity.
Qed.

(* A refill starts a new tcache tail exactly when it inserts into an empty
   bin. The old fastbin terminal word never becomes a tcache link. *)
Theorem refill_prefix_any pre post xs z w :
  refill (length pre) (fast z (pre ++ post)) (cache w xs) =
  (fast z post, cache (match xs with [] => zero | _ => w end) (rev pre ++ xs)).
Proof.
  revert xs w. induction pre as [|a pre IH]; intros xs w.
  - destruct xs; reflexivity.
  - assert (push : tpush a (cache w xs) =
                   cache (match xs with [] => zero | _ => w end) (a :: xs)).
    { destruct xs; reflexivity. }
    cbn [length app refill rev].
    destruct (pre ++ post) as [|b ys]; cbn [fast fh incoming];
      rewrite fast_pop, push, IH, <- app_assoc; reflexivity.
Qed.

Theorem refill_prefix pre post xs z :
  refill (length pre) (fast z (pre ++ post)) (cache zero xs) =
  (fast z post, cache zero (rev pre ++ xs)).
Proof.
  rewrite refill_prefix_any. destruct xs; reflexivity.
Qed.
End Chains.

Print Assumptions cache_push.
Print Assumptions cache_pop.
Print Assumptions cache_remove.
Print Assumptions cache_remove_last.
Print Assumptions fast_push.
Print Assumptions fast_pop.
Print Assumptions refill_prefix.
Print Assumptions cache_push_nonempty.
Print Assumptions fast_push_nonempty.
Print Assumptions cache_remove_nonfinal.
Print Assumptions refill_prefix_any.
