module development_academy_in_xi

// Broken variant: the isolation fact is dropped, so an academy player can sit
// in the starting XI, the senior squad, a registration, a contract or the
// shortlist.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

enum Roster { Academy, Senior }
enum Squad { AcademySquad, Bench, Starters }

sig Player {
  roster: one Roster,
  squad: one Squad,
  inXI: one Bool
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

// C-DEV-05
assert C_DEV_05 {
  all p: Player | p.roster = Academy implies
    (p.inXI = False and p.squad = AcademySquad and
     no r: Registration | r.player = p and
     no c: Contract | c.player = p and
     p not in Shortlist.members)
}

check C_DEV_05 for 3 Player, 2 Registration, 2 Contract
