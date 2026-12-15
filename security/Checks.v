(* Regression checks on abstract gain tables. Uniform cases have denominator 16. The uneven case uses 24. *)
From Coq Require Import List Arith.
Require Import Security.
Import ListNotations.

Definition choices := seq 12 16.
Definition exact (action shift : nat) := if action =? shift then 1 else 0.
Definition common (action shift : nat) := if action =? 0 then 1 else 0.

Example uniform_exact :
  blind choices choices exact = 1 /\ revealed choices choices exact = 16.
Proof. split; reflexivity. Qed.

Example uniform_common :
  blind [0;1] choices common = 16 /\ revealed [0;1] choices common = 16.
Proof. split; reflexivity. Qed.

Example uneven :
  let score a s := (if s =? 12 then 9 else 1) * exact a s in
  blind choices choices score = 9 /\ revealed choices choices score = 24.
Proof. split; reflexivity. Qed.

Example no_success : revealed choices choices (fun _ _ => 0) = 0.
Proof. reflexivity. Qed.

Example repeated_terminal :
  retain (fun _ : nat => 0) [12;12;19;27] = [12;12;19;27].
Proof. apply no_new_information. auto. Qed.

Example conditional_bound :
  blind choices choices exact <= 1 * 1.
Proof.
  apply (one_shot_bound choices choices exact (fun _ => 1)).
  - intros. unfold exact. destruct (_ =? _); auto.
  - intros. apply Nat.le_refl.
  - intros a Ha. unfold choices in Ha. simpl in Ha.
    repeat destruct Ha as [<- | Ha]; try contradiction; vm_compute; auto.
Qed.

Example equality_needs_common :
  exists a, In a [0;1] /\
    forall s b, In s choices -> In b [0;1] -> common b s <= common a s.
Proof.
  apply (proj1 (no_gain_iff [0;1] choices common ltac:(discriminate))).
  reflexivity.
Qed.
