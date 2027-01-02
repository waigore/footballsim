module rollover_fast_club_hollow

// A broken replenish drops the depth law: a Fast league club may finish a
// rollover hollow, under 18 senior players and short of two goalkeepers.

abstract sig ClubKind {}
one sig StubClub, FastClub extends ClubKind {}

abstract sig Flag {}
one sig Yes, No extends Flag {}

sig Club {
  kind: one ClubKind,
  senior: one Int,
  gk: one Int,
  minted: one Int
}

sig Mint {
  at: one Club,
  unique_id: one Flag,
  age: one Int,
  dob_synced: one Flag,
  height: one Int,
  role: one Flag,
  number: one Int,
  number_unique: one Flag,
  sub_range: one Flag,
  card: one Flag,
  contract: one Flag
}

fact replenish_law {
  all c: Club | c.senior >= 0 and c.gk >= 0 and c.minted >= 0
  all m: Mint |
    m.at.kind = FastClub and
    m.unique_id = Yes and
    m.age >= 18 and m.age <= 25 and
    m.dob_synced = Yes and
    m.height >= 160 and m.height <= 210 and
    m.role = Yes and
    m.number >= 1 and m.number <= 99 and
    m.number_unique = Yes and
    m.sub_range = Yes and
    m.card = Yes and
    m.contract = Yes
  some c: Club | c.kind = FastClub
  some Mint
}

assert C_ROLL_03 {
  all c: Club |
    (c.kind = FastClub implies c.senior >= 18 and c.gk >= 2) and
    (c.kind = StubClub implies c.minted = 0)
}

check C_ROLL_03 for 2 Club, 3 Mint, 9 Int
