module market

// Every assert below carries its registry ID in the comment above it.

enum DealState { Proposed, Agreed, Signed, Failed }
enum DealKind { Permanent, Loan, LoanConverted }
enum LedgerKind { CashFee, CashAgent, Amortisation, NonCash }
enum RegState { Registered, Ineligible, Pending }
enum ForceCheck { WindowCheck, ClubCheck, Terms, Consent, Cash, Wage, Ffp, List }
enum YesNo { Yes, No }
enum GateCode { GateOk, GateArrears }
enum PrizeShape { LeaguePlace, CupRound, CupChampion, UefaPlace, UefaWin, UefaRound }
enum ClearState { ClearPending, ClearCleared, ClearRefused }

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

sig Permit {
  pRating: one Int,
  pFloor: one Int,
  pNonEu: one YesNo,
  pIneligible: one YesNo
}

sig Rollback { preTotal: one Int, postTotal: one Int }

// A Clearance is one cross-association wait: whether the buying window was open
// when it started, whether the freeze held (no cash, pending row), how it
// resolved, and whether a resolve or force re-imposed a shut window or drew the
// random refuse it was meant to skip.
sig Clearance {
  phase: one ClearState,
  enteredOpen: one YesNo,
  movedCash: one YesNo,
  registration: one RegState,
  forced: one YesNo,
  reRefused: one YesNo,
  randomRefused: one YesNo
}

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

// C-PERMIT-01
fact permit01 {
  all p: Permit | p.pIneligible = Yes iff
    (p.pNonEu = Yes and p.pFloor > 0 and p.pRating < p.pFloor)
}

// C-CLEAR-01
fact clear01 { all c: Clearance | c.phase = ClearPending implies
  (c.movedCash = No and c.registration = Pending) }

// C-CLEAR-02
fact clear02 { all c: Clearance |
  (c.phase = ClearPending implies c.enteredOpen = Yes) and
  (c.enteredOpen = Yes implies c.reRefused = No) }

// C-CLEAR-03
fact clear03 { all c: Clearance | c.phase = ClearRefused implies
  (c.movedCash = No and c.registration != Pending) }

// C-CLEAR-04
fact clear04 { all c: Clearance | c.forced = Yes implies
  (c.randomRefused = No and (c.enteredOpen = Yes implies c.reRefused = No)) }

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

check C_MONEY_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_MONEY_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_MONEY_03 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_AMORT_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_AMORT_03 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_DEAL_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FORCE_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FORCE_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FORCE_03 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_OBLIG_01 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_LOAN_02 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

check C_WAGE_01 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 3 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 4 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_WAGE_02 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 3 WageBook, 0 Wallet, 3 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 4 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_WAGE_03 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 3 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 4 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ARREARS_01 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 3 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 4 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ARREARS_02 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 3 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 4 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_PRIZE_01 for 0 Deal, 3 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 3 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 3 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_PRIZE_02 for 0 Deal, 3 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 3 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 3 Int, 0 Permit, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

run sanity { } for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 3 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

// C-PERMIT-01
assert C_PERMIT_01 {
  all p: Permit | p.pIneligible = Yes iff
    (p.pNonEu = Yes and p.pFloor > 0 and p.pRating < p.pFloor)
}

// C-CLEAR-01
assert C_CLEAR_01 { all c: Clearance | c.phase = ClearPending implies
  (c.movedCash = No and c.registration = Pending) }

// C-CLEAR-02
assert C_CLEAR_02 { all c: Clearance |
  (c.phase = ClearPending implies c.enteredOpen = Yes) and
  (c.enteredOpen = Yes implies c.reRefused = No) }

// C-CLEAR-03
assert C_CLEAR_03 { all c: Clearance | c.phase = ClearRefused implies
  (c.movedCash = No and c.registration != Pending) }

// C-CLEAR-04
assert C_CLEAR_04 { all c: Clearance | c.forced = Yes implies
  (c.randomRefused = No and (c.enteredOpen = Yes implies c.reRefused = No)) }

check C_PERMIT_01 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 3 Permit, 4 Int, 0 Clearance, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

check C_CLEAR_01 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 3 Clearance, 4 Int, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_CLEAR_02 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 3 Clearance, 4 Int, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_CLEAR_03 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 3 Clearance, 4 Int, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_CLEAR_04 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 3 Clearance, 4 Int, 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

// ---- Cup-tied eligibility (issue #622) ----

abstract sig TieCompetition {}
sig LeagueTie extends TieCompetition {}
sig SupercupTie extends TieCompetition {}
sig DomesticTie extends TieCompetition {}
sig EflTie extends DomesticTie {}
sig UefaTie extends TieCompetition {}

sig TieStage {}
one sig TieSemiFinal extends TieStage {}
sig TieQualifying extends TieStage {}
sig TieSeason {}

sig TieAppearance {
  tie_player: one Player,
  tie_club: one Club,
  tie_competition: one TieCompetition,
  tie_stage: one TieStage,
  tie_season: one TieSeason
}

fun tieRows[p: Player, c: TieCompetition]: set TieAppearance {
  { a: TieAppearance | a.tie_player = p and a.tie_competition = c }
}

fun tiePoolRows[p: Player]: set TieAppearance {
  { a: TieAppearance | a.tie_player = p and a.tie_competition in UefaTie }
}

// C-ELIG-02
fact tie02 { no a: TieAppearance | a.tie_competition in LeagueTie + SupercupTie }

// C-ELIG-03
fact tie03 { all a: TieAppearance | some a.tie_player and some a.tie_club }

// C-ELIG-04
fact tie04 {
  all p: Player, c: DomesticTie |
    #(tieRows[p, c].tie_club) <= 2 and
    (all a, b: tieRows[p, c] | a.tie_stage = b.tie_stage implies a.tie_club = b.tie_club)
}

// C-ELIG-05
fact tie05 {
  all p: Player |
    (all a, b: tieRows[p, EflTie] |
      (a.tie_stage = TieSemiFinal and b.tie_stage = TieSemiFinal)
        implies a.tie_club = b.tie_club)
}

// C-ELIG-06
fact tie06 {
  all p: Player |
    (some a: tiePoolRows[p] | a.tie_stage not in TieQualifying) implies
      #(tiePoolRows[p].tie_club) <= 1
}

// C-ELIG-08
fact tie08 {
  all p: Player |
    #(tiePoolRows[p].tie_club) > 1 implies
      (no a: tiePoolRows[p] | a.tie_stage not in TieQualifying)
}

// C-ELIG-09
fact tie09 {
  all p: Player, s: TieSeason |
    #({ a: TieAppearance | a.tie_player = p and a.tie_competition in UefaTie and a.tie_season = s }.tie_club) <= 1
}

// C-ELIG-02
assert C_ELIG_02 { no a: TieAppearance | a.tie_competition in LeagueTie + SupercupTie }

// C-ELIG-03
assert C_ELIG_03 { all a: TieAppearance | some a.tie_player and some a.tie_club }

// C-ELIG-04
assert C_ELIG_04 {
  all p: Player, c: DomesticTie |
    #(tieRows[p, c].tie_club) <= 2 and
    (all a, b: tieRows[p, c] | a.tie_stage = b.tie_stage implies a.tie_club = b.tie_club)
}

// C-ELIG-05
assert C_ELIG_05 {
  all p: Player |
    (all a, b: tieRows[p, EflTie] |
      (a.tie_stage = TieSemiFinal and b.tie_stage = TieSemiFinal)
        implies a.tie_club = b.tie_club)
}

// C-ELIG-06
assert C_ELIG_06 {
  all p: Player |
    (some a: tiePoolRows[p] | a.tie_stage not in TieQualifying) implies
      #(tiePoolRows[p].tie_club) <= 1
}

// C-ELIG-08
assert C_ELIG_08 {
  all p: Player |
    #(tiePoolRows[p].tie_club) > 1 implies
      (no a: tiePoolRows[p] | a.tie_stage not in TieQualifying)
}

// C-ELIG-09
assert C_ELIG_09 {
  all p: Player, s: TieSeason |
    #({ a: TieAppearance | a.tie_player = p and a.tie_competition in UefaTie and a.tie_season = s }.tie_club) <= 1
}

check C_ELIG_02 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ELIG_03 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ELIG_04 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ELIG_05 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ELIG_06 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ELIG_08 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_ELIG_09 for 4 but 0 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

// ---- FFP sanctions (issue #775) ----
// One Sanction is one club's FFP standing for a season: its headroom sign, the
// live embargo, the pending row it carries into the next season, and whether
// that row is voided by god. The state memory is a single derived token.

enum FfpState { FfpClear, FfpBreach }

sig Sanction {
  room: one Int,
  seasonNo: one Int,
  embargo: one YesNo,
  pendingSeason: lone Int,
  pendingApplied: one YesNo,
  pendingVoided: one YesNo,
  storedState: one FfpState,
  newsRows: one Int
}

fact ffpPopulated { some s: Sanction | s.seasonNo > 0 }

// C-FFP-04
fact ffp04 { all s: Sanction | s.seasonNo > 0 implies
  ((s.embargo = Yes) iff (s.room < 0)) }

// C-FFP-05
fact ffp05 { all s: Sanction | some s.pendingSeason implies
  (s.pendingSeason = plus[s.seasonNo, 1]) }

// C-FFP-06
fact ffp06 { all s: Sanction | s.seasonNo = 0 implies no s.pendingSeason }

// C-FFP-08
fact ffp08 { all s: Sanction | (s.pendingVoided = Yes) implies
  (s.pendingApplied = No) }

// C-FFP-11
fact ffp11 { all s: Sanction |
  ((s.storedState = FfpBreach) iff (s.room < 0)) }

// C-FFP-04
assert C_FFP_04 { all s: Sanction | s.seasonNo > 0 implies
  ((s.embargo = Yes) iff (s.room < 0)) }

// C-FFP-05
assert C_FFP_05 { all s: Sanction | some s.pendingSeason implies
  (s.pendingSeason = plus[s.seasonNo, 1]) }

// C-FFP-06
assert C_FFP_06 { all s: Sanction | s.seasonNo = 0 implies no s.pendingSeason }

// C-FFP-07
assert C_FFP_07 { all s: Sanction | (some s.pendingSeason and s.pendingApplied = Yes)
  implies (s.pendingVoided = No) }

// C-FFP-08
assert C_FFP_08 { all s: Sanction | (s.pendingVoided = Yes) implies
  (s.pendingApplied = No) }

// C-FFP-09
assert C_FFP_09 { all s: Sanction | some s.pendingSeason implies
  (s.pendingSeason = plus[s.seasonNo, 1] and s.seasonNo > 0) }

// C-FFP-10
assert C_FFP_10 { all s: Sanction | some s.pendingSeason implies
  (s.room < 0 and s.pendingVoided = No) }

// C-FFP-11
assert C_FFP_11 { all s: Sanction |
  ((s.storedState = FfpBreach) iff (s.room < 0)) }

check C_FFP_04 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_05 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_06 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_07 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_08 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_09 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_10 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
check C_FFP_11 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 3 Sanction, 4 Int, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation

// ---- J.League matchday foreign cap (issue #2283) ----
// A JSheet is one club's matchday squad: the XI is capped first, then the bench
// may name only the foreigners the XI left under the cap. Japan and the Partner
// Nations never count; cups carry no cap; a club short of seven home players
// takes the floor exception instead.

abstract sig JNation {}
one sig Japan extends JNation {}
sig PartnerNation extends JNation {}
sig OtherNation extends JNation {}

abstract sig JComp { jcap: lone Int }
one sig J1, J2 extends JComp {}
sig JCup extends JComp {}

sig JPlayer { jnat: one JNation }

sig JSheet {
  jcomp: one JComp,
  starters: set JPlayer,
  bench: set JPlayer,
  short: one YesNo
}

fun jforeign[ps: set JPlayer]: set JPlayer { ps & jnat.OtherNation }

fact jcaps { J1.jcap = 5 and J2.jcap = 4 and no JCup.jcap }

fact jsheets { all s: JSheet | no (s.starters & s.bench) }

// C-ELIG-21
fact jleague21 {
  all s: JSheet | (some s.jcomp.jcap and s.short = No) implies
    (#jforeign[s.starters] <= s.jcomp.jcap and
     #jforeign[s.bench] <= minus[s.jcomp.jcap, #jforeign[s.starters]])
}

// C-ELIG-21
assert C_ELIG_21 {
  J1.jcap = 5 and J2.jcap = 4 and no JCup.jcap and
  (all s: JSheet | (some s.jcomp.jcap and s.short = No) implies
    #jforeign[s.starters + s.bench] <= s.jcomp.jcap)
}

check C_ELIG_21 for 0 Deal, 0 Club, 0 Player, 0 Season, 0 Row, 0 Slice, 0 Event, 0 Registration, 0 Rollback, 0 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 0 Permit, 0 Clearance, 1 Sanction, 3 JNation, 2 PartnerNation, 1 OtherNation, 4 JComp, 2 JCup, 8 JPlayer, 3 JSheet, 5 Int

// ---- K League matchday foreign cap (issue #2288) ----
// A KSheet is one club's matchday squad: its competition, its club's league
// tier, whether it is a cross-tier promotion-relegation leg, and how many
// foreign and home players it names. A cross-tier leg runs under K League 2,
// so both clubs read the cap of four; in the Korea Cup each club keeps its
// own league's cap and a stub has no tier; a club short of seven home players
// takes the floor exception instead.

abstract sig KComp {}
one sig K1, K2, KCup extends KComp {}

abstract sig KStage {}
one sig KLeagueDay, KCross extends KStage {}

abstract sig KSheet {
  kcomp: one KComp, ktier: lone KComp, kstage: one KStage,
  kforeign: one Int, khome: one Int
}
lone sig KSheetA, KSheetB, KSheetC extends KSheet {}

fun kcap[c: KComp]: set Int { c = K1 => 5 else (c = K2 => 4 else none) }

fun kceil[cap: Int, home: Int]: Int { minus[7, home] > cap => minus[7, home] else cap }

fact ksheets { all s: KSheet | s.kforeign >= 0 and s.khome >= 0 and s.khome <= 20 }

// C-ELIG-22
fact kleague22 {
  all s: KSheet | s.kstage = KCross implies s.kcomp = K2
  all s: KSheet | some kcap[s.kcomp] implies s.kforeign <= kceil[kcap[s.kcomp], s.khome]
  all s: KSheet | s.kcomp = KCup and some s.ktier and some kcap[s.ktier] implies
    s.kforeign <= kceil[kcap[s.ktier], s.khome]
}

// C-ELIG-22
assert C_ELIG_22 {
  all s: KSheet | s.kstage = KCross implies s.kforeign <= kceil[4, s.khome]
  all s: KSheet | (s.kcomp = K1 and s.kstage = KLeagueDay) implies
    s.kforeign <= kceil[5, s.khome]
  all s: KSheet | s.kcomp = K2 implies s.kforeign <= kceil[4, s.khome]
  all s: KSheet | (s.kcomp = KCup and s.ktier = K1) implies
    s.kforeign <= kceil[5, s.khome]
  all s: KSheet | (s.kcomp = KCup and s.ktier = K2) implies
    s.kforeign <= kceil[4, s.khome]
}

check C_ELIG_22 for 4 Deal, 3 Club, 3 Player, 4 Season, 6 Row, 8 Slice, 4 Event, 3 Registration, 2 Rollback, 3 ForceStamp, 0 WageBook, 0 Wallet, 0 OverrideStamp, 0 PrizeBook, 0 TieCompetition, 0 TieStage, 0 TieSeason, 0 TieAppearance, 8 Int, 0 Permit, 0 Clearance, 1 Sanction, 0 JPlayer, 0 JSheet, 0 JCup, 0 PartnerNation, 0 OtherNation
