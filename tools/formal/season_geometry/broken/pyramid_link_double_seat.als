module season_geometry_broken_pyramid_link_double_seat

sig League {}

abstract sig SettlePath {}
one sig DirectSwap, PlayoffLadder, RelegationTie extends SettlePath {}

sig Link { top: one League, bottom: one League, settle: set SettlePath }

sig Chain { tiers: set League }

fact bad {
  (all c: Chain | some c.tiers) and (all k: Link | one k.settle)
    and some l: League | #tiers.l > 1
}

assert C_GEOM_24 {
  (all l: League | lone tiers.l) and (all c: Chain | some c.tiers)
    and (all k: Link | one k.settle)
}

check C_GEOM_24 for 3 League, 2 Link, 3 Chain
