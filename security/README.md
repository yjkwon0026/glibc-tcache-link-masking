# Security guarantees of variable-shift Safe-Linking

**glibc 2.39 · x86-64 · tcache and fastbins**  
Formal results, statistical evidence, and limits of the combined mitigation

The strongest guarantee concerns the last entry in each list. **A known, normally stored terminal word adds zero bits of information about the address, shift, and mask jointly.** Under the list invariants, changing only terminal words cannot change the sequence of selected nodes. These results hold even if the addresses and shifts are already known.

For nonterminal links, hiding one shift can reduce the optimal guessing probability by a factor between one and sixteen relative to disclosing that shift in the same execution model. Both endpoints are attainable in finite decision models. If success is zero even with disclosure, the ratio is undefined and the absolute gain is zero. The reduction in invalid returns relative to stock glibc remains unknown.

### What this report establishes

| Claim | Result | Evidence |
|---|---|---|
| Terminal word disclosure | Exactly 0 additional bits | Concrete Coq model and probability argument |
| Selection after terminal writes | Identical node sequence | Coq induction over all legal finite traces |
| Atomic fastbin attempts | Identical replies under stated contracts | Coq history refinement |
| Address ambiguity | Exact criterion for every record | Coq, conditional on the possible states |
| Value of hiding one shift | 0–4 bits for optimal address guessing | Sharp finite decision bounds |
| Multiple observations | Bounds by transcript count or channel probabilities | Coq and mathematical proofs |
| One attempt with arbitrary allowed payload changes | Conditional bounds only | Missing joint distribution and success constraints |

### How to read the evidence

The [combined patch](../glibc-2.39-enhanced-safe-linking.patch) is the subject of the proof. Coq checks inductive claims about explicit mathematical models. Z3 checks hand-transcribed fixed-width expressions. Tests exercise extracted C functions and private builds. Sections 1–9 give the proofs, sections 10–11B report the data and confidence calculation, and section 12 explains reproduction.

**Scope.** The proof does not establish whole-program memory safety, authentication of arbitrary links, or a numerical probability of redirecting a real allocation. We distinguish a stored value from the instructions used to compute it and a selected identity from the bytes returned to an application.

## 1. Threat model and experiment

We use the [project threat model](../README.md#threat-model). An adversary can choose allocation sizes and call order, anticipate list order, know relative distances and observe or change multiple freed payloads through a lifetime error. Access starts at the link field and ends before the next physical chunk header. It lasts only while the chunk is in tcache or a fastbin. Direct access to headers, control structures, arenas, arbitrary memory and the process map is excluded.

### Variables and quantifiers

- $A$ is the address of a link field. $P$ is the successor reference, including a fastbin marker where applicable. $S$ is the shift of one cache or arena. $M=A\gg S$ is its position mask.
- $C$ denotes side information already available at the point of comparison. $O$ is the subsequent observation record. A complete record includes all visible choices, lengths, termination outcomes and earlier observations allowed in the experiment.
- $X$ is a secret of interest, such as an address. Probabilities refer to a specified distribution on layouts and any remaining randomness. We condition only on positive-probability events. Possible states in a support claim must have positive weight.

The tests use a 64-bit word, 16-byte alignment, a 16-byte header, and 16-bit tcache counts. The shift is deterministic once the relevant base is fixed. No independence between locations, shifts, observations or threads is assumed in the algebraic proofs.

### One-attempt experiment

After a fixed observation phase, a decision specifies a target, a single intervention and the request whose result is judged. Success requires that request to return the chosen address outside its set of legal results. Rejection or termination before that return is a failure. There is no second attempt. Fix the allowed intervention, continuation and normal-result set identically in each comparison.

The general theorems quantify over any such finite decision family. A numeric implementation claim would need a concrete limit on writes and calls, a model of all checks on the way to return, and a distribution over the remaining states. The terminal-only theorem restricts the changed fields explicitly. It does not silently narrow this wider experiment.

### Mathematical convention

All information measures use base-two logarithms unless specified. Coq represents finite rational distributions and rewards by nonnegative integer masses with a common denominator. The finite sum and maximum inequalities extend to real masses by continuity. We use [generalized gain functions](https://homepages.dcc.ufmg.br/~msalvim/publications/2012-CSF.pdf) to distinguish guessing an address from obtaining an invalid allocation.

## 2. Link representation and correctness

**Theorem 1.** Both selectors return a shift from 12 through 27. A valid nonterminal reference survives an encode–decode round trip. Normalizing a valid incoming fastbin reference recovers both the chunk identity and its terminal status.

**Proof.** Let $B_t$ be the address of the thread-local tcache slot and $B_f$ the arena address. The [selectors](../glibc-2.39-enhanced-safe-linking.patch#L98) use

$$
S_t=12+((B_t\gg12)\bmod16),\qquad
S_f=12+((B_f\gg26)\bmod16).
$$

Here $\gg$ denotes logical right shift. Both residues are in $[0,15]$. The resulting shifts fit a 64-bit operand and are unchanged when the shift count is restricted to its low six bits. The stored nonterminal word is $E=M\oplus P$. At the same position and shift, $M\oplus E=(M\oplus M)\oplus P=P$. Right shift cannot increase word length. The XOR of two words below $2^{64}$ also fits in 64 bits.

[Concrete.v](Concrete.v) represents an aligned nonzero header by $h(x)=16(x+1)$ and the link position by $a(x)=h(x)+16$. An index identifies a node independently of traversal order. Tcache references use $a(y)$. Fastbin references use

$$
r(y,b)=h(y)+15b,\qquad b\in\{0,1\}.
$$

The low nibble is exactly $15b$. Subtracting it restores $h(y)$ and testing it for nonzero recovers $b$. The reference is positive and strictly below $a(y)$, so it fits whenever the field address fits. Decoding divides the normalized address by 16 and removes the appropriate index offset. These equations discharge the round-trip premises used in the list proof. The arithmetic model uses natural numbers. Its machine interpretation requires every field address and reference to fit the word, with valid nonoverlapping chunks.

### Alignment and selector checks

For low nibble $u$, the patched fastbin test uses the bitwise condition `((u + 1) & 14) == 0`. Among $0,\ldots,15$ these are 0 and 15. Their Hamming distance is four, so any single low-bit change in either code is rejected. The acceptance set has grown from one residue to two. Under a separately assumed uniform nibble the acceptance fraction is $2/16$ versus $1/16$. Neither fraction is a probability of an invalid return.

[terminal.smt2](terminal.smt2) Q01–05 and Q09 check the word-level identities. In the insertion selectors, a nonzero count sets carry and an empty count gives a zero result. The normal and refill paths therefore agree with the C selector. At removal, unsigned subtraction of the count from 1 borrows precisely when the count exceeds 1. The resulting all-ones or zero mask implements the same decision as C.

## 3. What a terminal word reveals

**Theorem 2.** Let $Z$ be the observed terminal word. Suppose $C$ already identifies a terminal observation and the allocator's canonical value has not subsequently changed. For every secret $X$, including the entire tuple $(A,S,M)$,

$$
\Pr[X=x\mid C=c,Z=0]=\Pr[X=x\mid C=c],\qquad I(X;Z\mid C)=0.
$$

**Proof.** Insertion into an empty cache stores zero whatever value was computed before selection. Removing the last node from a longer cache stores zero in its predecessor. In an empty fastbin, insertion stores zero in `fd` and marks the incoming reference. Thus $Z=0$ in every state consistent with $c$. Intersecting the numerator and denominator of the conditional probability with this event changes neither. The full posterior distribution is identical, so every decision problem based on that posterior has exactly the same value.

**Repeated observations.** [Adaptive.v](Adaptive.v) proves that the actual last word of each nonempty canonical encoded list is zero. Its `known_terminal` theorem composes this fact with [Security.v](Security.v)'s filtering model. Even if different worlds choose different nonempty lists, conditioning on the returned zero words leaves every world and its multiplicity in place. For an adaptive schedule, condition on each public history before applying the same argument. Any visible change in the chosen field, number of reads, terminal status or timing must be accounted for separately.

### Exactly how much leakage is removed?

Hold the pre-read distribution fixed. Encoding a null successor with the same shift would store $M$. Its additional information about the mask is $H(M\mid C)$, about the shift is $I(S;M\mid C)$, and about $(A,S)$ is $H(M\mid C)$ because $M$ is a deterministic function of the pair. Replacing that field by zero removes each respective contribution. The three numbers describe overlapping information and must not be added.

Stock glibc uses $M_0=A\gg12$. Its shift is public and constant. At a matched pre-read distribution, the removed stock terminal contribution about the address is exactly $H(M_0\mid C)$. For example, 256 equally likely masks would represent eight bits. An already determined mask represents zero bits. The additional leakage of the new terminal value is zero in both examples.

**Strict improvement over stock for one observation.** Fix the same pre-read distribution in both experiments and guess the stock mask $M_0$ after reading a known terminal word. Stock reveals $M_0$, so success is 1. With the patch the best success is $\max_m\Pr[M_0=m\mid C=c]$. The reduction is strictly positive exactly when two or more masks remain possible before the read. [Sixteen.v](Sixteen.v) checks this criterion in `terminal_mask_gain` using the two observation tables of Theorem 6. This comparison concerns the terminal field alone and requires no assumption about the shift distribution.

**Boundary of the claim.** A value can be constant even when the implementation reads or computes an intermediate expression. This proof makes no assertion about timing, residual payloads, or information gained from learning that a node is terminal for the first time.

## 4. Selection after terminal writes

**Theorem 3.** Start with the same logical tcache and fastbin lists. Fix any finite schedule of valid insertions, selections, tcache indexed removals and fastbin-to-tcache refills. Arbitrary initial terminal words and any interleaved changes confined to current terminal words leave the complete sequence of selected node identities unchanged.

### Representation invariant

Write $T_z(L)$ for the pair of tcache control fields and the ordered link words of list $L$ with terminal word $z$. Its count is the length of $L$ and its head is the first node or null. Write $F_w(L)$ for a fastbin with the corresponding encoded links and terminal word $w$. An incoming reference is marked exactly when the suffix it denotes has length one. Nonterminal words encode the next reference. Canonical lists use $z=w=0$.

### Proof by induction

1. **Insertion.** In the empty case, both definitions create a singleton with a zero terminal. Otherwise a fresh node encodes the current head and the old suffix is unchanged, including its terminal word.
2. **Removal at the head.** For a singleton, the original tcache count masks the decoded value to zero. A marked fastbin reference selects no successor. For longer lists, the inverse identities in Theorem 1 recover the original suffix head. The remaining words are the suffix representation.
3. **Indexed tcache removal.** Induct on the prefix length before the selected node. At zero use head removal. Otherwise retain the earlier prefix and reconnect its immediate predecessor. With a successor, encode that successor at the predecessor's position. Without one, store zero regardless of the removed terminal word. The new count is the old count minus one.
4. **Refill.** For fastbin $P$ followed by $Q$, moving $|P|$ elements into cache $L$ leaves $Q$ and puts the reverse of $P$ before $L$. Induct on $P$, using one fastbin removal and one cache insertion. A previously empty cache gets a new zero terminal when it first receives an element.
5. **Terminal write.** Replacing only the last word updates $z$ or $w$ without changing either logical list. Apply the induction hypothesis to the remaining events.

[Lists.v](Lists.v) checks the individual steps. [Trace.v](Trace.v) proves refinement of an independent ordinary-list specification. [Concrete.v](Concrete.v) instantiates both codecs. Consequently the probability of a different selected identity caused solely by these writes is **zero** under any distribution on such schedules. The interpretation assumes distinct owned chunks, sufficient capacity, no count overflow and intact nonterminal links. It compares selections, not payloads or application behavior.

## 5. Atomic fastbin publication and detachment

**Theorem 4.** In an ordered history of fastbin attempts satisfying the contracts below, replacing the initial terminal word and every marked removal snapshot by zero preserves the reply sequence. This includes retries, selected identities and the order of a detached traversal.

### Contracts

[Atomic.v](Atomic.v) models publication at atomic attempt boundaries. A comparison includes the entire incoming reference and its marker. An insertion publishes a freshly owned node prepared against the matching head. A successful removal of an unmarked head has a snapshot of its current encoded successor. A marked removal imposes no restriction on its snapshot word. A detached chain has a single owner during traversal. Node lifetimes remain valid throughout each operation.

### Proof

**Concrete comparison.** [Publication.v](Publication.v) represents an empty head by zero. Encoded references are positive. Equal nonempty words have the same normalized header and marker by Theorem 1. The header function is injective, so equality of the full words is equivalent to equality of the optional node and marker. This instantiates the history proof with the actual numeric comparison and fastbin codec.

**Failed comparison.** If the expected and actual incoming references differ, the proposal is discarded. The reply is a retry and the published representation is unchanged. The claim concerns shared state only.

**Successful comparison.** Insertion uses the head actually compared. Apply the empty or nonempty insertion lemma from section 4. For removal, the marker determines whether a successor exists. In the marked case any snapshot yields no successor. In the unmarked case the required current word and the round-trip lemma give the correct suffix.

**Detachment.** Induct on the number of nodes in the detached chain. An empty chain returns no nodes. A singleton returns its identity and stops. Otherwise the next reference decodes to the suffix head and the induction hypothesis supplies the rest. The shared bin becomes empty.

**History.** Induction on the specified attempts yields all replies and a final list whose terminal word is either its original value or zero. A canonical initial state therefore ends canonical. The fresh-node premise preserves uniqueness of identities. Finally, replacing every marked snapshot by zero leaves each step unchanged, including mismatched comparisons. Applying the history theorem to the two starting values proves reply equality.

### What remains outside this theorem

The history model starts from the publication order. It does not derive that order from C executions, establish memory ordering or lifetime safety, prove that a repeated head identity always has a stable successor, or guarantee progress. Establishing those contracts is a separate refinement obligation. The theorem also does not protect an incoming marker that has itself been modified.

## 6. Address ambiguity and the limits of marginal data

**Theorem 5.** Fix a feasible complete record $o$. Write $p_x$ for the joint mass of the target address $x$ and that record. With distinct candidate values, the address is ambiguous exactly when

$$
\max_x p_x < \sum_x p_x.
$$

**Proof.** With only one positive mass the two quantities coincide. With at least two, removing any maximizing term leaves a positive remainder. Conversely a positive remainder supplies another candidate. [Ambiguity.v](Ambiguity.v) proves both directions. The statement must hold for **each** feasible record to establish universal non-uniqueness. A population average cannot discharge that quantifier.

**Quantitative distinction.** Two candidates with masses $n$ and 1 are always distinct for positive $n$, yet the optimal guess succeeds with probability $n/(n+1)$, arbitrarily close to one. Thus even a proof of universal ambiguity would require additional probability information to certify a useful uniform margin.

### Conditional guessing probability

Following [König, Renner and Schaffner](https://arxiv.org/abs/0807.1338), use the operational conditional min-entropy

$$
G(X\mid O)=\sum_o\max_x\Pr[X=x,O=o],\qquad
\widetilde H_\infty(X\mid O)=-\log_2 G(X\mid O).
$$

This averages the best conditional success probabilities **before** taking the logarithm. It differs both from the average of the per-record entropies and from the worst record.

**Theorem 6.** For any fixed shift marginal $q$, the tight distribution-free interval is

$$
0\le\widetilde H_\infty(S\mid O)\le -\log_2\max_s q_s.
$$

**Proof.** One can ignore the record and choose a most frequent shift. Success cannot exceed one. A constant record attains the marginal guessing probability. A record equal to the secret has the identical marginal and attains success one. [Sharp.v](Sharp.v) checks both joint tables and their common marginal. These are mathematical endpoint examples, with no assertion that either is the allocator's actual channel.

Consequently even an exact histogram of every shift leaves the conditional entropy undetermined. Repeating marginal measurements improves the population estimates. It cannot resolve the missing relationship between shifts and complete records.

## 7. How much can hiding one shift help?

**Theorem 7.** Fix the same patch, the same record $o$, and the same possible decisions. Let $q_s=\Pr[S=s\mid o]$, let $d$ be the number of positive $q_s$, and let $g(a,s)$ be the joint probability of shift $s$ and success under decision $a$, conditional on $o$. Define

$$
V=\max_a\sum_s g(a,s),\qquad W=\sum_s\max_a g(a,s).
$$

$V$ is optimal success without additional disclosure. $W$ gives the decision maker the shift just before choosing and averages over its values. Randomized decisions cannot improve a maximum of expected rewards. For any $0\le g(a,s)\le q_s$,

$$
V\le W\le\min(1,dV),\qquad W-V\le1-\max_s q_s.
$$

**Proof.** A single decision cannot beat the sum of separate column optima. Each column optimum is bounded by its mass $q_s$ and by $V$, since that decision's nonnegative row sum covers the column. Summing gives both multiplicative caps. For the additive cap, charge a heaviest column to $V$ and every other column to its own mass.

**Sharpness and equality.** For exact shift guessing the diagonal reward table gives $V=\max q_s$ and $W=1$. This attains the additive bound and, for uniform support, the factor $d$. Conversely, $V=W$ exactly when a single decision is optimal in every positive-mass column. The gaps in those columns are nonnegative and their sum vanishes precisely when each vanishes. A common winning decision attains zero benefit. If $V=0$, then $W=0$ as well. [Security.v](Security.v), [Sharp.v](Sharp.v) and [Checks.v](Checks.v) check the inequalities and endpoints.

### What the four bits compare

For address guessing use $g(a,s)=\Pr[A=a,S=s\mid o]$. Average $V$ and $W$ over the same records to obtain $\bar V,\bar W$. Since every $d\le16$, the increase in guessing min-entropy from hiding this one shift lies in $[0,4]$ bits. Repeated use of the same shift does not multiply this bound. If $V_0$ is stock guessing success, then

$$
\log_2(V_0/\bar V)=\log_2(\bar W/\bar V)+\log_2(V_0/\bar W).
$$

Only the first term is bounded by four bits. The second includes changes in the observed links and in terminal handling. Its sign is undetermined. The factor also does not compare a worst individual disclosed pair $(o,s)$ with the undisclosed average.

**Shannon information.** By the chain rule, revealing the shift reduces conditional Shannon entropy of the address by $I(A;S\mid O)=H(S\mid O)-H(S\mid A,O)$. This lies between zero and $H(S\mid O)\le4$ bits. Equality at four requires conditional uniformity and a shift determined by the address together with the record. This is a separate statement from the bound on optimal guessing.

## 8. Sharp bounds for bounded observation records

Let $Q_j$ be the sum of the $j$ largest marginal probabilities of a secret, padded by zeros beyond its support. A record means the **entire transcript**, including any visible stopping choice. Assume at most $m$ distinct complete records are possible given the initial public information.

**Theorem 8.** The optimal average probability of guessing that secret after observing the record is at most $Q_m$. This is the best possible bound using only the marginal and the record-count cap.

**Proof.** Choose one optimal guess for each record. Their union contains at most $m$ distinct secrets. The mass of successful pairs is no greater than the marginal mass of this union, which is at most $Q_m$. Conversely assign each of the $m$ heaviest secrets a different label and map the remainder into those labels. Guessing the designated secret for each label achieves $Q_m$. If the support is smaller, separate all its values. [Observation.v](Observation.v) proves the upper bound by producing the covering subset. The label construction proves tightness on paper.

### A single decision after observing the record

**Theorem 9.** Suppose that for every fixed record and decision the set of possible secret values with positive success mass has size at most $k$. Then optimal average success is at most $Q_{mk}$. For a fixed record whose conditional probabilities in decreasing order are $q_{(i)}$, the sharper local statement is

$$
V_o\le\sum_{i=1}^{k}q_{(i)}\le\min(1,k\max_s q_s).
$$

**Proof.** For each record retain the success support of one optimizing decision. Their union has at most $mk$ elements. Each successful pair lies in that union, and no cell can contribute more than its joint mass. Sum over the union. For a single record, sum over at most $k$ conditional masses. The bounds in `decision_top_mk` and `one_shot_bound` formalize the covering and product arguments. For positive $m,k$, assign the heaviest $mk$ values to at most $m$ labels in groups of size at most $k$. Send any remaining values to existing labels. Let each label have a decision that succeeds exactly on its designated group. This abstract example attains the bound. If $k=0$, success is impossible.

### Application limit

For an exactly uniform shift, $Q_j=\min(1,j/16)$. Even then, obtaining $1/16$ as an upper bound would require restrictions on the records and success supports. The optimum for guessing the shift itself is **at least** $1/16$, regardless of uniformity. That lower bound concerns a different event from an invalid allocation. The full payload model supplies no proven small $m$ or $k$. The number of stored shift values is not a bound on the number of transcripts.

## 8A. When does one in sixteen apply?

### A single MTE comparison

[Arm Memory Tagging Extension](https://docs.kernel.org/arch/arm64/memory-tagging-extension.html) compares a four-bit logical tag with an allocation tag on a checked access. Suppose the logical tag is fixed given the available information and the allocation tag is still uniform over all 16 values. Exactly one value matches. The match probability is $1/16$ and the mismatch probability is $15/16$. This describes one comparison. Tag selection can exclude values and the checking mode determines how a mismatch is handled. The calculation does not predict the probability of a program-wide compromise.

The patch derives a shift from address bits and reuses it for a cache or arena. It decodes a link with that shift. There is no equality test between a supplied shift and the cached shift. To transfer the calculation, we need a condition on the actual success event.

### Corollary 9A. One compatible shift per decision

Fix a complete record $o$ as in section 7. Assume **exclusivity**. For every fixed decision $a$, at most one shift $s$ has $g(a,s)>0$. Let $r_s=\max_a g(a,s)$, where the gain includes the conditional mass of shift $s$. Then

$$
V=\max_s r_s,\qquad W=\sum_s r_s,\qquad V\le\max_s q_s.
$$

**Proof.** Each row sum equals its largest entry because at most one entry is positive. Maximizing over rows gives the largest entry of the whole table. Disclosing the shift allows a separate optimum in each column. Every column optimum is at most its probability mass. [Section 8B](#8b-strict-improvement-without-uniformity) quantifies the reduction in success for arbitrary probabilities.

If the shift is also uniform **after the complete record**, then $V\le1/16$. If knowing the shift guarantees success ($W=1$), every $r_s=q_s$ because their nonnegative gaps sum to zero. Under exclusivity and $W=1$, $V=1/16$ holds exactly when all 16 posterior masses are equal. Without guaranteed success, $V$ can be smaller. A uniform blind guess of the shift itself always matches with probability $1/16$, while the best guess matches with probability $\max_s q_s\ge1/16$.

[Sixteen.v](Sixteen.v) checks the identities, strict comparison and conditional ceiling. [Checks.v](Checks.v) gives abstract uniform examples with success $1/16$, $2/16$ and $1$ as the number of compatible values changes. They illustrate the logic without making any claim about which decisions exist in glibc.

**Verdict.** Neither exclusivity for invalid returns nor uniformity after every record is established for the patch. Section 11A tests a necessary marginal condition for the latter. Even a valid $1/16$ ceiling would need a matched stock comparison to establish a reduction in invalid returns.

## 8B. Strict improvement without uniformity

**Theorem 9B.** Fix the same complete record $o$, decision set and success event in both experiments. Assume each fixed decision can succeed for at most one shift. Hiding the shift strictly reduces optimal success **if and only if two distinct shifts each allow success with positive probability given this record**. The successful decisions may differ.

For each shift, let $q_s=\Pr[S=s\mid o]$ and let $u_s$ be the best success probability conditional on $o$ and $S=s$. Write $r_s=q_s u_s$, taking $r_s=0$ for an impossible shift. A possible shift contributes nothing if every decision fails on it.

### Proof and quantitative bound

With disclosure, the decision can depend on $s$, so the optimal success probability is $W=\sum_s r_s$. Without disclosure, a single decision can collect at most one contribution. Choosing the optimal decision for a largest contribution attains $V=\max_s r_s$. Randomization averages the success probabilities of fixed decisions and cannot increase this maximum.

Choose any maximizing shift $s^*$. For any two distinct shifts $i,j$,

$$
W-V=\sum_{s\ne s^*}r_s\ \ge\ \min(r_i,r_j).
$$

At least one of $i,j$ remains in the sum, even if several shifts tie for first place. If both contributions are positive, the difference is strictly positive. If at most one contribution is positive, its value accounts for the entire sum and $V=W$. This proves both directions. The second-largest contribution gives the strongest bound of this form.

**Example.** Suppose two shifts contribute $9/24$ and $1/24$ and all other contributions are zero. Disclosure gives $10/24$ and hiding gives $9/24$. The reduction is exactly $1/24$, even though disclosure does not guarantee success. For contributions $1-\varepsilon$ and $\varepsilon$ with $0<\varepsilon<1/2$, the reduction is $\varepsilon$. Strict improvement alone gives no fixed positive minimum across distributions.

### Averaging over observations

One such record $o$ of positive probability suffices in a finite model. At every other record the decision maker can ignore the disclosed shift, so no other record can offset this improvement. With the same record distribution in both experiments,

$$
\bar W-\bar V\ \ge\ \Pr[O=o]\min(r_i(o),r_j(o))>0.
$$

[Sixteen.v](Sixteen.v) checks the criterion in `strict_gain`, the lower bound in `two_shift_gap` and the average bound in `record_gap`. The last theorem uses joint weights that already include the probability of the record. [Checks.v](Checks.v) covers one positive contribution, a tight two-shift bound and a second record with no improvement.

**Scope.** This comparison changes only disclosure. Applying it to invalid returns requires a proof of exclusivity and two positive contributions at the same record. Observing multiple shift values across runs establishes neither premise.

## 9. Repeated and adaptive observations

The number of possible transcripts can be very large even when most outcomes are uninformative. A second bound uses the conditional observation probabilities themselves.

**Theorem 10.** Let $X$ be fixed throughout the experiment. At every history $h$ before step $i$, let $c_h(y\mid x)$ be the probability of output $y$ conditioned on the secret and history. Suppose a common per-depth upper bound satisfies

$$
\sum_y \max_x c_h(y\mid x)\le L_i.
$$

Maximize over feasible secrets at that history, or use an extended channel with a proved bound for all its rows. For optimal exact guessing before and after $t$ observations,

$$
G_0\le G_t\le\min\left(1,G_0\prod_{i=1}^t L_i\right).
$$

**Proof.** At a node, let $p_x$ be the unnormalized mass of reaching the node with secret $x$. With one observation left, the total optimum over its children satisfies

$$
\sum_y\max_x p_x c_h(y\mid x)
\le (\max_x p_x)\sum_y\max_x c_h(y\mid x).
$$

The reverse lower bound $\max_x p_x$ follows by choosing a single maximizing secret for all children and summing its normalized channel row. For more steps apply the induction hypothesis to every subtree, then the one-step inequality. History-dependent channels are permitted. A visible early stop can be represented by an output followed by deterministic padding. The distribution of the stopping decision must be included.

[Adaptive.v](Adaptive.v) checks the induction using a common positive denominator $D$ for transition probabilities. After $t$ steps the accumulated weights have an additional denominator $D^t$. The raw column caps in Coq are divided by $D$ to obtain the $L_i$ above. The resulting min-entropy loss is bounded by $\sum_i\log_2 L_i$ and by the initial min-entropy.

### Consequences for this mitigation

A known canonical terminal read has one possible output, so its factor is exactly 1. Any number of such steps contributes zero additional loss. A channel whose output distribution is independent of the secret at each fixed history also has factor 1. Neither conclusion requires independent steps. A step with at most $b$ outputs has factor at most $b$ because each conditional probability is at most one. If both transcript-count and probability bounds are available, take the smaller upper bound. Nonterminal observations require their own justified channel limits.

## 10. What the measurements establish

**Original data.** [The archived checks](../results/) used 128 process launches per fixture and build. The tcache fixture inspected the main thread and four workers. The fastbin fixture inspected the main and one worker arena, each at six nonempty checkpoints. Checks at repeated checkpoints reuse the same shift. [marginals.py](marginals.py) calculates plug-in Shannon entropy and min-entropy in bits from frequencies $\hat p_s=n_s/n$.

| Build | Group | Samples | Distinct | Peak | H(S) | H∞(S) |
|---|---|---:|---:|---:|---:|---:|
| `plaincombined` | tcache | 640 | 16 | 63/640 | 3.977 | 3.345 |
| `plaincombined` | main | 128 | 16 | 14/128 | 3.872 | 3.193 |
| `plaincombined` | worker | 128 | 16 | 14/128 | 3.877 | 3.193 |
| `combined` | tcache | 640 | 16 | 58/640 | 3.982 | 3.464 |
| `combined` | main | 128 | 16 | 16/128 | 3.853 | 3.000 |
| `combined` | worker | 128 | 16 | 18/128 | 3.777 | 2.830 |

| Build | tcache NULL checks | fastbin NULL checks |
|---|---:|---:|
| `plaincombined` | 640 | 1536 |
| `combined` | 640 | 1536 |

**Fresh validation sample.** We ran eight additional batches of 128 fresh launches of each fixture per build, alternating build order by batch. The two loaders and libraries matched the [archived hashes](../results/builds.sha256). The ordinary C build is `plaincombined`. The opt-in BMI1/BMI2 build is `combined`. Across 4,096 new launches the fixtures verified 10,240 tcache terminal values and 24,576 fastbin terminal checks. The [32 new CSV files](validation/) retain aggregate counts only. The earlier sample is excluded from the following inference.

| Build | Group | Peak | U(1) | U(2) | U(4) | U(8) | H∞ floor |
|---|---|---:|---:|---:|---:|---:|---:|
| `plaincombined` | tcache | 527/5120 | 0.1395 | 0.2216 | 0.3520 | 0.5945 | 2.841 |
| `plaincombined` | main | 77/1024 | 0.1076 | 0.1924 | 0.3486 | 0.6144 | 3.216 |
| `plaincombined` | worker | 75/1024 | 0.1053 | 0.1871 | 0.3384 | 0.6078 | 3.247 |
| `combined` | tcache | 519/5120 | 0.1377 | 0.2233 | 0.3541 | 0.5972 | 2.860 |
| `combined` | main | 82/1024 | 0.1133 | 0.2010 | 0.3587 | 0.6125 | 3.141 |
| `combined` | worker | 82/1024 | 0.1133 | 0.1978 | 0.3455 | 0.5991 | 3.141 |

**How to read this table.** $U(j)$ is a simultaneous one-sided upper confidence limit for $Q_j$ of the **shift**, under the sampling assumptions in section 11. The last column is a lower confidence limit in bits for the marginal min-entropy. For example, in the BMI tcache group the population mass of the two heaviest shift values has upper limit 0.2233. A model with at most two complete records would therefore have the same ceiling on average exact shift guessing by Theorem 8. No such two-record restriction is asserted for the allocator.

In both samples the tcache population selects one of the five fixture threads uniformly. It does not condition on a known thread role. Neither table contains a joint record of the other payload observations. The confidence limits and empirical entropies cannot be substituted for conditional entropy under the full threat model.

## 11. Proof of simultaneous confidence coverage

**Theorem 11.** Assume independent launches from a stable process distribution within each build and fixture. The 24 reported ceilings cover the six groups and four values of $j$ simultaneously with probability at least 95% over the validation sampling procedure. Dependence between groups and within a process is allowed.

**Sampling unit.** Fix a group, $j$ and a population subset $B$ of the $j$ most probable shifts. Break ties deterministically. For launch $i$, let $X_i$ be the fraction of the five tcache shifts in $B$, or the indicator for one specified arena. Then $0\le X_i\le1$ and $\mathbb E X_i=Q_j=p$. There are $n=1024$ process observations in each group. The empirical top-$j$ mass $r$ is at least the sample average for this fixed $B$, even when the empirical and population rankings differ.

**Tail bound.** For $\lambda<0$, convexity gives $e^{\lambda x}\le1-x+xe^\lambda$ on $[0,1]$. Independence, the expectation bound, and Markov's inequality give, for $0<x<p<1$,

$$
\Pr[r\le x]\le\Pr[\bar X\le x]
\le \left[e^{-\lambda x}(1-p+pe^\lambda)\right]^n.
$$

Choosing $e^\lambda=x(1-p)/(p(1-x))$ gives $\exp[-nD(x\Vert p)]$, with endpoints by continuity. Here $D(x\Vert p)=x\ln(x/p)+(1-x)\ln((1-x)/(1-p))$. This is the bounded-variable argument of [Hoeffding (1963)](https://www.tandfonline.com/doi/abs/10.1080/01621459.1963.10500830).

**Inversion.** Set $\alpha=0.05/24$. For $r<1$ let $U\ge r$ solve $nD(r\Vert U)=\ln(1/\alpha)$, and take $U=1$ when $r=1$. For fixed $r$ the divergence increases above $r$. For fixed $p$ it decreases as $x$ increases toward $p$. Thus failure $U(r)<p$ lies in the lower tail with probability at most $\alpha$. If the equation in $x$ has no lower-tail solution, failure is impossible. A union bound over 24 events gives the stated coverage. There is no extra subset selection penalty because the tail argument uses the fixed population maximizer.

**Numerical certification.** [bounds.py](bounds.py) rounds ceilings upward and verifies the tail inequality with integer powers. For $r=a/d$, $b=d-a$ and $U=u/G$, $G=10000$, it checks $ud\ge aG$ and

$$
480^{d/n}(ud)^a((G-u)d)^b\le(aG)^a(bG)^b.
$$

Here $d/n$ is 1 or 5. The program also checks each downward-rounded entropy floor by integer comparison. Independence remains a sampling assumption.

## 11A. Do the recorded shifts look uniform?

If $\Pr[S=s\mid O=o]=1/16$ for every feasible record in a given population, averaging over $o$ gives $\Pr[S=s]=1/16$. This necessary condition can be tested using the validation histograms. Passing a marginal test cannot prove conditional uniformity.

**Hypothesis and sample.** We performed a retrospective check of the same six validation groups in section 10. Each null hypothesis specifies a uniform marginal distribution on the 16 shifts in that fixture population. We use the same independent, stable process-launch assumption and $n=1024$ launches per group. Each tcache launch contributes the fraction of its five threads with a given shift. This permits arbitrary within-process dependence.

### Upper-tail calculation

For a fixed shift, the process-level observations belong to $[0,1]$ and have null mean $p=1/16$. Apply the convexity and exponential argument in section 11 with $\lambda>0$ to bound the probability that the observed share is at least $r\ge p$ by $\exp[-nD(r\Vert p)]$. At $r=p$ use the trivial bound 1.

Here $r$ is the **largest** empirical share. Under the null, any one of 16 shifts could be the maximizer. A union bound over those shifts and a Bonferroni adjustment across the six groups give the following conservative upper bound on the adjusted p-value.

$$
p_{\mathrm{adj}}\le\min\{1,\ 96\exp[-1024D(r\Vert 1/16)]\}.
$$

Unlike the lower-tail argument in section 11, this upper-tail test must account for choosing the largest observed frequency. The two statistical families are separate. [bounds.py](bounds.py) rounds each upper bound upward to six decimal places by raising the inequality to the integer power $d/n$ from section 11 and comparing integer products.

| Build | Group | Adjusted p-value upper bound |
|---|---|---:|
| `plaincombined` | tcache | 0.000541 |
| `plaincombined` | main | 1.000000 |
| `plaincombined` | worker | 1.000000 |
| `combined` | tcache | 0.001271 |
| `combined` | main | 1.000000 |
| `combined` | worker | 1.000000 |

**Interpretation.** Both tcache groups depart from exact marginal uniformity at a family-wise 5% level under these sampling assumptions. The four fastbin bounds are inconclusive. A bound of one supplies no evidence for uniformity. The p-values concern repeated samples under the uniformity hypothesis. They are neither shift-guessing probabilities nor probabilities of redirecting an allocation.

The measured tcache mixture includes five thread roles. These results should not be transferred to a different process population, thread selection, configuration or observation model without additional evidence.

## 11B. Does ASLR make the tcache shift uniform?

On a 4 KiB page system, let $J$ be the page number of the thread-local slot `&tcache`. The shift is $S=12+(J\bmod 16)$. If $J=R+c$ for a fixed page offset $c$ and $R$ is uniform modulo 16, then

$$
\Pr[S=12+j]=\Pr[R\equiv j-c\pmod{16}]=1/16
\qquad (0\le j<16).
$$

Adding a constant just permutes the residues. Even if threads are dependent, mixing uniform thread distributions with fixed weights preserves uniformity. Dependence affects the uncertainty of the estimate.

[Linux ASLR](https://docs.kernel.org/admin-guide/sysctl/kernel.html#randomize-va-space) randomizes several base addresses. Its specification gives no uniformity guarantee for the final TLS page number modulo 16. [glibc 2.39](https://github.com/bminor/glibc/blob/glibc-2.39/nptl/allocatestack.c#L299-L399) accounts for stack alignment and guard size when allocating a worker stack and placing TLS. The fixed-offset premise needs separate justification for each population.

### Fresh measurements by thread role

We ran 4,096 new processes on x86-64 Linux 7.0.0-48-generic with `randomize_va_space=2`, 4 KiB pages, an 8 MiB stack limit and GDB randomization left enabled. Each build and guard setting had eight batches of 128 launches. Both loaders and libraries matched the archived hashes. We used the [thread fixture](../tests/threads.c) with four workers and `tcache_count=1`.

Each cell shows the largest count and its share in that column. A uniform distribution assigns **6.25% to each fixed value**. The sample maximum can exceed that even under uniformity.

| Worker guard | Build | Main / 1,024 | Workers / 4,096 | All / 5,120 |
|---|---|---:|---:|---:|
| default | `plaincombined` | 79 (7.71%) | 482 (11.77%) | 549 (10.72%) |
| default | `combined` | 81 (7.91%) | 479 (11.69%) | 547 (10.68%) |
| 64 KiB | `plaincombined` | 78 (7.62%) | 593 (14.48%) | 663 (12.95%) |
| 64 KiB | `combined` | 73 (7.13%) | 584 (14.26%) | 653 (12.75%) |

**Test.** We applied section 11A assuming the 1,024 launches in each configuration were independent and identically distributed. Each launch contributes the fraction of matching threads among one, four or five threads. We adjusted for $2\times2\times3\times16=192$ comparisons within this new experiment. All 16 values appeared in every group. The adjusted p-value upper bounds were below $10^{-6}$ for workers and below $0.00012$ for all threads pooled. Each main-thread bound was 1 and inconclusive.

**Scope.** This rejects uniformity for the worker mixture in this fixture. The data leave open the cause of the deviation, the distribution of each individual worker and the behavior of other applications. Section 8A still requires conditional uniformity and a separate condition on success.

**Data.** A temporary copy of [verify.py](../tests/verify.py) checked the stopped thread's Linux TID against the process ID at `sample_ready` and counted that thread separately from the workers in both `default` and `guard64k` runs. We checked all 16 shift labels in each of the 32 batch files before aggregation. The [saved counts](role-counts.csv) pair main and worker frequencies for each value, sorted by decreasing pooled count within each configuration. These ranks omit shift labels and batch identifiers. [test_bounds.py](test_bounds.py) rechecks the table and bounds from these counts. Repeating the collection requires the same role split in the fixture.

## 12. Verification record and reproduction

The subject is the repository patch `glibc-2.39-enhanced-safe-linking.patch`. The runner checks its SHA-256 before compiling anything.

```text
36a7fcbeb9f7e334817e384783ed489e7e5b8e935e3468e45f6cb62e8df056fa
```

### Checked evidence

| Artifact | What the check establishes |
|---|---|
| Lists, Trace, Concrete | Representation, arbitrary-length legal operations and terminal-only selection |
| Atomic, Publication | Retry, removal, exclusive detachment, uniqueness and terminal erasure |
| Security, Sharp, Ambiguity, Sixteen | Decision bounds, sharp endpoints, ambiguity and the conditional 1/16 result |
| Observation, Adaptive, Checks | Covering subsets, adaptive channels and regression examples |
| terminal.smt2 | Fixed-width helper expressions, under the stated instruction semantics |

Coq 8.20.1 compiled the modules and `coqchk` rechecked them. Each of 57 selected `Print Assumptions` outputs reported a closed global context. Explicit premises remain in the theorems. Z3 4.13.3 found feasible premises and unsatisfiable negations for all 12 properties. Q01–03 cover shifts and XOR, Q04–08 selectors and cache operations, and Q09–12 fastbin representation, stopping and round trips.

The [extracted C tests](../tests/unit.sh) passed for both builds, including 8,448 tcache removals per build, the full 16-bit selector range, refill boundaries and fastbin links. The harness counted 23/24 and 29/32 executable lines in `helpers.h` and 9/9 in each `links.h`. The nine Python tests cover the archived and new tables, invalid inputs, confidence inversion and uniformity bounds. No allocator code or benchmark workload was changed.

### Commands from the repository root

```bash
security/verify.sh
security/verify.sh /path/to/glibc-2.39/malloc/malloc.c
security/replicate.sh /path/to/private-builds new-counts
python3 -B security/bounds.py new-counts
```

The first command checks the proofs and saved data with Bash, Python 3.11+, Coq and Z3. The second also needs the pristine source, GCC, GCC 13, gcov-13, patch and a CPU with BMI1/BMI2. The optional replication command needs GDB with Python, GCC 13, matching private builds named `combined` and `plaincombined`, and a new output path. It checks binary hashes before using the existing fixtures.

**Outstanding obligations.** A full allocator result would require a refinement proof from the compiled C paths, justified concurrency and lifetime contracts, a joint model of allowed observations and an implementation-specific bound on the success support of a single decision. None follows from the shift count or performance results.
