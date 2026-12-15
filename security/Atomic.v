(* One fastbin, ordered by atomic attempts. Only published state is visible.
   Each attempt carries a newly prepared snapshot. A losing CAS discards
   its private proposal. A detached chain is traversed under sole ownership.
   This model assumes atomic publication, quiescent node lifetimes and
   a stable nonterminal successor at successful removal. It does not
   establish these contracts for C memory accesses or prove progress. *)
From Coq Require Import List Bool.
Require Import Lists.
Import ListNotations.

Section Publication.
Context {Node Word : Type} (zero : Word).
Variable fe : Node -> @Ref Node -> Word.
Variable fd : Node -> Word -> option (@Ref Node).
Hypothesis fr : forall x p, fd x (fe x p) = Some p.
Variable eq_head : forall u v : option (@Ref Node), {u = v} + {u <> v}.

Inductive Attempt :=
| Offer (x : Node) (expected : option (@Ref Node))
| Take (x : Node) (last : bool) (seen : Word)
| Detach.

Inductive Reply :=
| Retry | Published | Selected (x : Node) | Detached (nodes : list Node).

Definition successor x last word := if last : bool then None else fd x word.

Fixpoint walk (r : option (@Ref Node)) (ws : list Word) : list Node :=
  match r, ws with
  | Some (x, last), w :: rest => x :: walk (successor x last w) rest
  | _, _ => []
  end.

Definition apply_attempt (a : Attempt) (f : @Fast Node Word) : Reply * Fast :=
  match a with
  | Offer x expected =>
      if eq_head expected (fh f)
      then (Published, fpush zero fe x (F expected (fw f)))
      else (Retry, f)
  | Take x last seen =>
      if eq_head (Some (x,last)) (fh f)
      then (Selected x, F (successor x last seen) (tl (fw f)))
      else (Retry, f)
  | Detach => (Detached (walk (fh f) (fw f)), F None [])
  end.

Fixpoint replay (ops : list Attempt) (f : @Fast Node Word) : list Reply * Fast :=
  match ops with
  | [] => ([], f)
  | a :: rest =>
      let '(r, next) := apply_attempt a f in
      let '(answers, final) := replay rest next in
      (r :: answers, final)
  end.

Definition stale a head :=
  match a with
  | Offer _ expected => expected <> head
  | Take x b _ => Some (x,b) <> head
  | Detach => False
  end.

(* A specification over logical nodes. The snapshot word is constrained
   only on a successful, nonterminal Take. The incoming reference includes
   the marker in both successful and unsuccessful comparisons. *)
Inductive Schedule : list Node -> list Attempt -> list Reply -> list Node -> Prop :=
| Finish xs : Schedule xs [] [] xs
| Miss xs a ops rs ys :
    stale a (incoming xs) -> Schedule xs ops rs ys ->
    Schedule xs (a :: ops) (Retry :: rs) ys
| Push xs x ops rs ys :
    ~ In x xs -> Schedule (x :: xs) ops rs ys ->
    Schedule xs (Offer x (incoming xs) :: ops) (Published :: rs) ys
| Pop x xs last seen ops rs ys :
    incoming (x :: xs) = Some (x,last) ->
    (last = false -> hd_error (fwords fe zero (x :: xs)) = Some seen) ->
    Schedule xs ops rs ys ->
    Schedule (x :: xs) (Take x last seen :: ops) (Selected x :: rs) ys
| Exchange xs ops rs ys :
    Schedule [] ops rs ys ->
    Schedule xs (Detach :: ops) (Detached xs :: rs) ys.

Theorem retry_stutters a f :
  stale a (fh f) -> apply_attempt a f = (Retry, f).
Proof.
  destruct a; cbn [stale apply_attempt]; intros H; try contradiction;
    destruct (eq_head _ _); congruence.
Qed.

Theorem walk_fast xs z : walk (incoming xs) (fwords fe z xs) = xs.
Proof.
  induction xs as [|x xs IH]; [reflexivity | ].
  destruct xs as [|y xs]; [reflexivity | ].
  destruct xs; cbn [walk incoming fwords successor]; rewrite fr; f_equal; exact IH.
Qed.

Lemma pop_publishes x xs last seen z :
  incoming (x :: xs) = Some (x,last) ->
  (last = false -> hd_error (fwords fe zero (x :: xs)) = Some seen) ->
  apply_attempt (Take x last seen) (fast fe z (x :: xs)) =
  (Selected x, fast fe z xs).
Proof.
  intros H K. unfold apply_attempt, fast. cbn [fh fw]. rewrite H.
  destruct (eq_head _ _); [|contradiction].
  destruct xs as [|y [|b xs]]; inversion H; subst last; [reflexivity | | ];
    specialize (K eq_refl); cbn [hd_error fwords incoming] in K; inversion K; subst;
    cbn [successor]; rewrite fr; reflexivity.
Qed.

Theorem atomic_history xs ops rs ys (plan : Schedule xs ops rs ys) :
  forall z, exists w, (w = zero \/ w = z) /\
    replay ops (fast fe z xs) = (rs, fast fe w ys).
Proof.
  induction plan; intro z; cbn [replay].
  - exists z. auto.
  - rewrite retry_stutters by exact H.
    destruct (IHplan z) as [w [Hw E]]. rewrite E. exists w. auto.
  - cbn [apply_attempt fast fh]. destruct (eq_head _ _); [|contradiction].
    change (F (incoming xs) (fw (fast fe z xs))) with (fast fe z xs).
    destruct xs as [|y xs].
    + destruct (IHplan zero) as [w [Hw E]].
      change (fast fe z []) with (fast fe zero []).
      rewrite fast_push, E. exists w. intuition.
    + destruct (IHplan z) as [w [Hw E]].
      rewrite fast_push_nonempty, E. exists w. auto.
  - rewrite (pop_publishes x xs last seen z H H0).
    destruct (IHplan z) as [w [Hw E]]. rewrite E. exists w. auto.
  - cbn [apply_attempt fast fh fw]. rewrite walk_fast.
    destruct (IHplan zero) as [w [Hw E]].
    change (replay ops (F None []) = (rs, fast fe w ys)) in E.
    rewrite E. exists w. intuition.
Qed.

Theorem canonical_history xs ops rs ys (plan : Schedule xs ops rs ys) :
  replay ops (fast fe zero xs) = (rs, fast fe zero ys).
Proof.
  destruct (atomic_history xs ops rs ys plan zero) as [w [[-> | ->] E]]; exact E.
Qed.

Theorem identities_unique xs ops rs ys :
  Schedule xs ops rs ys -> NoDup xs -> NoDup ys.
Proof.
  intro plan. induction plan; intro Hnd; auto.
  - apply IHplan. constructor; auto.
  - apply IHplan. inversion Hnd. assumption.
  - apply IHplan. constructor.
Qed.

(* A marked Take never depends on the snapshot word, even on a retry. *)
Definition erase_terminal a :=
  match a with Take x true _ => Take x true zero | _ => a end.

Lemma replay_erased ops f : replay (map erase_terminal ops) f = replay ops f.
Proof.
  revert f. induction ops as [|a ops IH]; intro f; [reflexivity | ].
  assert (E : apply_attempt (erase_terminal a) f = apply_attempt a f).
  { destruct a as [ |x [|] seen | ]; reflexivity. }
  cbn [map replay]. rewrite E. destruct (apply_attempt a f). now rewrite IH.
Qed.

Theorem atomic_terminal_only xs ops rs ys (plan : Schedule xs ops rs ys) z :
  fst (replay ops (fast fe z xs)) =
  fst (replay (map erase_terminal ops) (fast fe zero xs)).
Proof.
  destruct (atomic_history xs ops rs ys plan z) as [w [_ E]].
  rewrite E, replay_erased, (canonical_history xs ops rs ys plan). reflexivity.
Qed.
End Publication.

Print Assumptions retry_stutters.
Print Assumptions walk_fast.
Print Assumptions atomic_history.
Print Assumptions canonical_history.
Print Assumptions identities_unique.
Print Assumptions atomic_terminal_only.
