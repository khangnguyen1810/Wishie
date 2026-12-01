import Testing
@testable import Wishie

struct WishieFormFieldTests {
    @Test func counterReadsCountOverLimit() {
        #expect(WishieCharacterCounter(count: 52, limit: 200).text == "52/200")
    }

    @Test func counterWarnsFromNinetyPercentOfTheLimit() {
        #expect(WishieCharacterCounter(count: 179, limit: 200).isNearLimit == false)
        #expect(WishieCharacterCounter(count: 180, limit: 200).isNearLimit)
        #expect(WishieCharacterCounter(count: 200, limit: 200).isNearLimit)
    }

    @Test func clampingKeepsTheFirstLimitCharacters() {
        #expect(WishieCharacterCounter.clamp("abcdef", to: 4) == "abcd")
        #expect(WishieCharacterCounter.clamp("abc", to: 4) == "abc")
    }

    @Test func themeDisplayNameIsCapitalised() {
        #expect(GradientTheme.mint.displayName == "Mint")
        #expect(GradientTheme.coral.displayName == "Coral")
    }
}
