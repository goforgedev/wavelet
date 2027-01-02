import Data.Int (Int32)
import Hedgehog
import qualified Hedgehog.Gen as Gen
import qualified Hedgehog.Range as Range
import Test.Hspec (hspec, it, shouldReturn)
import LawModel

main :: IO ()
main = hspec $
  it "appendIdentity" $
    check (property $ do
      xs <- forAll $ Gen.list (Range.linear 0 32)
        (Gen.int32 Range.constantBounded)
      w_lawCase1 xs === Holds) `shouldReturn` True
