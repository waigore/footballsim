module conmebol_access

// C-CONM-09 broken: a fast-only club with no club_finance row is paid a prize.

sig Association { places: set Place, reserve: set Club }
sig Competition {}
sig Place { compet: one Competition, holder: one Association }
sig Club { association: one Association }
sig PrizePayout { club: one Club, compet: one Competition, tag: one Int, amount: one Int }
sig FastOnly in Club {}

fact populated { some Association }
fact conm09_broken { some p: PrizePayout | p.club in FastOnly and p.amount > 0 }

assert C_CONM_09_fast_only { all p: PrizePayout | p.club not in FastOnly }

check C_CONM_09_fast_only for 4 Association, 2 Competition, 8 Place, 6 Club, 4 PrizePayout, 5 Int
