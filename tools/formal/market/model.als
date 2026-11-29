module market

// Every assert below carries its registry ID in the comment above it.

enum DealState { Proposed, Agreed, Signed, Failed }
enum DealKind { Permanent, Loan, LoanConverted }
enum LedgerKind { CashFee, CashAgent, Amortisation, NonCash }
enum RegState { Registered, Ineligible }
enum ForceCheck { WindowCheck, ClubCheck, Terms, Consent, Cash, Wage, Ffp, List }
enum YesNo { Yes, No }
enum GateCode { GateOk, GateArrears }
enum PrizeShape { LeaguePlace, CupRound, CupChampion, UefaPlace, UefaWin, UefaRound }

// The wage and arrears facts sit on their own small signatures, so the deal
// commands keep the universe they were proved at. A Wallet carries the money
// a month can leave red; a WageBook the bill a month posts and its ceiling.
sig Wallet { cash: one Int, inArrears: one YesNo, exempt: one YesNo, gate: one GateCode }

// A PrizeBook is one paying event: the shape it belongs to, the clubs the shape
// names, and the one prize line each of them is booked. A TV twin (a commercial
// row for the same competition) is a second column so the negative fact is
// checkable.
sig PrizeBook {
  shape: one PrizeShape,
  named: set Club,
  lines: named -> set Int,
  twins: set Club
}

sig WageBook {
  annual: one Int,
  monthly: one Int,
  budget: one Int,
  signingAnnual: lone Int,
  replaced: one Int
}

sig OverrideStamp { book: one WageBook }

sig Club {}
sig Season {}
sig Player { club: one Club }

sig Deal {
  buyer: one Club,
  seller: one Club,
  player: one Player,
  state: one DealState,
  kind: one DealKind,
  fee: one Int,
  years: one Int,
  amortised: one Int,
  moneyPosts: one Int,
  windowOpen: one YesNo,
  disposedIn: lone Season,
  forced: lone ForceStamp,
  slices: set Slice,
  rows: set Row,
  events: set Event,
  registration: lone Registration
}

sig ForceStamp { overrides: set ForceCheck }

sig Slice {
  deal: one Deal,
  season: one Season,
  amount: one Int,
  posted: one YesNo
}

sig Row {
  club: one Club,
  kind: one LedgerKind,
  amount: one Int,
  movesCash: one YesNo,
  deal: lone Deal
}

sig Event { deal: one Deal, state: one DealState }

sig Registration { club: one Club, state: one RegState }

sig Rollback { preTotal: one Int, postTotal: one Int }

fact populated {
  some d: Deal | d.fee > 0 and d.years > 0
  some r: Row | r.kind in CashFee + CashAgent
  some Rollback
}

// C-MONEY-01
fact money01 {
  all r: Row |
    ((r.movesCash = Yes) iff (r.kind in CashFee + CashAgent)) and
    ((r.kind = Amortisation) implies r.amount >= 0)
}

// C-MONEY-02
fact money02 {
  all r: Row | r.movesCash = Yes implies
    (some r.deal and r.deal.state = Signed and some e: r.deal.events | e.state = Signed)
}

// C-MONEY-03
fact money03 { all b: Rollback | b.preTotal = b.postTotal }

// C-AMORT-01
fact amort01 {
  all d: Deal | d.fee > 0 and d.years > 0 implies
    (#d.slices = d.years and d.amortised = d.fee)
}

// C-AMORT-03
fact amort03 {
  all d: Deal | some d.disposedIn implies no s: d.slices | s.season = d.disposedIn
}

// C-DEAL-02
fact deal02 {
  all d: Deal | d.state = Signed implies some e: d.events | e.state = Signed
}

// C-FORCE-01
fact force01 {
  all d: Deal | some d.forced implies d.windowOpen = Yes
}

// C-FORCE-02
fact force02 {
  all f: ForceStamp | f.overrides in Consent + Cash + Wage + Ffp + List
}

// C-FORCE-03
fact force03 {
  all d: Deal | some d.forced and List in d.forced.overrides implies
    (d.state = Signed and some d.registration and d.registration.state = Ineligible)
}

// C-OBLIG-01
fact oblig01 {
  all d: Deal | d.kind = LoanConverted implies (d.moneyPosts = 1 and d.state = Signed)
}

// C-LOAN-02
fact loan02 {
  all d: Deal | d.kind = LoanConverted implies (d.amortised = d.fee and #d.slices = d.years)
}

// C-WAGE-01
fact wage01 {
  all b: WageBook | some b.signingAnnual implies
    (sub[b.signingAnnual, b.replaced] <= b.budget)
}

// C-WAGE-02
fact wage02 {
  all o: OverrideStamp | sub[o.book.signingAnnual, o.book.replaced] > o.book.budget
}

// C-WAGE-03
fact wage03 {
  all b: WageBook | b.monthly > 0 implies
    (b.annual >= mul[b.monthly, 12] and b.annual < plus[mul[b.monthly, 12], 12])
}

// C-ARREARS-01
fact arrears01 { all w: Wallet | (w.inArrears = Yes) iff (w.cash < 0) }

// C-ARREARS-02
fact arrears02 {
  all w: Wallet | w.inArrears = Yes implies (w.gate = GateArrears or w.exempt = Yes)
}

// C-PRIZE-01
fact prize01 {
  all b: PrizeBook | all c: b.named | one b.lines[c]
}

// C-PRIZE-02
fact prize02 {
  all b: PrizeBook | no b.twins
}

// C-WAGE-01
assert C_WAGE_01 {
  all b: WageBook | some b.signingAnnual implies
    (sub[b.signingAnnual, b.replaced] <= b.budget)
}

// C-WAGE-02
assert C_WAGE_02 {
  all o: OverrideStamp | sub[o.book.signingAnnual, o.book.replaced] > o.book.budget
}

// C-WAGE-03
assert C_WAGE_03 {
  all b: WageBook | b.monthly > 0 implies
    (b.annual >= mul[b.monthly, 12] and b.annual < plus[mul[b.monthly, 12], 12])
}

// C-ARREARS-01
assert C_ARREARS_01 { all w: Wallet | (w.inArrears = Yes) iff (w.cash < 0) }

// C-ARREARS-02
assert C_ARREARS_02 {
  all w: Wallet | w.inArrears = Yes implies (w.gate = GateArrears or w.exempt = Yes)
}

// C-PRIZE-01
assert C_PRIZE_01 {
  all b: PrizeBook | all c: b.named | one b.lines[c]
}

// C-PRIZE-02
assert C_PRIZE_02 { all b: PrizeBook | no b.twins }

// C-MONEY-01
assert C_MONEY_01 {
  all r: Row |
    ((r.movesCash = Yes) iff (r.kind in CashFee + CashAgent)) and
    ((r.kind = Amortisation) implies r.amount >= 0)
}

// C-MONEY-02
assert C_MONEY_02 {
  all r: Row | r.movesCash = Yes implies
    (some r.deal and r.deal.state = Signed and some e: r.deal.events | e.state = Signed)
}

// C-MONEY-03
assert C_MONEY_03 { all b: Rollback | b.preTotal = b.postTotal }

// C-AMORT-01
assert C_AMORT_01 {
  all d: Deal | d.fee > 0 and d.years > 0 implies
    (#d.slices = d.years and d.amortised = d.fee)
}

// C-AMORT-03
assert C_AMORT_03 {
  all d: Deal | some d.disposedIn implies no s: d.slices | s.season = d.disposedIn
}

// C-DEAL-02
assert C_DEAL_02 {
  all d: Deal | d.state = Signed implies some e: d.events | e.state = Signed
}

// C-FORCE-01
assert C_FORCE_01 { all d: Deal | some d.forced implies d.windowOpen = Yes }

// C-FORCE-02
assert C_FORCE_02 {
  all f: ForceStamp | f.overrides in Consent + Cash + Wage + Ffp + List
}

// C-FORCE-03
assert C_FORCE_03 {
  all d: Deal | some d.forced and List in d.forced.overrides implies
    (d.state = Signed and some d.registration and d.registration.state = Ineligible)
}

// C-OBLIG-01
assert C_OBLIG_01 {
  all d: Deal | d.kind = LoanConverted implies (d.moneyPosts = 1 and d.state = Signed)
}

// C-LOAN-02
assert C_LOAN_02 {
  all d: Deal | d.kind = LoanConverted implies (d.amortised = d.fee and #d.slices = d.years)
}

check C_MONEY_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_MONEY_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_MONEY_03 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_AMORT_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_AMORT_03 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_DEAL_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_FORCE_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_FORCE_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_FORCE_03 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_OBLIG_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
check C_LOAN_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int

check C_WAGE_01 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 3 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 4 Int
check C_WAGE_02 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 3 WageBook, 0 Wallet, 3 OverrideStamp, 0 PrizeBook, 4 Int
check C_WAGE_03 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 3 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 4 Int
check C_ARREARS_01 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 3 Wallet, 0 OverrideStamp, 0 PrizeBook, 4 Int
check C_ARREARS_02 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 3 Wallet, 0 OverrideStamp, 0 PrizeBook, 4 Int
check C_PRIZE_01 for 0 Deal, 3 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 3 PrizeBook, 3 Int
check C_PRIZE_02 for 0 Deal, 3 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 3 PrizeBook, 3 Int

run sanity { } for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration,
  2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 8 Int
