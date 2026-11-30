module knockout_broken_level_shootout

// Broken variant: the "a winner needs an uneven shootout" fact is removed, so a
// tie may crown a winner on a level shootout. The model must produce a
// counterexample for C-KO-03.

enum DeciderKind { NoDecider, ExtraTime, Kicks }

sig Num {}
sig Club {}

sig Tie {
  decider: one DeciderKind,
  pensHome: one Num,
  pensAway: one Num,
  winner: lone Club
}

fact someLevelWinner {
  some t: Tie | some t.winner and t.decider = Kicks and t.pensHome = t.pensAway
}

// C-KO-03
assert C_KO_03 {
  all t: Tie | some t.winner implies
    (t.decider != Kicks or t.pensHome != t.pensAway)
}

check C_KO_03 for 3
