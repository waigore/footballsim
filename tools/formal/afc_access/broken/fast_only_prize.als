module afc_access

// C-AFC-07 broken: a fast-only club with no club_finance row is paid a prize.

abstract sig Zone {}
one sig West, East extends Zone {}

sig Association { zone: one Zone }

sig Club { assoc: lone Association }
sig FastOnly in Club {}

abstract sig Comp {}
one sig Elite, Two extends Comp {}

abstract sig Round {}
one sig PS, LS, GS, R16, QF, SF, F extends Round {}

sig Payout { pclub: one Club, pcomp: one Comp, tag: one Round, amount: one Int }

fact populated { some Payout }
fact afc07_broken { some p: Payout | p.pclub in FastOnly and p.amount > 0 }

assert C_AFC_07_fast_only { all p: Payout | p.pclub not in FastOnly }

check C_AFC_07_fast_only for 12 Club, 4 Association, 4 Payout, 5 Int
