module development

// The development model: one club, its academy and senior rosters, a player's
// development row, the monthly tick and the transfer-free call-up. Every
// modelled predicate carries its registry ID in the comment above the fact and
// the matching assert.
//
// C-DEV-03, C-DEV-08 and C-DEV-09 are numeric identities over FCRatings.card
// and stay on Tiers A + B. They are deliberately absent from this structural
// model until an ArchetypeExample signature models the archetype examples;
// C-DEV-09 follows the same numeric projection identity path.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

enum Role { Keeper, Outfield }
enum Roster { Academy, Senior }
enum Squad { AcademySquad, Bench, Starters }

abstract sig Family {}
one sig Pace extends Family {}
one sig Finish extends Family {}
one sig Pass extends Family {}
one sig Defend extends Family {}
one sig Gloves extends Family {}

sig SubKey { family: set Family }

sig State {}
sig Month {}

sig Tick {
  from: one State,
  seed: one Int,
  month: one Month,
  to: one State
}

sig Club {
  facilities: one Int,
  coaching: one Int,
  mentoring: one Int
}

sig Player {
  role: one Role,
  peak: one Int,
  subs: SubKey -> one Int,
  ceiling: SubKey -> one Int,
  roster: one Roster,
  squad: one Squad,
  inXI: one Bool,
  homegrown: lone Club,
  potential: one Int,
  ovr: one Int
}

sig Change {
  player: one Player,
  key: one SubKey,
  preVal: one Int,
  postVal: one Int
}

sig Registration {
  player: one Player,
  exempt: one Bool
}

sig Contract {
  player: one Player,
  active: one Bool
}

one sig Shortlist { members: set Player }

sig Promotion {
  player: one Player,
  preRoster: one Roster,
  postRoster: one Roster,
  contract: one Bool,
  registration: one Bool,
  homeBefore: lone Club,
  homeAfter: lone Club
}

sig Intake {
  player: one Player,
  club: one Club
}

fact populated {
  some Intake
  some SubKey
  some Club
}

// C-DEV-01
fact c_dev_01 {
  all t1, t2: Tick |
    (t1.from = t2.from and t1.seed = t2.seed and t1.month = t2.month)
    implies t1.to = t2.to
  all t1, t2: Tick |
    (t2.from = t1.to and t1.seed = t2.seed and t1.month = t2.month)
    implies t2.to = t1.to
}

// C-DEV-02
fact c_dev_02 {
  all p: Player, k: SubKey | p.subs[k] >= 1 and p.subs[k] <= 99
  all c: Change |
    (c.player.role = Outfield and c.key.family = Gloves) implies c.postVal = c.preVal
  all c: Change | c.postVal > c.preVal implies c.postVal <= c.player.ceiling[c.key]
}

// C-DEV-04
fact c_dev_04 {
  all p: Player | p.role = Keeper implies (p.peak >= 25 and p.peak <= 35)
  all p: Player | p.role = Outfield implies (p.peak >= 23 and p.peak <= 33)
  all c: Club | c.facilities >= 1 and c.facilities <= 5
  all c: Club | c.coaching >= 1 and c.coaching <= 5
  all c: Club | c.mentoring >= 1 and c.mentoring <= 5
  all k: SubKey | one k.family
}

// C-DEV-05
fact c_dev_05 {
  all p: Player | p.roster = Academy implies
    (p.inXI = False and p.squad = AcademySquad and
     no r: Registration | r.player = p and
     no c: Contract | c.player = p and
     p not in Shortlist.members)
}

// C-DEV-06
fact c_dev_06 {
  all pr: Promotion | pr.preRoster = Academy and pr.postRoster = Senior
  all pr: Promotion | pr.contract = True and pr.registration = True
  all p: Player | lone pr: Promotion | pr.player = p
}

// C-DEV-07
fact c_dev_07 {
  all i: Intake | i.player.roster = Academy
  all i: Intake | i.player.homegrown = i.club
  all i: Intake | i.player.potential >= i.player.ovr
  all pr: Promotion | pr.homeBefore = pr.homeAfter
}

// C-DEV-01
assert C_DEV_01 {
  all t1, t2: Tick |
    (t1.from = t2.from and t1.seed = t2.seed and t1.month = t2.month)
    implies t1.to = t2.to
  all t1, t2: Tick |
    (t2.from = t1.to and t1.seed = t2.seed and t1.month = t2.month)
    implies t2.to = t1.to
}

// C-DEV-02
assert C_DEV_02 {
  all p: Player, k: SubKey | p.subs[k] >= 1 and p.subs[k] <= 99
  all c: Change |
    (c.player.role = Outfield and c.key.family = Gloves) implies c.postVal = c.preVal
  all c: Change | c.postVal > c.preVal implies c.postVal <= c.player.ceiling[c.key]
}

// C-DEV-04
assert C_DEV_04 {
  all p: Player | p.role = Keeper implies (p.peak >= 25 and p.peak <= 35)
  all p: Player | p.role = Outfield implies (p.peak >= 23 and p.peak <= 33)
  all c: Club | c.facilities >= 1 and c.facilities <= 5
  all c: Club | c.coaching >= 1 and c.coaching <= 5
  all c: Club | c.mentoring >= 1 and c.mentoring <= 5
  all k: SubKey | one k.family
}

// C-DEV-05
assert C_DEV_05 {
  all p: Player | p.roster = Academy implies
    (p.inXI = False and p.squad = AcademySquad and
     no r: Registration | r.player = p and
     no c: Contract | c.player = p and
     p not in Shortlist.members)
}

// C-DEV-06
assert C_DEV_06 {
  all pr: Promotion | pr.preRoster = Academy and pr.postRoster = Senior
  all pr: Promotion | pr.contract = True and pr.registration = True
  all p: Player | lone pr: Promotion | pr.player = p
}

// C-DEV-07
assert C_DEV_07 {
  all i: Intake | i.player.roster = Academy
  all i: Intake | i.player.homegrown = i.club
  all i: Intake | i.player.potential >= i.player.ovr
  all pr: Promotion | pr.homeBefore = pr.homeAfter
}

check C_DEV_01 for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int
check C_DEV_02 for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int
check C_DEV_04 for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int
check C_DEV_05 for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int
check C_DEV_06 for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int
check C_DEV_07 for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int

run sanity { } for 3 State, 2 Tick, 2 Month, 3 Player, 2 Club, 3 SubKey,
  2 Change, 2 Intake, 2 Promotion, 2 Registration, 2 Contract, 8 Int
