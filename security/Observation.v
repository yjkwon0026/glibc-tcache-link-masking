(* A finite table of joint (record, secret) masses with a common denominator.
   Each record is a complete history. Repeated observations need not be
   independent. Distinct secrets are charged only once across all records. *)
From Coq Require Import List Arith Lia.
Require Import Security.
Import ListNotations.

Lemma sum_append {T} (xs ys : list T) f :
  total (xs ++ ys) f = total xs f + total ys f.
Proof. induction xs; simpl; [reflexivity | lia]. Qed.

Lemma sum_subset {T} (xs ys : list T) f :
  NoDup xs -> incl xs ys -> total xs f <= total ys f.
Proof.
  intros D. revert ys. induction D as [|x xs Fresh D IH]; intros ys I.
  - simpl. lia.
  - destruct (in_split x ys (I x (or_introl eq_refl))) as [l [r ->]].
    assert (J : incl xs (l ++ r)).
    { intros y Hy. specialize (I y (or_intror Hy)).
      apply in_app_iff in I. apply in_app_iff. simpl in I.
      destruct I as [H|[<-|H]]; auto. contradiction. }
    specialize (IH _ J). rewrite sum_append in IH |- *. simpl. lia.
Qed.

Lemma sum_add {T} (xs : list T) f g :
  total xs (fun x => f x + g x) = total xs f + total xs g.
Proof. induction xs; simpl; [reflexivity | lia]. Qed.

Section Observation.
  Context {O S : Type} (eqS : forall a b : S, {a = b} + {a <> b}).
  Variable secrets : list S.
  Variable joint : O -> S -> nat.

  Definition marginal (records : list O) s := total records (fun o => joint o s).

  (* This witness bounds value by the sum of the largest n marginal masses:
     any subset of at most n distinct secrets has at most that much mass. *)
  Definition covered (records : list O) n value :=
    exists xs, NoDup xs /\ incl xs secrets /\ length xs <= n /\
               value <= total xs (marginal records).

  Lemma combine_records (records : list O) k (score : O -> nat) :
    (forall o, In o records ->
       exists row, NoDup row /\ incl row secrets /\ length row <= k /\
                   score o <= total row (joint o)) ->
    covered records (length records * k) (total records score).
  Proof.
    induction records as [|o os IH]; intros H.
    - exists []. split; [constructor | ]. split; [intros x I; contradiction | ]. simpl. auto.
    - destruct (H o (or_introl eq_refl)) as [row [Dr [Ir [Lr Cr]]]].
      destruct (IH (fun x I => H x (or_intror I))) as [rest [Ds [Is [Ls Cs]]]].
      set (xs := nodup eqS (row ++ rest)).
      assert (D : NoDup xs) by apply NoDup_nodup.
      assert (I : incl xs (row ++ rest)) by (intros x Hx; now apply nodup_In in Hx).
      exists xs. split; [exact D|]. split.
      + intros x Hx. apply I in Hx. apply in_app_iff in Hx.
        destruct Hx; [apply Ir | apply Is]; assumption.
      + split.
        * pose proof (NoDup_incl_length D I) as L. rewrite length_app in L.
          simpl. lia.
        * change (score o + total os score <=
            total xs (fun s => joint o s + marginal os s)).
          rewrite sum_add. apply Nat.add_le_mono.
          -- eapply Nat.le_trans; [exact Cr|]. apply sum_subset; [exact Dr|].
             intros x Hx. apply nodup_In, in_app_iff. now left.
          -- eapply Nat.le_trans; [exact Cs|]. apply sum_subset; [exact Ds|].
             intros x Hx. apply nodup_In, in_app_iff. now right.
  Qed.

  Theorem guess_top_m (records : list O) :
    NoDup records -> NoDup secrets -> secrets <> [] ->
    covered records (length records)
      (total records (fun o => best secrets (joint o))).
  Proof.
    intros _ _ Nonempty. rewrite <- (Nat.mul_1_r (length records)).
    apply combine_records. intros o _.
    destruct (best_attained secrets (joint o) Nonempty) as [s [Hs E]].
    exists [s]. split; [constructor; [simpl; tauto | constructor]|].
    split; [intros x [<-|[]]; exact Hs | ]. simpl. lia.
  Qed.

  Theorem decision_top_mk {A} (records : list O) (actions : list A)
      (gain : O -> A -> S -> nat) k :
    NoDup records -> NoDup secrets -> actions <> [] ->
    (forall o a s, In o records -> In a actions -> In s secrets ->
                   gain o a s <= joint o s) ->
    (forall o a, In o records -> In a actions ->
                 length (active secrets (gain o) a) <= k) ->
    covered records (length records * k)
      (total records (fun o => blind actions secrets (gain o))).
  Proof.
    intros _ D Nonempty G K. apply combine_records. intros o Ho.
    destruct (best_attained actions (fun a => total secrets (gain o a)) Nonempty)
      as [a [Ha E]].
    assert (I : incl (active secrets (gain o) a) secrets).
    { intros s H. apply filter_In in H. exact (proj1 H). }
    exists (active secrets (gain o) a). split; [now apply NoDup_filter | ].
    split; [exact I | ]. split; [now apply K | ].
    unfold blind. rewrite <- E, active_total. apply total_le.
    intros s Hs. apply G; auto.
  Qed.
End Observation.

Print Assumptions guess_top_m.
Print Assumptions decision_top_mk.
