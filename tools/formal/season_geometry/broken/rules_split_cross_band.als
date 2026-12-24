module season_geometry_broken_rules_split_cross_band

sig Club {}

sig League { members: set Club }

sig SplitBand { owner: one League, seats: set Club }

sig SplitMatch { side: one SplitBand, host: one Club, guest: one Club }

fact bad {
  (all l: League | some owner.l implies owner.l.seats = l.members)
    and (all disj a, b: SplitBand | a.owner = b.owner implies no a.seats & b.seats)
    and (all m: SplitMatch | m.host != m.guest and m.host in m.side.seats)
}

assert C_GEOM_25 {
  (all disj a, b: SplitBand | a.owner = b.owner implies no a.seats & b.seats)
    and (all m: SplitMatch | m.host + m.guest in m.side.seats)
}

check C_GEOM_25 for 4 Club, 1 League, 2 SplitBand, 2 SplitMatch
