module Main

import Data.Vect

%default total

insertFlag : Bool -> Nat -> Nat
insertFlag True n = S n
insertFlag False n = n

snocBit : Vect n Bool -> Bool -> Vect (S n) Bool
snocBit [] b = [b]
snocBit (x :: xs) b = x :: snocBit xs b

insertBit : (0 n : Nat) -> Vect n Bool -> (add : Bool) -> Bool ->
            Vect (insertFlag add n) Bool
insertBit _ xs True b = snocBit xs b
insertBit _ xs False _ = xs

choose : Bool -> Nat -> Nat -> Nat
choose True m _ = m
choose False _ n = n

selectBits : Vect m Bool -> Vect n Bool -> (first : Bool) -> Bool ->
             Vect (choose first m n) Bool
selectBits a _ True _ = a
selectBits _ b False _ = b

nestedBits : Vect m Bool -> Vect n Bool ->
             (outer : Bool) -> Bool -> (inner : Bool) ->
             Vect (choose outer (choose inner (S m) n) 0) Bool
nestedBits a _ True x True = snocBit a x
nestedBits _ b True _ False = b
nestedBits _ _ False _ _ = []

interface Measure a where
  units : a -> Int

implementation Measure (Vect n Bool) where
  units [] = 0
  units (_ :: xs) = 1 + units xs

twice : Measure a => a -> Int
twice x = units x + units x

data Phase = Open | Paid

data Ticket : Phase -> Type where
  Start : Int -> Ticket Open
  Total : Int -> Ticket Paid

settle : (1 t : Ticket Open) -> Bool -> Ticket Paid
settle (Start x) True = Total x
settle (Start x) False = Total (-x)

close : (1 t : Ticket Paid) -> Int
close (Total x) = x

encode : Vect n Bool -> Int
encode [] = 1
encode (x :: xs) = 2 * encode xs + (if x then 1 else 0)

data Sample : Type where
  Pack : {0 n : Nat} -> Vect n Bool -> Sample

add : Bool -> Sample -> Sample
add b (Pack xs) = Pack (b :: xs)

samples : Nat -> List Sample
samples Z = [Pack []]
samples (S k) =
  let rest = samples k in
  Pack [] :: (map (add False) rest ++ map (add True) rest)

row : Sample -> Sample -> Bool -> Bool -> Bool -> List Int
row (Pack {n} a) (Pack b) outer x inner =
  let added = insertBit n a outer x
      selected = selectBits a b outer inner
      finalRows = nestedBits a b outer x inner
      amount = twice added + 3 * twice selected + 7 * twice finalRows
      value = close (settle (Start amount) inner)
      flags = (if outer then 4 else 0) + (if x then 2 else 0) + (if inner then 1 else 0)
  in [encode a, encode b, flags, encode added, encode selected, encode finalRows, value, encode (a ++ b)]

main : IO ()
main = do
  let inputs = samples 3
  let flags = [False, True]
  traverse_ printLn [row a b outer x inner |
    a <- inputs, b <- inputs, outer <- flags, x <- flags, inner <- flags]
