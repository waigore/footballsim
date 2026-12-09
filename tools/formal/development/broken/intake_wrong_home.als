module development_intake_wrong_home

// Broken variant: the homegrown-provenance fact is dropped, so an intake row
// can name a club other than the generating club. The academy roster and the
// potential >= ovr facts stay.

enum Roster { Academy, Senior }

sig Club {}

sig Player {
  roster: one Roster,
  homegrown: lone Club,
  potential: one Int,
  ovr: one Int
}

sig Intake {
  player: one Player,
  club: one Club
}

fact intake {
  all i: Intake |
    i.player.roster = Academy and i.player.potential >= i.player.ovr
}

// C-DEV-07
assert C_DEV_07 {
  all i: Intake | i.player.roster = Academy
  all i: Intake | i.player.homegrown = i.club
  all i: Intake | i.player.potential >= i.player.ovr
}

check C_DEV_07 for 3 Intake, 3 Player, 3 Club, 8 Int
