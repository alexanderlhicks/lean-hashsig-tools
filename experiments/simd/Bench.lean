import HashSigTools.Fast.Leaf8
import ProjectFour
import ProjectEight

open FastKeccak

@[inline] def fourWith (f : Wide → Wide) (ts : Four Packed) (xs : Four Node18) : Four Node18 :=
  let step := fun (vs : Four Node18) (i : Nat) ↦
    let bs := Chain8.blocks ts vs i
    Chain18.digests (f (interleave bs.a bs.b bs.c bs.d))
  step (step (step xs 0) 1) 2

@[inline] def eightWith (f : Eight.Wide → Eight.Wide) (ts : Eight Packed) (xs : Eight Node18) : Eight Node18 :=
  let step := fun (vs : Eight Node18) (i : Nat) ↦
    Chain8.digests (f (Eight.interleave ⟨Chain8.blocks ts.lo vs.lo i, Chain8.blocks ts.hi vs.hi i⟩))
  step (step (step xs 0) 1) 2

@[inline] def withKernels (f : Wide → Wide) (g : Eight.Wide → Eight.Wide) (useEight : Bool)
    (header : Packed) (j : Nat) (lo hi : Four Node18) : Packed :=
  let t := fun i ↦ { header with a04 := Chain18.addressWord i }
  let left := Chain8.templates t j
  let right := Chain8.templates t (j + 4)
  if useEight then
    Leaf8.packEndpoints (eightWith g ⟨left, right⟩ ⟨lo, hi⟩)
  else
    Leaf8.packEndpoints ⟨fourWith f left lo, fourWith f right hi⟩

def full := withKernels permuteWide Eight.permuteWide
def short := withKernels permuteWideThree Eight.permuteWideThree

theorem short_eq_full (useEight : Bool) (header : Packed) (j : Nat) (lo hi : Four Node18) :
    short useEight header j lo hi = full useEight header j lo hi := by
  cases useEight <;> rfl

/-- At the configured width the benchmark computes the library's WOTS endpoints. -/
theorem short_eq_endpoints (header : Packed) (j : Nat) (lo hi : Four Node18) :
    short Chain8.eightChains header j lo hi =
      Leaf8.endpoints8 (fun i ↦ { header with a04 := Chain18.addressWord i }) 3 j lo hi := by
  rw [short_eq_full]
  unfold full withKernels Leaf8.endpoints8 Chain8.batch8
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

private def chainLoop (endpoints : Nat → Four Node18 → Four Node18 → Packed)
    (seed : Packed) (count : Nat) : Packed := Id.run do
  let mut x := seed
  for i in [:count] do
    let lo := ShakeChains.unpackFour x.a00 x.a01 x.a02 x.a03 x.a04 x.a05 x.a06 x.a07 x.a08
    let hi := ShakeChains.unpackFour x.a09 x.a10 x.a11 x.a12 x.a13 x.a14 x.a15 x.a16 x.a17
    x := endpoints (8 * (i % 9)) lo hi
  return x

/-- Feed each group back as the next eight inputs, cycling through all 72
chain addresses. Compare every prefix of the first cycle before timing. -/
private def benchChains (useEight : Bool) : IO Unit := do
  -- Public seed 00..11 (hex), zero address and leaf index.
  let header := { pack (Vector.replicate 25 0) with
    a00 := 0x0706050403020100, a01 := 0x0f0e0d0c0b0a0908, a02 := 0x1110 }
  let baseline := chainLoop (full useEight header)
  let projected := chainLoop (short useEight header)
  let check := fun a b ↦ do
    unless unpack a == unpack b do throw (IO.userError "WOTS chain mismatch")
  let seed := permute header
  for n in [1:10] do
    check (baseline seed n) (projected seed n)
  let count := 9 * 32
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
