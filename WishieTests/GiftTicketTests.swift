//
//  GiftTicketTests.swift
//  WishieTests
//

import Testing
import CoreImage
import UIKit
@testable import Wishie

/// Only the rendering runs on the main actor. Reading the images there too would starve the suites
/// that wait a fixed time for main-actor work.
@Suite
struct GiftTicketTests {
    private static let link = "https://wishie-web.vercel.app/join/K7XQPM2Z"

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func wishlist(name: String = "Birthday wishes", itemCount: Int = 8, theme: GradientTheme = .coral) -> WishlistModel {
        WishlistModel(
            name: name,
            dueDate: Date(timeIntervalSince1970: 1_800_662_400), // 23 Jan 2027, 00:00 UTC
            items: (0..<itemCount).map { WishlistItem(id: "\($0)", name: "Gift") },
            themeColor: theme.rawValue,
            userCreateId: "u1"
        )
    }

    // MARK: - Wording

    @Test func contentDescribesTheWishlist() {
        let content = GiftTicketContent(wishlist: wishlist(theme: .grape), calendar: utc)

        #expect(content.name == "Birthday wishes")
        #expect(content.date == "23 Jan 2027")
        #expect(content.giftCount == "8 gift ideas")
        #expect(content.theme == .grape)
        #expect(content.accessibilityLabel == "Birthday wishes, due 23 January 2027, 8 gift ideas")
    }

    @Test(arguments: [(0, "No gifts yet"), (1, "1 gift idea"), (2, "2 gift ideas")])
    func giftCountWording(count: Int, expected: String) {
        #expect(GiftTicketContent(wishlist: wishlist(itemCount: count), calendar: utc).giftCount == expected)
    }

    // MARK: - Rendered image

    @MainActor private func render(_ wishlist: WishlistModel) throws -> CGImage {
        let code = try #require(QRCodeGenerator.matrix(from: Self.link))
        let content = GiftTicketContent(wishlist: wishlist, calendar: utc)
        return try #require(GiftTicketImage.render(content: content, code: code)?.cgImage)
    }

    @Test(arguments: GradientTheme.allCases)
    func sharedImageScansInEveryTheme(theme: GradientTheme) async throws {
        let image = try await render(wishlist(theme: theme))

        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil))
        let codes = detector.features(in: CIImage(cgImage: image)).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        #expect(codes == [Self.link])
    }

    @Test(arguments: ["Birthday wishes", "A very long wishlist name that needs to wrap onto a second line"])
    func notchesMatchTheScreenBackground(name: String) async throws {
        let image = try await render(wishlist(name: name))
        let pixels = try Pixels(image)
        let background = pixels[0, 0]
        // A column 5pt inside the ticket's left edge crosses the ticket everywhere but the notch.
        let scale = CGFloat(image.width) / GiftTicketImage.width
        let x = Int((GiftTicketImage.margin + 5) * scale)
        let isBackground = (0..<image.height).map { pixels[x, $0] == background }

        // background above, ticket top, notch, ticket bottom, then the shadow or background below.
        let notchRows = isBackground.indices.filter { row in
            isBackground[row] && isBackground[..<row].contains(false) && isBackground[row...].contains(false)
        }
        let notchHeight = CGFloat(notchRows.count) / scale
        #expect(notchHeight > 15 && notchHeight < 24)
    }
}

/// RGBA bytes of an image, top-left origin.
private struct Pixels {
    private let bytes: [UInt8]
    private let width: Int

    init(_ image: CGImage) throws {
        let context = try #require(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try #require(context.data)
        bytes = [UInt8](UnsafeRawBufferPointer(start: data, count: image.width * image.height * 4))
        width = image.width
    }

    subscript(x: Int, y: Int) -> [UInt8] {
        let start = (y * width + x) * 4
        return Array(bytes[start..<start + 4])
    }
}
