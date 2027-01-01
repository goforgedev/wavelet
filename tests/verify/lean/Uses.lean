import Issued

set_option autoImplicit false

def count {α : Type} {n : Nat} : WVec α n → Nat
  | .nil => 0
  | .cons _ _ tail => Nat.succ (count tail)

theorem countIndex {α : Type} {n : Nat} (xs : WVec α n) : count xs = n := by
  induction xs with
  | nil => rfl
  | cons _ _ _ ih => exact congrArg Nat.succ ih

theorem appendCount {α : Type} {n m : Nat}
    (xs : WVec α n) (ys : WVec α m) :
    count (wAppend α n m xs ys) = m + n := by
  rw [countIndex]
  clear xs ys
  induction n with
  | zero => rfl
  | succ _ ih => exact congrArg Nat.succ ih

theorem transferCount (m n : Nat) (e : m = n) (xs : WVec Bool m) :
    count (wTransport m n e xs) = n :=
  countIndex _

#print axioms count
#print axioms countIndex
#print axioms appendCount
#print axioms transferCount
