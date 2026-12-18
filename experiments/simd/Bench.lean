import HashSigTools.Fast.Chain8
import ProjectFour
import ProjectEight

open FastKeccak

@[inline] def fourWith (f : Wide → Wide) (ts : Four Packed) (xs : Four Node20) : Four Node20 :=
  let step := fun (vs : Four Node20) (i : Nat) ↦
    let bs := Chain8.blocks ts vs i
    Chain20.digests (f (interleave bs.a bs.b bs.c bs.d))
  step (step (step xs 0) 1) 2

@[inline] def eightWith (f : Eight.Wide → Eight.Wide) (ts : Eight Packed) (xs : Eight Node20) : Eight Node20 :=
  let step := fun (vs : Eight Node20) (i : Nat) ↦
    Chain8.digests (f (Eight.interleave ⟨Chain8.blocks ts.lo vs.lo i, Chain8.blocks ts.hi vs.hi i⟩))
  step (step (step xs 0) 1) 2

/-- The chain index's big-endian bytes are input bytes 34–37, bits 16–47 of lane 4. -/
@[inline] def chainTemplate (header : Packed) (i : Nat) : Packed :=
  let w := i.toUInt32
  { header with a04 := header.a04 ||| ((w >>> 24).toUInt8.toUInt64 <<< 16) |||
      ((w >>> 16).toUInt8.toUInt64 <<< 24) ||| ((w >>> 8).toUInt8.toUInt64 <<< 32) |||
      (w.toUInt8.toUInt64 <<< 40) }

@[inline] def withKernels (f : Wide → Wide) (g : Eight.Wide → Eight.Wide) (useEight : Bool)
    (header : Packed) (j : Nat) (xs : Eight Node20) : Eight Node20 :=
  let left := Chain8.templates (chainTemplate header) j
  let right := Chain8.templates (chainTemplate header) (j + 4)
  if useEight then eightWith g ⟨left, right⟩ xs
  else ⟨fourWith f left xs.lo, fourWith f right xs.hi⟩

def full := withKernels permuteWide Eight.permuteWide
def short := withKernels permuteWideThree Eight.permuteWideThree

theorem short_eq_full (useEight : Bool) (header : Packed) (j : Nat) (xs : Eight Node20) :
    short useEight header j xs = full useEight header j xs := by
  cases useEight <;> rfl

/-- At the configured width the benchmark computes the library's three-step chain batch. -/
theorem short_eq_batch8 (header : Packed) (j : Nat) (xs : Eight Node20) :
    short Chain8.eightChains header j xs = Chain8.batch8 (chainTemplate header) 3 j xs := by
  rw [short_eq_full]
  unfold full withKernels Chain8.batch8
  split <;> rfl

private def median (samples : Array Nat) : Float :=
  (samples.qsort (· < ·))[samples.size / 2]!.toFloat / 1000

private def time {α : Type} (action : Unit → α) : IO (α × Nat) := do
  let start ← IO.monoNanosNow
  let result := action ()
  let finish ← IO.monoNanosNow
  return (result, finish - start)

private def timePair {α : Type} (i : Nat) (left right : Unit → α) :
    IO ((α × Nat) × (α × Nat)) := do
  if i % 2 == 0 then
    let x ← time left
    let y ← time right
    return (x, y)
  else
    let y ← time right
    let x ← time left
    return (x, y)

private def chainLoop (endpoints : Nat → Eight Node20 → Eight Node20)
    (seed : Packed) (count : Nat) : Eight Node20 := Id.run do
  let mut x : Eight Node20 :=
    ⟨ShakeChains.unpackFour seed.a00 seed.a01 seed.a02 seed.a03 seed.a04 seed.a05 seed.a06 seed.a07
      seed.a08 seed.a09,
     ShakeChains.unpackFour seed.a10 seed.a11 seed.a12 seed.a13 seed.a14 seed.a15 seed.a16 seed.a17
      seed.a18 seed.a19⟩
  for i in [:count] do
    x := endpoints (8 * (i % 5)) x
  return x

/-- Feed each group back as the next eight inputs, cycling through all 40
chain addresses. Compare every prefix of the first cycle before timing. -/
private def benchChains (useEight : Bool) : IO Unit := do
  -- Public seed 00..13 (hex), zero address and leaf index.
  let header := { pack (Vector.replicate 25 0) with
    a00 := 0x0706050403020100, a01 := 0x0f0e0d0c0b0a0908, a02 := 0x13121110 }
  let baseline := chainLoop (full useEight header)
  let projected := chainLoop (short useEight header)
  let check := fun a b ↦ do
    unless [a.lo.a, a.lo.b, a.lo.c, a.lo.d, a.hi.a, a.hi.b, a.hi.c, a.hi.d].map Compression.writeNode ==
        [b.lo.a, b.lo.b, b.lo.c, b.lo.d, b.hi.a, b.hi.b, b.hi.c, b.hi.d].map Compression.writeNode do
      throw (IO.userError "WOTS chain mismatch")
  let seed := permute header
  for n in [1:6] do
    check (baseline seed n) (projected seed n)
  let count := 5 * 32
  let mut oldTimes := #[]
  let mut newTimes := #[]
  for i in [:101] do
    let start := { seed with a00 := i.toUInt64 }
    let ((a, t), (b, u)) ← timePair i (fun _ ↦ baseline start count) (fun _ ↦ projected start count)
    check a b
    if i > 0 then
      oldTimes := oldTimes.push t
      newTimes := newTimes.push u
  let width := if useEight then 8 else 4
  IO.println s!"{width}-way, {count * 8} chains, full {median oldTimes} µs, three lanes {median newTimes} µs"

def main : IO Unit := do
  benchChains false
  benchChains true
