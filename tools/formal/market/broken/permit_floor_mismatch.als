module market_broken_permit_floor_mismatch
enum YesNo { Yes, No }
sig Permit { pRating: one Int, pFloor: one Int, pNonEu: one YesNo, pIneligible: one YesNo }
fact bad { some p: Permit | p.pIneligible = Yes iff not
  (p.pNonEu = Yes and p.pFloor > 0 and p.pRating < p.pFloor) }
assert C_PERMIT_01 {
  all p: Permit | p.pIneligible = Yes iff
    (p.pNonEu = Yes and p.pFloor > 0 and p.pRating < p.pFloor)
}
check C_PERMIT_01 for 3 Permit, 4 Int
