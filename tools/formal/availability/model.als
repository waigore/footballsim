module availability

// The availability facts: a ban is scoped to one competition, an injury is
// body-wide, the OUT list is the rows that apply, both settle paths produce one
// row set, and the boundary keeps bans while clearing injuries and discipline.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Kind {}
one sig Injury extends Kind {}
one sig Suspension extends Kind {}

sig Competition {}

sig League extends Competition {
  lastMatchday: one Int,
  cutoffFive: one Int,
  cutoffTen: one Int,
  cutoffFifteen: one Int
}

sig Absence {
  kind: one Kind,
  competition: lone Competition,
  pending: one Bool
}

sig Discipline { competition: one Competition }

sig Briefing {
  competition: one Competition,
  listed: set Absence
}

sig Settle {
  auto: set Absence,
  watch: set Absence
}

sig Boundary {
  starting: set Absence,
  survivors: set Absence,
  remainingDiscipline: set Discipline
}

sig Heal {
  beforeTick: set Absence,
  afterTick: set Absence,
  stale: set Absence,
  dueReached: set Absence
}

sig InjuryRow {
  days_in_span: one Bool,
  rate_in_span: one Bool,
  one_row: one Bool,
  deterministic: one Bool
}

sig Fielding {
  eligible: one Bool,
  available: one Bool
}

sig Forfeit {
  friendly: one Bool,
  homeBefore: one Int,
  homeRows: one Int,
  homeAfter: one Int,
  awayBefore: one Int,
  awayRows: one Int,
  awayAfter: one Int
}

fun afterServe[start: Int, count: Int]: Int {
  start - count > 0 implies start - count else 0
}


sig Assoc {}

abstract sig Class {}
one sig LeagueClass extends Class {}
one sig CupClass extends Class {}
one sig EuropeClass extends Class {}

sig Club { assoc: one Assoc, plays: set Class }

sig Ban {
  class: one Class,
  printed: one Class,
  assoc: one Assoc,
  count: one Int,
  accumulation: one Bool,
  owner: one Club,
  pending: one Bool
}

fact someWorld { some a: Absence | a.kind = Suspension and one a.competition }

// C-AVAIL-01
fact avail01 { all a: Absence | a.kind = Suspension implies (one a.competition) }

// C-AVAIL-02
fact avail02 { all a: Absence | a.kind = Injury implies no a.competition }

// C-AVAIL-03
fact avail03 {
  all b: Briefing |
    b.listed = { a: Absence | a.kind = Injury or a.competition = b.competition }
}

// C-AVAIL-04
fact avail04 { all s: Settle | s.auto = s.watch }

// C-AVAIL-05
fact avail05 {
  all b: Boundary |
    b.survivors = b.starting and no b.remainingDiscipline
}

// C-AVAIL-06
fact avail06 { all d: Discipline | d.competition in League }

// C-AVAIL-07
fact avail07 {
  all l: League |
    l.lastMatchday > 0 and
    (l.cutoffFive = 19 or l.cutoffFive = l.lastMatchday) and
    (l.cutoffTen = 32 or l.cutoffTen = l.lastMatchday) and
    l.cutoffFifteen = l.lastMatchday and
    l.cutoffFive <= l.lastMatchday and
    l.cutoffTen <= l.lastMatchday
}

// C-AVAIL-08, C-AVAIL-09, C-AVAIL-10, C-AVAIL-11
fact someClub { some c: Club | some c.plays }
fact somePending { some b: Ban | b.pending = True }
fact pendingCount { all b: Ban | b.pending = True implies b.count > 0 }
fact banServed { all b: Ban | b.pending = True implies b.class in b.owner.plays }
fact printServed { all b: Ban | b.pending = True implies b.printed in b.owner.plays }
fact noDuplicateClass {
  all b1, b2: Ban |
    b1 != b2 and b1.pending = True and b2.pending = True and b1.owner = b2.owner
    implies b1.class != b2.class
}
fact accumulationAssoc {
  all b: Ban | b.pending = True and b.accumulation = True implies b.assoc = b.owner.assoc
}

// C-AVAIL-12 and C-AVAIL-13
fact someHeal { some h: Heal | some h.beforeTick }
fact healSurvivors { all h: Heal | h.afterTick in h.beforeTick and h.dueReached in h.beforeTick }
fact heal12 { all h: Heal | no h.stale }
fact heal13 { all h: Heal | no (h.dueReached & h.afterTick) }

// C-AVAIL-14
fact someInjuryRow { some r: InjuryRow | r.one_row = True }
fact avail14 {
  all r: InjuryRow |
    r.days_in_span = True and r.rate_in_span = True and
    r.one_row = True and r.deterministic = True
}

fact someFielding { some f: Fielding | f.eligible = True }
fact avail10field { all f: Fielding | f.eligible = True and f.available = True }
fact someForfeit { some f: Forfeit | f.homeBefore > 0 or f.awayBefore > 0 }
fact avail09forfeit {
  all f: Forfeit |
    f.friendly = True implies (f.homeAfter = f.homeBefore and f.awayAfter = f.awayBefore)
  all f: Forfeit |
    f.friendly = False implies
      (f.homeAfter = afterServe[f.homeBefore, f.homeRows] and
        f.awayAfter = afterServe[f.awayBefore, f.awayRows])
}


// C-AVAIL-01
assert C_AVAIL_01 { all a: Absence | a.kind = Suspension implies (one a.competition) }

// C-AVAIL-02
assert C_AVAIL_02 { all a: Absence | a.kind = Injury implies no a.competition }

// C-AVAIL-05
assert C_AVAIL_05 {
  all b: Boundary |
    b.survivors = b.starting and no b.remainingDiscipline
}

// C-AVAIL-12
assert C_AVAIL_12 { all h: Heal | no h.stale }

// C-AVAIL-13
assert C_AVAIL_13 { all h: Heal | no (h.dueReached & h.afterTick) }

// C-AVAIL-14
assert C_AVAIL_14 {
  all r: InjuryRow |
    r.days_in_span = True and r.rate_in_span = True and
    r.one_row = True and r.deterministic = True
}


// C-AVAIL-06
assert C_AVAIL_06 { all d: Discipline | d.competition in League }

// C-AVAIL-07
assert C_AVAIL_07 {
  all l: League |
    l.cutoffFifteen = l.lastMatchday and
    l.cutoffFive <= l.lastMatchday and l.cutoffTen <= l.lastMatchday
}

// C-AVAIL-08
assert C_AVAIL_08 { all b: Ban | b.pending = True implies b.class in b.owner.plays }

// C-AVAIL-09
assert C_AVAIL_09 {
  all b: Ban | b.pending = True implies b.count > 0
  all b1, b2: Ban |
    b1 != b2 and b1.pending = True and b2.pending = True and b1.owner = b2.owner
    implies b1.class != b2.class
  all f: Forfeit |
    f.friendly = True implies (f.homeAfter = f.homeBefore and f.awayAfter = f.awayBefore)
  all f: Forfeit |
    f.friendly = False implies
      (f.homeAfter = afterServe[f.homeBefore, f.homeRows] and
        f.awayAfter = afterServe[f.awayBefore, f.awayRows])
}

// C-AVAIL-10
assert C_AVAIL_10 {
  all b: Ban | b.pending = True implies b.printed in b.owner.plays
  all f: Fielding | f.eligible = True and f.available = True
}

// C-AVAIL-11
assert C_AVAIL_11 {
  all b: Ban | b.pending = True and b.accumulation = True implies b.assoc = b.owner.assoc
}

check C_AVAIL_01 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_02 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_05 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_06 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_07 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_08 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_09 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_10 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_11 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_12 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_13 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
check C_AVAIL_14 for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int

run sanity { } for 5 Absence, 3 Competition, 2 Briefing, 2 Settle, 2 Boundary, 2 Heal, 2 Discipline, 2 League, 2 Assoc, 2 Club, 4 Ban, 1 InjuryRow, 2 Fielding, 2 Forfeit, 8 Int
