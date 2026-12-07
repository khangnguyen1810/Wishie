// WishieTests/WishlistServiceAPITests.swift
import Testing
import Foundation
import UIKit
@testable import Wishie

struct WishlistServiceAPITests {
    private func sampleWishlistResponse(id: String = "w1", ownerId: String = "u1") -> WishlistResponse {
        WishlistResponse(
            id: id, name: "Birthday", description: "Party", ownerId: ownerId,
            dueDate: "2026-09-01T00:00:00.000Z", colorTheme: nil, isArchived: false,
            createdAt: "2026-01-01T00:00:00.000Z", members: [], items: [], ownerName: "Owner Name"
        )
    }

    private func sampleProfileResponse(id: String = "u1", firstName: String = "Ada") -> ProfileResponse {
        ProfileResponse(id: id, firstName: firstName, lastName: "Lovelace", email: "ada@example.com", phone: "123", dateOfBirth: nil, avatarUrl: nil, interests: [], hasCompletedInterestsSetup: false, createdAt: "2026-01-01T00:00:00.000Z")
    }

    @Test func getUserWishlistsMapsEachResponseEntry() async throws {
        let stub = StubAPIService()
        stub.sendResults = [[sampleWishlistResponse(id: "w1"), sampleWishlistResponse(id: "w2")]]
        let service = WishlistService(apiService: stub)

        let result = try await service.getUserWishlists()

        #expect(result.map(\.id) == ["w1", "w2"])
        #expect(stub.sentRoutes.count == 1)
        guard case .getWishlists = stub.sentRoutes[0] else {
            Issue.record("expected .getWishlists route")
            return
        }
    }

    @Test func getProfileMapsTheResponseAndRequestsTheGivenId() async throws {
        let stub = StubAPIService()
        stub.sendResults = [sampleProfileResponse(id: "u2", firstName: "Grace")]
        let service = WishlistService(apiService: stub)

        let profile = try await service.getProfile(id: "u2")

        #expect(profile.firstName == "Grace")
        guard case .getProfile(let id) = stub.sentRoutes[0] else {
            Issue.record("expected .getProfile route")
            return
        }
        #expect(id == "u2")
    }

    private func testImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
    }

    @Test func createWishlistSendsTheWishlistAndMapsTheResponse() async throws {
        let stub = StubAPIService()
        stub.sendResults = [sampleWishlistResponse(id: "w1")]
        let service = WishlistService(apiService: stub)
        let wishlist = WishlistModel(name: "Birthday", dueDate: Date(), userCreateId: "u1")

        let created = try await service.createWishlist(wishList: wishlist)

        #expect(created.id == "w1")
        #expect(stub.sentRoutes.count == 1)
        guard case .createWishlist(let body) = stub.sentRoutes[0] else {
            Issue.record("expected .createWishlist route")
            return
        }
        #expect(body.name == "Birthday")
    }

    @Test func createWishlistUploadsImagesForItemsThatHaveALocalImage() async throws {
        let stub = StubAPIService()
        let item = WishlistItem(id: "i1", name: "Lego", localImage: testImage())
        stub.sendResults = [
            sampleWishlistResponse(id: "w1"),
            WishlistItemResponse(id: "i1", wishlistId: "w1", name: "Lego", description: "", imageUrl: "https://x/y.jpg", isPicked: false, pickedBy: nil, itemLink: "", price: nil, isMostDesired: false)
        ]
        let service = WishlistService(apiService: stub)
        let wishlist = WishlistModel(name: "Birthday", dueDate: Date(), items: [item], userCreateId: "u1")

        let created = try await service.createWishlist(wishList: wishlist)

        #expect(created.id == "w1")
        #expect(stub.sentRoutes.count == 2)
        guard case .uploadItemImage(let wishlistId, let itemId, _) = stub.sentRoutes[1] else {
            Issue.record("expected .uploadItemImage route")
            return
        }
        #expect(wishlistId == "w1")
        #expect(itemId == "i1")
    }

    @Test func createWishlistSwallowsAFailedItemImageUpload() async throws {
        let stub = StubAPIService()
        let item = WishlistItem(id: "i1", name: "Lego", localImage: testImage())
        stub.sendResults = [
            sampleWishlistResponse(id: "w1"),
            WishieError.transport("network down")
        ]
        let service = WishlistService(apiService: stub)
        let wishlist = WishlistModel(name: "Birthday", dueDate: Date(), items: [item], userCreateId: "u1")

        let created = try await service.createWishlist(wishList: wishlist)

        #expect(created.id == "w1")
    }

    @Test func createWishlistPropagatesAFailureFromTheInitialCreateCall() async throws {
        let stub = StubAPIService()
        stub.sendResults = [WishieError.server(statusCode: 400, message: "Invalid item", code: nil)]
        let service = WishlistService(apiService: stub)
        let wishlist = WishlistModel(name: "Birthday", dueDate: Date(), userCreateId: "u1")

        do {
            _ = try await service.createWishlist(wishList: wishlist)
            Issue.record("expected an error to be thrown")
        } catch let error as WishieError {
            #expect(error == .server(statusCode: 400, message: "Invalid item", code: nil))
        }
    }

    @Test func updateWishlistItemUploadsTheNewImageUnderTheWishlistId() async throws {
        let stub = StubAPIService()
        stub.sendResults = [
            WishlistItemResponse(id: "i1", wishlistId: "w1", name: "Lego", description: "", imageUrl: "https://x/old.jpg", isPicked: false, pickedBy: nil, itemLink: "", price: nil, isMostDesired: false),
            WishlistItemResponse(id: "i1", wishlistId: "w1", name: "Lego", description: "", imageUrl: "https://x/new.jpg", isPicked: false, pickedBy: nil, itemLink: "", price: nil, isMostDesired: false)
        ]
        let service = WishlistService(apiService: stub)

        let result = try await service.updateWishlistItem(
            wishlistId: "w1", itemId: "i1", newName: "Lego", newDescription: "",
            newImage: testImage(), newImageLink: "https://x/old.jpg", newPrice: nil, newLink: nil
        )

        #expect(stub.sentRoutes.count == 2)
        guard case .uploadItemImage(let wishlistId, let itemId, _) = stub.sentRoutes[1] else {
            Issue.record("expected .uploadItemImage route")
            return
        }
        #expect(wishlistId == "w1")
        #expect(itemId == "i1")
        #expect(try result.get().image == "https://x/new.jpg")
    }

    @Test func updateWishlistItemKeepsTheExistingImageLinkWhenNoNewImageIsPicked() async throws {
        let stub = StubAPIService()
        stub.sendResults = [
            WishlistItemResponse(id: "i1", wishlistId: "w1", name: "Lego", description: "", imageUrl: "https://x/old.jpg", isPicked: false, pickedBy: nil, itemLink: "", price: nil, isMostDesired: false)
        ]
        let service = WishlistService(apiService: stub)

        let result = try await service.updateWishlistItem(
            wishlistId: "w1", itemId: "i1", newName: "Lego", newDescription: "",
            newImage: nil, newImageLink: "https://x/old.jpg", newPrice: nil, newLink: nil
        )

        #expect(stub.sentRoutes.count == 1)
        guard case .editWishlistItem(_, _, let body) = stub.sentRoutes[0] else {
            Issue.record("expected .editWishlistItem route")
            return
        }
        #expect(body.imageLink == "https://x/old.jpg")
        #expect(try result.get().image == "https://x/old.jpg")
    }

    @Test func updateWishlistInfoSendsTheEditRouteWithADateOnlyDueDate() async throws {
        let stub = StubAPIService()
        stub.sendResults = [sampleWishlistResponse(id: "w1")]
        let service = WishlistService(apiService: stub)
        let dueDate = try #require(WishieDateFormatting.dateOnly.date(from: "2026-09-01"))

        let result = try await service.updateWishlistInfo(
            wishlistId: "w1", name: "Birthday", description: "Party", dueDate: dueDate, themeColor: "coral"
        )

        #expect(try result.get().id == "w1")
        #expect(stub.sentRoutes.count == 1)
        guard case .editWishlist(let wishlistId, let body) = stub.sentRoutes[0] else {
            Issue.record("expected .editWishlist route")
            return
        }
        #expect(wishlistId == "w1")
        #expect(body.name == "Birthday")
        #expect(body.description == "Party")
        #expect(body.dueDate == "2026-09-01")
        #expect(body.colorTheme == "coral")
    }

    @Test func updateWishlistInfoReturnsTheWishieErrorOnFailure() async throws {
        let stub = StubAPIService()
        stub.sendResults = [WishieError.server(statusCode: 404, message: "Wishlist w1 not found", error: "Not Found")]
        let service = WishlistService(apiService: stub)

        let result = try await service.updateWishlistInfo(
            wishlistId: "w1", name: "Birthday", description: "", dueDate: Date(), themeColor: nil
        )

        guard case .failure(let error) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(error == .server(statusCode: 404, message: "Wishlist w1 not found", error: "Not Found"))
    }

    @Test func unpickItemSendsTheUnpickRouteAndMapsTheReleasedItem() async throws {
        let stub = StubAPIService()
        stub.sendResults = [
            WishlistItemResponse(id: "i1", wishlistId: "w1", name: "Lego", description: "", imageUrl: nil, isPicked: false, pickedBy: nil, itemLink: "", price: nil, isMostDesired: false)
        ]
        let service = WishlistService(apiService: stub)

        let item = try await service.unpickItem(wishlistId: "w1", itemId: "i1").get()

        #expect(item.id == "i1")
        #expect(item.isPicked == false)
        #expect(item.pickedUserId == nil)
        guard case .unpickItem(let wishlistId, let itemId) = try #require(stub.sentRoutes.first) else {
            Issue.record("expected .unpickItem route")
            return
        }
        #expect(wishlistId == "w1")
        #expect(itemId == "i1")
    }

    @Test func unpickItemReturnsTheWishieErrorOnFailure() async throws {
        let stub = StubAPIService()
        stub.sendResults = [WishieError.server(statusCode: 403, message: "Item is picked by another user", error: "Forbidden")]
        let service = WishlistService(apiService: stub)

        let result = try await service.unpickItem(wishlistId: "w1", itemId: "i1")

        guard case .failure(let error) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(error.statusCode == 403)
    }

    @Test func deleteWishlistSendsTheDeleteRouteForTheGivenId() async throws {
        let stub = StubAPIService()
        stub.sendResults = [DeleteResponse(success: true)]
        let service = WishlistService(apiService: stub)

        let result = try await service.deleteWishlist(wishlistId: "w1")

        #expect(try result.get())
        #expect(stub.sentRoutes.count == 1)
        guard case .deleteWishlist(let wishlistId) = stub.sentRoutes[0] else {
            Issue.record("expected .deleteWishlist route")
            return
        }
        #expect(wishlistId == "w1")
    }

    @Test func deleteWishlistFailsWhenTheResponseReportsNoSuccess() async throws {
        let stub = StubAPIService()
        stub.sendResults = [DeleteResponse(success: false)]
        let service = WishlistService(apiService: stub)

        let result = try await service.deleteWishlist(wishlistId: "w1")

        guard case .failure(let error) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(error == .invalidResponse)
    }

    @Test func deleteWishlistReturnsTheWishieErrorOnFailure() async throws {
        let stub = StubAPIService()
        stub.sendResults = [WishieError.server(statusCode: 403, message: "Only the owner can delete this wishlist", error: "Forbidden")]
        let service = WishlistService(apiService: stub)

        let result = try await service.deleteWishlist(wishlistId: "w1")

        guard case .failure(let error) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(error == .server(statusCode: 403, message: "Only the owner can delete this wishlist", error: "Forbidden"))
    }

    @Test func leaveWishlistSendsTheLeaveRouteForTheGivenId() async throws {
        let stub = StubAPIService()
        stub.sendResults = [DeleteResponse(success: true)]
        let service = WishlistService(apiService: stub)

        let result = try await service.leaveWishlist(wishListId: "w1")

        #expect(try result.get())
        #expect(stub.sentRoutes.count == 1)
        guard case .leaveWishlist(let wishlistId) = stub.sentRoutes[0] else {
            Issue.record("expected .leaveWishlist route")
            return
        }
        #expect(wishlistId == "w1")
    }

    @Test func leaveWishlistFailsWhenTheResponseReportsNoSuccess() async throws {
        let stub = StubAPIService()
        stub.sendResults = [DeleteResponse(success: false)]
        let service = WishlistService(apiService: stub)

        let result = try await service.leaveWishlist(wishListId: "w1")

        guard case .failure(let error) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(error == .invalidResponse)
    }

    @Test func leaveWishlistReturnsTheWishieErrorWhenNotAMember() async throws {
        let stub = StubAPIService()
        stub.sendResults = [WishieError.server(statusCode: 404, message: "Not a member of this wishlist", error: "Not Found")]
        let service = WishlistService(apiService: stub)

        let result = try await service.leaveWishlist(wishListId: "w1")

        guard case .failure(let error) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(error == .server(statusCode: 404, message: "Not a member of this wishlist", error: "Not Found"))
    }
}
