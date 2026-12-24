module season_geometry_broken_rules_split_bad_carry

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Club {}

sig SplitCarry { club: one Club, regular: one Int, carried: one Int, halved: one Bool }

fact bad {
  all p: SplitCarry | p.regular >= 0 and p.regular <= 6
    and (p.halved = True implies p.carried = p.regular)
    and (p.halved = False implies p.carried = p.regular)
}

assert C_GEOM_25 {
  all p: SplitCarry | (p.halved = True implies p.carried = p.regular - p.regular.div[2])
    and (p.halved = False implies p.carried = p.regular)
}

check C_GEOM_25 for 2 Club, 2 SplitCarry
