import Testing

@Test(arguments: 0...32)
func appendIdentity(length: Int) {
    let xs = (0..<length).map { Int32(truncatingIfNeeded: $0 &* 2_654_435_761) }
    #expect(w_lawCase1(xs) == .holds)
}
