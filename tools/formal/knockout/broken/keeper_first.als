module knockout_broken_keeper_first

// Broken variant: the "the keeper takes only when no outfielder is left" fact
// is removed, so a keeper may take while an outfielder is still waiting. The
// model must produce a counterexample for C-KO-04.

enum Role { Keeper, Outfield }

sig Side {}
sig Man { xi: one Side, role: one Role }
sig Take { by: one Man }

fun takesBy[m: Man]: set Take { { t: Take | t.by = m } }

fact someKeeperFirst {
  some k: Man | k.role = Keeper and #(takesBy[k]) > 0 and
    (some o: Man | o.xi = k.xi and o.role = Outfield)
}

// C-KO-04
assert C_KO_04 {
  (all m: Man | m.role = Keeper and #(takesBy[m]) > 0 implies
    (no o: Man | o.xi = m.xi and o.role = Outfield and #(takesBy[o]) > 0))
}

check C_KO_04 for 4
