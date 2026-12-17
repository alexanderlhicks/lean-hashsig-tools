import HashSigTools.Fast.Eight

namespace FastKeccak.Eight

@[inline] def firstThreeWide (w : Wide) : Wide :=
  interleave ((unpack w).map firstThree)

-- Keep the projection inside the final group so Lean can remove unused outputs.
set_option maxRecDepth 32768 in
@[noinline] def finishThree (w : Wide) (r0 r1 r2 r3 r4 r5 r6 r7 : UInt64) : Wide :=
  let w := wideRounds w r0 r1 r2 r3
  let w := pairRounds w r4 r5
  firstThreeWide (round8 (round8 w r6) r7)

@[inline] def permuteWideThree (w : Wide) : Wide :=
  let w := eightRounds w
    0x0000000000000001 0x0000000000008082 0x800000000000808A 0x8000000080008000
    0x000000000000808B 0x0000000080000001 0x8000000080008081 0x8000000000008009
  let w := eightRounds w
    0x000000000000008A 0x0000000000000088 0x0000000080008009 0x000000008000000A
    0x000000008000808B 0x800000000000008B 0x8000000000008089 0x8000000000008003
  finishThree w
    0x8000000000008002 0x8000000000000080 0x000000000000800A 0x800000008000000A
    0x8000000080008081 0x8000000000008080 0x0000000080000001 0x8000000080008008

theorem permuteWideThree_eq (w : Wide) :
    permuteWideThree w = firstThreeWide (permuteWide w) := rfl

end FastKeccak.Eight
