(* Regression checks on abstract gain tables with a shared denominator per example. *)
From Coq Require Import List Arith Lia.
Require Import Security Sixteen.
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

(* Same 16 underlying values, two equally likely values per allowed decision. *)
Definition paired (a s : nat) := if a =? (s / 2) then 1 else 0.
Example uniform_pairs :
  blind (seq 6 8) choices paired = 2 /\ revealed (seq 6 8) choices paired = 16.
Proof. split; reflexivity. Qed.

Example ideal_match :
  16 * blind choices choices exact <= total choices (fun _ => 1).
Proof.
  apply uniform_sixteen with (unit_mass := 1).
  - reflexivity.
  - intros. reflexivity.
  - intros. unfold exact. destruct (_ =? _); auto.
  - intros a Ha. unfold choices in Ha. simpl in Ha.
    repeat destruct Ha as [<- | Ha]; try contradiction; vm_compute; auto.
Qed.

Example two_masks :
  total [tt] (fun _ => best [0;1] (fun _ => 1)) <
  total [0;1] (fun m => best [0;1] (Sharp.diagonal Nat.eq_dec (fun _ => 1) m)).
Proof.
  apply (proj2 (terminal_mask_gain Nat.eq_dec (fun _ => 1) [0;1]
    ltac:(repeat constructor; simpl; intuition discriminate))).
  exists 0,1. simpl. intuition lia.
Qed.

(* Two positive columns carry weights 9 and 1. The remaining 14 units
   of probability mass in a denominator of 24 can never succeed. *)
Definition partial_match (a s : nat) :=
  if a =? s then (if s =? 0 then 9 else 1) else 0.

Lemma partial_exclusive : exclusive [0;1] [0;1] partial_match.
Proof. intros a [<- | [<- | []]]; reflexivity. Qed.

(* Restricting the choices leaves just one positive column. *)
Example one_positive_column :
  blind [0] [0;1] partial_match = 9 /\ revealed [0] [0;1] partial_match = 9.
Proof. split; reflexivity. Qed.

Example tight_two_shift_gap :
  blind [0;1] [0;1] partial_match = 9 /\
  revealed [0;1] [0;1] partial_match = 10 /\
  blind [0;1] [0;1] partial_match + 1 <= revealed [0;1] [0;1] partial_match.
Proof.
  split; [reflexivity|]. split; [reflexivity|].
  apply (two_shift_gap [0;1] [0;1] partial_match 0 1 partial_exclusive);
    simpl; intuition discriminate.
Qed.

(* Only the first record is exclusive. The second has a common optimum. *)
Definition mixed (o : bool) := if o then partial_match else common.
Example strict_average_gap :
  total [true;false] (fun o => blind [0;1] [0;1] (mixed o)) + 1 <=
  total [true;false] (fun o => revealed [0;1] [0;1] (mixed o)).
Proof.
  apply (record_gap [true;false] (fun _ => [0;1]) [0;1] mixed true 0 1).
  - now left.
  - exact partial_exclusive.
  - now left.
  - now right; left.
  - discriminate.
Qed.
