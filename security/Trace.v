(* Sequential refinement to two ordinary lists. Events describe one legal
   bin-level schedule. The returned trace contains selected node identities,
   not their payloads, elapsed time or any memory-access trace. *)
From Coq Require Import List.
Require Import Lists.
Import ListNotations.

Section Traces.
Context {Node Word : Type} (zero : Word).
Variable te : Node -> Node -> Word.
Variable td : Node -> Word -> option Node.
Variable fe : Node -> @Ref Node -> Word.
Variable fd : Node -> Word -> option (@Ref Node).
Hypothesis tr : forall x y, td x (te x y) = Some y.
Hypothesis fr : forall x p, fd x (fe x p) = Some p.

Inductive Event :=
| PushT (x : Node) | TakeT (i : nat)
| PushF (x : Node) | TakeF | Move (k : nat)
| TailT (z : Word) | TailF (z : Word).

(* Independent specification. Tail events are silent on logical lists.
   Invalid selections have no derivation. A move must fit in its source. *)
Inductive Spec : list Node -> list Node -> list Event -> list (option Node) -> Prop :=
| Done t f : Spec t f [] []
| PutT t f x ops out :
    Spec (x :: t) f ops out -> Spec t f (PushT x :: ops) out
| GetT pre x post f ops out :
    Spec (pre ++ post) f ops out ->
    Spec (pre ++ x :: post) f (TakeT (length pre) :: ops) (Some x :: out)
| PutF t f x ops out :
    Spec t (x :: f) ops out -> Spec t f (PushF x :: ops) out
| GetF t f x ops out :
    Spec t f ops out -> Spec t (x :: f) (TakeF :: ops) (Some x :: out)
| Transfer t pre post ops out :
    Spec (rev pre ++ t) post ops out ->
    Spec t (pre ++ post) (Move (length pre) :: ops) out
| ChangeT t f z ops out :
    Spec t f ops out -> Spec t f (TailT z :: ops) out
| ChangeF t f z ops out :
    Spec t f ops out -> Spec t f (TailF z :: ops) out.

Fixpoint last_word (z : Word) (ws : list Word) :=
  match ws with
  | [] => []
  | w :: tail => match tail with [] => [z] | _ => w :: last_word z tail end
  end.

Definition write_t z (c : @Cache Node Word) :=
  T (count c) (th c) (last_word z (tw c)).
Definition write_f z (f : @Fast Node Word) :=
  F (fh f) (last_word z (fw f)).

Lemma write_t_spec xs z w : write_t z (cache te w xs) = cache te z xs.
Proof.
  unfold write_t, cache. simpl. f_equal.
  induction xs as [|x xs IH]; [reflexivity|].
  destruct xs; [reflexivity|]. simpl in IH |- *. now rewrite IH.
Qed.

Lemma write_f_spec xs z w : write_f z (fast fe w xs) = fast fe z xs.
Proof.
  unfold write_f, fast. simpl. f_equal.
  induction xs as [|x xs IH]; [reflexivity|].
  destruct xs; [reflexivity|]. simpl in IH |- *. rewrite IH. destruct xs; reflexivity.
Qed.

Fixpoint select_t i (c : @Cache Node Word) :=
  match i with 0 => th c | S j => select_t j (tpop td c) end.

Lemma select_t_spec pre x post z :
  select_t (length pre) (cache te z (pre ++ x :: post)) = Some x.
Proof.
  induction pre; [reflexivity|].
  cbn [length app select_t]. now rewrite (cache_pop te td tr).
Qed.

Fixpoint run (writes : bool) (ops : list Event) (c : @Cache Node Word)
             (f : @Fast Node Word) : list (option Node) :=
  match ops with
  | [] => []
  | op :: rest =>
    match op with
    | PushT x => run writes rest (tpush zero te x c) f
    | TakeT i => select_t i c :: run writes rest (remove_at zero te td i c) f
    | PushF x => run writes rest c (fpush zero fe x f)
    | TakeF => option_map fst (fh f) :: run writes rest c (fpop fd f)
    | Move k => let '(f', c') := refill zero te fd k f c in run writes rest c' f'
    | TailT z => run writes rest (if writes then write_t z c else c) f
    | TailF z => run writes rest c (if writes then write_f z f else f)
    end
  end.

Theorem refines t f ops out (spec : Spec t f ops out) :
  forall b z w, run b ops (cache te z t) (fast fe w f) = out.
Proof.
  induction spec; intros b u v; cbn [run].
  - reflexivity.
  - destruct t as [|y ys].
    + change (run b ops (cache te zero [x]) (fast fe v f) = out). apply IHspec.
    + rewrite cache_push_nonempty. apply IHspec.
  - rewrite select_t_spec. f_equal. destruct post as [|y ys].
    + rewrite (cache_remove_last zero te td tr). rewrite app_nil_r in IHspec. apply IHspec.
    + rewrite (cache_remove_nonfinal zero te td tr). apply IHspec.
  - destruct f as [|y ys].
    + change (run b ops (cache te u t) (fast fe zero [x]) = out). apply IHspec.
    + rewrite fast_push_nonempty. apply IHspec.
  - rewrite (fast_pop fe fd fr), IHspec. destruct f; reflexivity.
  - rewrite (refill_prefix_any zero te fe fd fr). apply IHspec.
  - destruct b; [rewrite write_t_spec | ]; apply IHspec.
  - destruct b; [rewrite write_f_spec | ]; apply IHspec.
Qed.

Theorem terminal_only t f ops out (spec : Spec t f ops out) z w :
  run true ops (cache te z t) (fast fe w f) =
  run false ops (cache te zero t) (fast fe zero f).
Proof. rewrite !(refines t f ops out spec). reflexivity. Qed.
End Traces.

Print Assumptions refines.
Print Assumptions terminal_only.
