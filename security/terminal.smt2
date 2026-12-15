; Manual model of helper values in glibc-2.39-enhanced-safe-linking.patch.
; x86-64, 16-byte alignment and chunk header, 64-bit words, uint16_t counts.
; Each query asserts the negation of a property. Check the premises first. Expect 12 pairs of sat, unsat.
; No heap, scheduling, timing, or compiler model. Each query is independent.
(set-logic QF_BV)
(define-sort Word () (_ BitVec 64))
(define-sort Count () (_ BitVec 16))
(define-fun zero () Word (_ bv0 64))
(define-fun one () Word (_ bv1 64))
(define-fun low4 () Word (_ bv15 64))
(declare-const slot Word)
(declare-const arena Word)
(declare-const pos Word)
(declare-const prev-pos Word)
(declare-const field Word)
(declare-const successor Word)
(declare-const n Count)
(declare-const left Word)

(define-fun t-shift () Word
  (bvadd (_ bv12 64) (bvand (bvlshr slot (_ bv12 64)) low4)))
(define-fun f-shift () Word
  (bvadd (_ bv12 64) (bvand (bvlshr arena (_ bv26 64)) low4)))
(define-fun valid-shift ((s Word)) Bool
  (and (bvule (_ bv12 64) s) (bvule s (_ bv27 64))))
(define-fun protect ((addr Word) (value Word) (s Word)) Word
  (bvxor (bvlshr addr s) value))

; Q01 Both shift expressions always give a count in [12,27].
(push 1)
(check-sat)
(assert (not (and (valid-shift t-shift) (valid-shift f-shift))))
(check-sat)
(pop 1)

; Q02 The low six count bits used by 64-bit SHRX suffice for either path.
(declare-const shift Word)
(push 1)
(assert (valid-shift shift))
(check-sat)
(assert (distinct (bvlshr pos (bvand shift (_ bv63 64))) (bvlshr pos shift)))
(check-sat)
(pop 1)

; Q03 Encode and reveal using the same location and shift.
(push 1)
(assert (valid-shift shift))
(check-sat)
(assert (distinct (protect pos (protect pos successor shift) shift) successor))
(check-sat)
(pop 1)

; C selectors. The input count precedes the update.
(define-fun c-mask ((keep Bool)) Word (bvneg (ite keep one zero)))
(define-fun put ((x Word) (c Count)) Word
  (bvand x (c-mask (distinct c #x0000))))
(define-fun pop-head ((x Word) (c Count)) Word
  (bvand x (c-mask (bvugt c #x0001))))

; BLSI writes a 32-bit result (zero-extended) and sets CF for nonzero input.
; SBB dst,dst subtracts CF from zero modulo 2^64.
(define-fun src32 () (_ BitVec 32) ((_ zero_extend 16) n))
(define-fun blsi () Word ((_ zero_extend 32) (bvand src32 (bvneg src32))))
(define-fun blsi-cf () Bool (distinct src32 #x00000000))
(define-fun sbb-self ((cf Bool)) Word (bvsub zero (ite cf one zero)))
(define-fun put-normal () Word (bvand (sbb-self blsi-cf) field))
(define-fun put-refill () Word (ite blsi-cf field blsi))

; Q04 Both BMI1 selectors agree with C for every count and input word.
(push 1)
(check-sat)
(assert (or (distinct put-normal (put field n))
            (distinct put-refill (put field n))))
(check-sat)
(pop 1)

; Q05 CMP computes the borrow in 1 - count before SBB.
(define-fun cmp-cf () Bool (bvult one ((_ zero_extend 48) n)))
(push 1)
(check-sat)
(assert (distinct (bvand field (sbb-self cmp-cf)) (pop-head field n)))
(check-sat)
(pop 1)

; Q06 Empty tcache insertion stores zero for every position and TLS slot.
(push 1)
(check-sat)
(assert (distinct (put (protect pos zero t-shift) #x0000) zero))
(check-sat)
(pop 1)

(define-fun traverse ((x Word) (suffix Word)) Word
  (ite (bvule suffix one) zero (protect pos x t-shift)))
(define-fun relink ((x Word) (suffix Word)) Word
  (ite (= suffix one) zero (protect prev-pos (protect pos x t-shift) t-shift)))

; Q07 With a correct count or suffix length of one, arbitrary terminal
; field contents leave the new head, traversal result and relinked word zero.
(push 1)
(check-sat)
(assert (or (distinct (pop-head (protect pos field t-shift) #x0001) zero)
            (distinct (traverse field one) zero)
            (distinct (relink field one) zero)))
(check-sat)
(pop 1)

; Q08 For a nonterminal entry, each path preserves the successor, including
; removal from the middle where the storage location changes.
(define-fun stored () Word
  (put (protect pos successor t-shift) (bvsub n #x0001)))
(push 1)
(assert (bvugt n #x0001))
(assert (bvugt left one))
(check-sat)
(assert (or (distinct (pop-head (protect pos stored t-shift) n) successor)
            (distinct (traverse stored left) successor)
            (distinct (protect prev-pos (relink stored left) t-shift) successor)))
(check-sat)
(pop 1)

; Fastbins. The incoming reference, not the field, carries the marker.
(declare-const p Word)
(declare-const raw Word)
(define-fun bits ((r Word)) Word (bvand r low4))
(define-fun accepted ((r Word)) Bool
  (= (bvand (bvadd (bits r) one) (_ bv14 64)) zero))
(define-fun normalize ((r Word)) Word (bvsub r (bits r)))
(define-fun live-aligned ((r Word)) Bool
  (and (distinct r zero) (= (bits r) zero)))
(define-fun fd-pos ((r Word)) Word (bvadd r (_ bv16 64)))
(define-fun f-head ((old Word)) Word (ite (= old zero) (bvadd p low4) p))
(define-fun f-store ((old Word)) Word
  (ite (= old zero) zero (protect (fd-pos p) old f-shift)))
(define-fun f-next ((r Word) (x Word)) Word
  (ite (distinct (bits r) zero) zero (protect (fd-pos r) x f-shift)))

; Q09 The alignment predicate accepts exactly the two intended patterns.
(push 1)
(check-sat)
(assert (distinct (accepted raw) (or (= (bits raw) zero) (= (bits raw) low4))))
(check-sat)
(pop 1)

; Q10 Insertion into an empty fastbin stores NULL and marks its incoming
; reference. Normalization recovers the original aligned pointer.
(push 1)
(assert (live-aligned p))
(check-sat)
(assert (or (distinct (f-store zero) zero)
            (distinct (bits (f-head zero)) low4)
            (not (accepted (f-head zero)))
            (distinct (normalize (f-head zero)) p)))
(check-sat)
(pop 1)

; Q11 An intact terminal marker selects NULL independently of the field.
(push 1)
(assert (= (bits raw) low4))
(check-sat)
(assert (distinct (f-next raw field) zero))
(check-sat)
(pop 1)

; Q12 A nonempty insertion restores the previous reference exactly,
; including its marker if present. The new head is unmarked.
(push 1)
(assert (live-aligned p))
(assert (distinct successor zero))
(check-sat)
(assert (or (distinct (f-head successor) p)
            (not (accepted (f-head successor)))
            (distinct (normalize (f-head successor)) p)
            (distinct (f-next (f-head successor) (f-store successor)) successor)))
(check-sat)
(pop 1)
