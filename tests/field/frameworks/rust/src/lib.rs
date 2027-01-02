#[allow(non_snake_case, unused_parens, unused_variables)]
pub mod model;

#[cfg(test)]
mod tests {
    use super::model::*;
    use proptest::prelude::*;
    proptest! {
        #[test]
        fn append_identity(xs in prop::collection::vec(any::<i32>(), 0..33)) {
            prop_assert_eq!(w_lawCase1(xs), Verdict::Holds);
        }
    }
}
