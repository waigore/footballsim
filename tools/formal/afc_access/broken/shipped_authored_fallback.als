module afc_access

// C-AFC-06 broken: a shipped association in a world save falls back to an
// authored entrant instead of its archived league table and cup winner.

abstract sig Zone {}
one sig West, East extends Zone {}

sig Association { zone: one Zone }
sig Shipped in Association {}

sig Club { assoc: lone Association }
sig Authored in Club {}
sig Archive in Club {}

abstract sig Comp {}
one sig Elite, Two extends Comp {}

abstract sig Round {}
one sig PS, LS, GS, R16, QF, SF, F extends Round {}

sig Entry { club: one Club, comp: one Comp, round: one Round }

fact populated { some Entry }
fact afc06_broken { some e: Entry | e.club.assoc in Shipped and e.club not in Archive }

assert C_AFC_06_world { all e: Entry | e.club.assoc in Shipped implies e.club in Archive }

check C_AFC_06_world for 12 Club, 12 Entry, 4 Association
