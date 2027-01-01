set_option autoImplicit false
universe u

inductive WVec (α : Type u) : Nat → Type u where
  | nil : WVec α 0
  | cons (n : Nat) (item : α) (xs : WVec α n) : WVec α (Nat.succ n)
