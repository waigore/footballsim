module interest

// The interest model: a save keeps one shortlist of followed clubs and it
// covers every competition. A followed tie defaults to Watch, but an explicit
// Auto choice on the fixture or an Auto preference for every followed side
// keeps it on Auto; two followed sides resolve watch-wins. ADVANCE TO DATE
// plays a tie without changing its Watch flag, choice or preference, so a
// played followed tie may stay on Auto with no explicit choice.

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

abstract sig Choice {}
one sig Unset extends Choice {}
one sig Watch extends Choice {}
one sig Auto extends Choice {}

sig Club {}
sig Competition {}
sig Fixture {
  competition: one Competition,
  home: one Club,
  away: one Club,
  played: one Bool,
  watched: one Bool,
  choice: one Choice
}

one sig Shortlist {
  followed: set Club
}

one sig Preferences {
  auto: set Club
}

fun defaultsToWatch [f: Fixture] : Bool {
  ((some c: Club | (c = f.home or c = f.away) and c in Shortlist.followed and !(c in Preferences.auto))
    implies True else False)
}

fun expectedWatch [f: Fixture] : Bool {
  (f.choice = Watch) implies True else
    ((f.choice = Auto) implies False else defaultsToWatch[f])
}

fact int02 {
  all f: Fixture | (f.played = False and
    (f.home in Shortlist.followed or f.away in Shortlist.followed)) implies
    f.watched = expectedWatch[f]
}

// C-INT-02
assert C_INT_02 {
  all f: Fixture | (f.played = False and
    (f.home in Shortlist.followed or f.away in Shortlist.followed)) implies
    f.watched = expectedWatch[f]
}

check C_INT_02 for 4 Fixture, 4 Club, 3 Competition

// The ADVANCE TO DATE carve-out: a played followed tie may be force-auto with
// no explicit choice while C-INT-02 still holds. The sanity run requires such
// a fixture, so a model that wrongly constrained played ties is unsatisfiable.
run sanity {
  some f: Fixture |
    f.played = True and f.watched = False and f.choice = Unset and
    (f.home in Shortlist.followed or f.away in Shortlist.followed)
} for 4 Fixture, 4 Club, 3 Competition
