module season_geometry_broken_sourced_cup_outsider

sig Club {}

sig League { members: set Club }

sig SourcedCup { entrants: set Club, named: set League, invited: set Club, slot: lone Club }

fact bad {
  all c: SourcedCup | c.named.members in c.entrants
}

assert C_GEOM_26 {
  all c: SourcedCup | c.named.members in c.entrants
    and c.entrants in c.named.members + c.invited + c.slot
}

check C_GEOM_26 for 4 Club, 2 League, 1 SourcedCup
