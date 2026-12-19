module availability_broken_forfeit_skips_serve

abstract sig Bool {}
one sig True extends Bool {}
one sig False extends Bool {}

sig Forfeit {
  friendly: one Bool,
  homeBefore: one Int,
  homeRows: one Int,
  homeAfter: one Int,
  awayBefore: one Int,
  awayRows: one Int,
  awayAfter: one Int
}

fun afterServe[start: Int, count: Int]: Int {
  start - count > 0 implies start - count else 0
}

fact skipped {
  some f: Forfeit |
    f.friendly = False and f.homeBefore = 2 and f.homeRows = 1 and f.homeAfter = 2
}

assert C_AVAIL_09 {
  all f: Forfeit |
    f.friendly = False implies
      (f.homeAfter = afterServe[f.homeBefore, f.homeRows] and
        f.awayAfter = afterServe[f.awayBefore, f.awayRows])
}

check C_AVAIL_09 for 2 Forfeit, 4 Int
