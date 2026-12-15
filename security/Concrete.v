(* The same N-valued node index identifies a chunk in either list.
   Addresses are mathematical naturals. Interpreting them as x86-64
   pointers requires live, nonoverlapping chunks whose fields fit in a
   word. No machine memory, allocator concurrency or timing is modeled. *)
From Coq Require Import NArith List Lia.
Require Import Lists Trace.
Open Scope N_scope.

Definition header (x : N) := 16 * (x + 1).
(* Both tcache_entry.next and malloc_chunk.fd start at the user address. *)
Definition field x := header x + 16.
Definition raw (r : @Ref N) := header (fst r) + (if snd r then 15 else 0).
Definition residue p := N.land p 15.
Definition normalized p := p - residue p.
Definition marked p := negb (N.eqb (residue p) 0).
Definition shift base offset := 12 + residue (N.shiftr base offset).
Definition mask s x := N.shiftr (field x) s.
Definition codec s x v := N.lxor (mask s x) v.

Lemma low_bits p : residue p = p mod 16.
Proof. exact (N.land_ones p 4). Qed.

Theorem shift_range base offset : 12 <= shift base offset <= 27.
Proof.
  unfold shift. rewrite low_bits.
  pose proof (N.mod_lt (N.shiftr base offset) 16 ltac:(discriminate)).
  remember (N.shiftr base offset mod 16) as r. clear Heqr. lia.
Qed.

Lemma residue_raw x b : residue (raw (x,b)) = if b then 15 else 0.
Proof.
  rewrite low_bits. symmetry.
  apply (N.mod_unique _ _ (x + 1)); destruct b; reflexivity.
Qed.

Theorem normalization x b :
  normalized (raw (x,b)) = header x /\ marked (raw (x,b)) = b /\
  0 < raw (x,b) < field x.
Proof.
  unfold normalized, marked. rewrite residue_raw.
  unfold raw, field, header. cbn [fst snd].
  destruct b; repeat split; try reflexivity; lia.
Qed.

Lemma twice s x v : codec s x (codec s x v) = v.
Proof.
  unfold codec. now rewrite <- N.lxor_assoc, N.lxor_nilpotent, N.lxor_0_l.
Qed.

Lemma word_size w : w < 2 ^ 64 <-> N.log2 w < 64.
Proof.
  destruct w.
  - split; intros; reflexivity.
  - apply N.log2_lt_pow2. reflexivity.
Qed.

Theorem link_fits s x v :
  field x < 2 ^ 64 -> v < 2 ^ 64 -> codec s x v < 2 ^ 64.
Proof.
  intros X V. unfold codec. apply word_size.
  eapply N.le_lt_trans; [apply N.log2_lxor | ]. apply N.max_lub_lt.
  - apply word_size. eapply N.le_lt_trans; [apply N.shiftr_upper_bound | exact X].
  - now apply word_size.
Qed.

(* Only valid encoded successors are passed to the projections in these
   proofs. No behavior is specified here for a malformed nonterminal word. *)
Definition tc_encode s x y := codec s x (field y).
Definition tc_decode s x w := Some (codec s x w / 16 - 2).
Definition fb_encode s x r := codec s x (raw r).
Definition fb_decode s x w :=
  let p := codec s x w in Some (normalized p / 16 - 1, marked p).

Theorem tc_inverse s x y : tc_decode s x (tc_encode s x y) = Some y.
Proof.
  unfold tc_encode, tc_decode. rewrite twice.
  assert (field y / 16 = y + 2).
  { symmetry. apply (N.div_unique _ _ _ 0); unfold field, header; lia. }
  rewrite H. f_equal. lia.
Qed.

Theorem fb_inverse s x r : fb_decode s x (fb_encode s x r) = Some r.
Proof.
  destruct r as [y b]. unfold fb_encode, fb_decode. rewrite twice.
  destruct (normalization y b) as [Y [B _]]. rewrite Y, B.
  assert (header y / 16 = y + 1).
  { symmetry. apply (N.div_unique _ _ _ 0); unfold header; lia. }
  now rewrite H, N.add_sub.
Qed.

Section Instantiation.
  Variables slot arena : N.
  Let te := tc_encode (shift slot 12).
  Let td := tc_decode (shift slot 12).
  Let fe := fb_encode (shift arena 26).
  Let fd := fb_decode (shift arena 26).

  Theorem concrete_trace t f ops out (valid : @Spec N N t f ops out) b z w :
    run 0 te td fe fd b ops (cache te z t) (fast fe w f) = out.
  Proof.
    exact (refines 0 te td fe fd (tc_inverse _) (fb_inverse _) t f ops out valid b z w).
  Qed.

  Theorem concrete_terminal t f ops out (valid : @Spec N N t f ops out) z w :
    run 0 te td fe fd true ops (cache te z t) (fast fe w f) =
    run 0 te td fe fd false ops (cache te 0 t) (fast fe 0 f).
  Proof.
    exact (terminal_only 0 te td fe fd (tc_inverse _) (fb_inverse _) t f ops out valid z w).
  Qed.
End Instantiation.

Example representation :
  header 0 = 16 /\ field 0 = 32 /\ raw (2,true) = 63 /\ raw (2,false) = 48.
Proof. repeat split; reflexivity. Qed.

Print Assumptions shift_range.
Print Assumptions normalization.
Print Assumptions link_fits.
Print Assumptions tc_inverse.
Print Assumptions fb_inverse.
Print Assumptions concrete_trace.
Print Assumptions concrete_terminal.
