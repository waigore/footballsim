module market_broken_deal_signed_no_event
enum DealState { Proposed, Agreed, Signed, Failed }
sig Event { state: one DealState }
sig Deal { state: one DealState, events: set Event }
fact bad { some d: Deal | d.state = Signed and no e: d.events | e.state = Signed }
assert C_DEAL_02 {
  all d: Deal | d.state = Signed implies some e: d.events | e.state = Signed
}
check C_DEAL_02 for 3 Deal, 3 Event
