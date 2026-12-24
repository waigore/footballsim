module feeder_network

// C-FEED-03 broken: a sale may ask for a loan-back and commit without the loan.
sig Club {}
sig Player { holder: set Club, at: one Club }
sig Loan { parent: one Club, loanee: one Club, who: one Player }
sig Sale { seller: one Club, buyer: one Club, player: one Player, back: lone Loan }
sig Asked in Sale {}
fact distinct { all s: Sale | s.seller != s.buyer }
fact halves { all s: Sale, l: s.back | l.parent = s.buyer and l.loanee = s.seller and l.who = s.player }
assert C_FEED_03 { all s: Asked | one s.back }
check C_FEED_03 for 4 Club, 3 Player, 3 Loan, 3 Sale
