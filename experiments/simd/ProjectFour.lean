import HashSigTools.Fast.Four

namespace FastKeccak

@[inline] def firstThreeWide (w : Wide) : Wide :=
  interleave (firstThree (get0 w)) (firstThree (get1 w))
    (firstThree (get2 w)) (firstThree (get3 w))

-- Keep the projection inside the final group so Lean can remove unused outputs.
@[noinline] def finishThree (w : Wide) (r0 r1 r2 r3 : UInt64) : Wide :=
  let w := pairRounds w r0 r1
  firstThreeWide (round4 (round4 w r2) r3)

@[inline] def permuteWideThree (w : Wide) : Wide :=
  let w := wideRounds w 0x0000000000000001 0x0000000000008082 0x800000000000808A 0x8000000080008000
  let w := wideRounds w 0x000000000000808B 0x0000000080000001 0x8000000080008081 0x8000000000008009
  let w := wideRounds w 0x000000000000008A 0x0000000000000088 0x0000000080008009 0x000000008000000A
  let w := wideRounds w 0x000000008000808B 0x800000000000008B 0x8000000000008089 0x8000000000008003
  let w := wideRounds w 0x8000000000008002 0x8000000000000080 0x000000000000800A 0x800000008000000A
  finishThree w 0x8000000080008081 0x8000000000008080 0x0000000080000001 0x8000000080008008

theorem permuteWideThree_eq (w : Wide) :
    permuteWideThree w = firstThreeWide (permuteWide w) := rfl

end FastKeccak
