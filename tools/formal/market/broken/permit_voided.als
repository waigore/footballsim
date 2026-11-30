module market_broken_permit_voided

// Broken variant: the permit is treated as a validator that voids a refused
// deal, so a non-EU signing under the floor lands `failed` for permit instead
// of signing ineligible. The model must produce a counterexample for
// C-PERMIT-04 (no deal is refused for permit).

enum DealState { Proposed, Agreed, Signed, Failed }
enum YesNo { Yes, No }

sig Permit {
  pRating: one Int,
  pFloor: one Int,
  pNonEu: one YesNo
}

sig Deal { state: one DealState, permitFail: one YesNo }

fact someRefusedDeal { some d: Deal | d.permitFail = Yes }

// C-PERMIT-04
assert C_PERMIT_04 { no d: Deal | d.permitFail = Yes and d.state = Failed }

check C_PERMIT_04 for 3 Deal, 3 Permit, 4 Int
