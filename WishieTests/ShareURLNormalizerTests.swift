import Foundation
import Testing
@testable import Wishie

struct ShareURLNormalizerTests {
    @Test func stripsTrackingAndFragment() {
        let url = URL(string: "https://shopee.vn/p-i.1.2?utm_source=x&spm=a&sp_atk=b&fbclid=c&gclid=d&xptdk=e&smtt=f&share_from=g&id=42#top")!
        #expect(ShareURLNormalizer.normalize(url)?.absoluteString == "https://shopee.vn/p-i.1.2?id=42")
    }

    @Test func keepsProductQuery() {
        let url = URL(string: "https://tiki.vn/p/123.html?spid=999")!
        #expect(ShareURLNormalizer.normalize(url) == url)
    }

    @Test func dropsEmptyQueryAfterStripping() {
        #expect(ShareURLNormalizer.normalize(URL(string: "https://a.com/x?utm_medium=y")!)?.absoluteString == "https://a.com/x")
    }

    @Test func keepsEncodedPlusInKeptValue() {
        let url = URL(string: "https://shopee.vn/search?q=a%2Bb&utm_source=x")!
        #expect(ShareURLNormalizer.normalize(url)?.absoluteString == "https://shopee.vn/search?q=a%2Bb")
    }

    @Test func keepsNestedEncodedURLWhenStripping() {
        let url = URL(string: "https://a.com/r?url=https%3A%2F%2Fb.com%2Fp%3Fid%3D1&fbclid=z")!
        #expect(ShareURLNormalizer.normalize(url)?.absoluteString == "https://a.com/r?url=https%3A%2F%2Fb.com%2Fp%3Fid%3D1")
    }

    @Test func leavesQueryUntouchedWhenNothingIsStripped() {
        let url = URL(string: "https://a.com/r?url=https%3A%2F%2Fb.com%2Fp&q=a%2Bb")!
        #expect(ShareURLNormalizer.normalize(url) == url)
    }

    @Test func rejectsNonHTTP() {
        #expect(ShareURLNormalizer.normalize(URL(string: "ftp://a.com/x")!) == nil)
        #expect(ShareURLNormalizer.normalize(URL(string: "wishie://wishlist/1")!) == nil)
    }

    @Test func extractsURLFromSharedText() {
        let text = "Giảm 50% Nike Air Max 90 chỉ hôm nay! https://s.shopee.vn/abc123 mua ngay"
        #expect(ShareURLNormalizer.firstURL(in: text)?.absoluteString == "https://s.shopee.vn/abc123")
    }

    @Test func noURLInText() {
        #expect(ShareURLNormalizer.firstURL(in: "chỉ là chữ thôi") == nil)
    }
}
