module substitutions_broken_entry_fresh

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Entry { fresh_wrong: one Bool }

fact someEntry { some e: Entry | e.fresh_wrong = True }

// C-SUB-10
assert C_SUB_10 { all e: Entry | e.fresh_wrong = False }

check C_SUB_10 for 2 Entry
