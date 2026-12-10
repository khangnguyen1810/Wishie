import Foundation
import Testing
@testable import Wishie

struct WidgetLinkTests {
    @Test(arguments: [WidgetLink.wishlist(id: "abc-123"), WidgetLink.create])
    func roundTrips(link: WidgetLink) {
        #expect(WidgetLink(url: link.url) == link)
    }

    @Test func buildsExpectedURLs() {
        #expect(WidgetLink.wishlist(id: "abc").url.absoluteString == "wishie://wishlist/abc")
        #expect(WidgetLink.create.url.absoluteString == "wishie://create")
    }

    @Test(arguments: [
        "wishie://wishlist/",
        "wishie://wishlist",
        "wishie://unknown",
        "https://wishie-web.vercel.app/join/abc",
        "com.googleusercontent.apps.946256552157-jjh555burl121us1i4g08jrnbp5h9fbq://oauth"
    ])
    func rejectsForeignOrMalformedURLs(string: String) throws {
        let url = try #require(URL(string: string))
        #expect(WidgetLink(url: url) == nil)
    }
}
