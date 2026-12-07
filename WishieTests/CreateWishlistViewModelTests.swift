// WishieTests/CreateWishlistViewModelTests.swift
import Testing
import Foundation
import SwiftUI
import UIKit
@testable import Wishie

extension UserDefaultsSharingTests {
    @MainActor
    @Suite
    struct CreateWishlistViewModelTests {
        @Test func saveItemReturnsTheCreatedWishlistOnSuccess() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            let created = WishlistModel(id: "w1", name: "Birthday", dueDate: Date(), userCreateId: "u1")
            mockService.createWishlistResult = .success(created)
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"

            let result = try await viewModel.saveItem()

            #expect(result.id == "w1")
            #expect(mockService.lastCreatedWishlist?.name == "Birthday")
            #expect(mockService.lastCreatedWishlist?.themeColor == "coral", "the preselected theme is sent")
        }

        // Owner report: picked Mint on the Vibe step, Home showed Green.
        @Test func saveItemSendsTheThemeAndGiftOrderShownInThePreview() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Test wl"
            viewModel.items = ["PS5 controller", "Pan", "Shopee", "Kohaku r1"].map { WishlistItem(name: $0) }
            viewModel.selectedTheme = .mint
            let preview = viewModel.draftWishlist(userId: "u1")

            _ = try await viewModel.saveItem()

            let sent = try #require(mockService.lastCreatedWishlist)
            #expect(sent.themeColor == "mint")
            #expect(sent.theme == preview.theme)
            #expect(sent.items.map(\.id) == preview.items.map(\.id))
        }

        @Test func saveItemThrowsWhenTheServiceFails() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            mockService.createWishlistResult = .failure(WishieError.transport("no network"))
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"

            do {
                _ = try await viewModel.saveItem()
                Issue.record("expected an error to be thrown")
            } catch let error as WishieError {
                #expect(error == .transport("no network"))
            }
        }

        @Test func saveItemMarksTheTopWishOnTheCreatedList() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            mockService.createWishlistResult = .success(WishlistModel(id: "w1", name: "Birthday", userCreateId: "u1"))
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"
            viewModel.items = [WishlistItem(id: "a", name: "Book"), WishlistItem(id: "b", name: "Switch")]
            viewModel.toggleTopWish(itemId: "b")

            _ = try await viewModel.saveItem()

            #expect(mockService.setMostDesiredCalls.count == 1)
            #expect(mockService.setMostDesiredCalls.first?.wishlistId == "w1")
            #expect(mockService.setMostDesiredCalls.first?.itemId == "b")
            #expect(mockService.setMostDesiredCalls.first?.isMostDesired == true)
        }

        @Test func saveItemSkipsTheTopWishCallWithoutATopWish() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"
            viewModel.items = [WishlistItem(id: "a", name: "Book")]

            _ = try await viewModel.saveItem()

            #expect(mockService.setMostDesiredCalls.isEmpty)
        }

        @Test func aFailedTopWishCallStillReturnsTheCreatedList() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            mockService.createWishlistResult = .success(WishlistModel(id: "w1", name: "Birthday", userCreateId: "u1"))
            mockService.setMostDesiredFailure = .transport("offline")
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"
            viewModel.items = [WishlistItem(id: "a", name: "Book")]
            viewModel.toggleTopWish(itemId: "a")

            let result = try await viewModel.saveItem()

            #expect(result.id == "w1", "the list exists; only the star is lost")
        }

        @Test func aFailedTopWishCallLeavesTheSuccessCardWithoutATopWish() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            mockService.createWishlistResult = .success(
                WishlistModel(id: "w1", name: "Birthday", items: [WishlistItem(id: "a", name: "Book")], userCreateId: "u1")
            )
            mockService.setMostDesiredFailure = .transport("offline")
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"
            viewModel.items = [WishlistItem(id: "a", name: "Book")]
            viewModel.toggleTopWish(itemId: "a")

            let card = viewModel.successWishlist(from: try await viewModel.saveItem())

            #expect(card.items.contains(where: \.isMostDesired) == false, "the star wasn't saved, so the card must not show it")
        }

        @Test func aSavedTopWishShowsOnTheSuccessCard() async throws {
            UserDefaults.standard.set("u1", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mockService = MockWishlistService()
            mockService.createWishlistResult = .success(
                WishlistModel(id: "w1", name: "Birthday", items: [WishlistItem(id: "a", name: "Book"), WishlistItem(id: "b", name: "Lamp")], userCreateId: "u1")
            )
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"
            viewModel.items = [WishlistItem(id: "a", name: "Book"), WishlistItem(id: "b", name: "Lamp")]
            viewModel.toggleTopWish(itemId: "b")

            let card = viewModel.successWishlist(from: try await viewModel.saveItem())

            #expect(card.items.filter(\.isMostDesired).map(\.id) == ["b"])
        }

        @Test func saveItemThrowsWhenNoUserIsLoggedIn() async throws {
            UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey)
            let mockService = MockWishlistService()
            let viewModel = CreateWishlistViewModel(createWishListService: mockService)
            viewModel.name = "Birthday"

            do {
                _ = try await viewModel.saveItem()
                Issue.record("expected an error to be thrown")
            } catch {
                #expect(mockService.lastCreatedWishlist == nil)
            }
        }
    }
}

/// Flow state of the Create screen that never reads `UserDefaults`.
@MainActor
@Suite
struct CreateWishlistFlowTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return calendar
    }()
    private var now: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 15, minute: 30))!
    }

    private func makeViewModel() -> CreateWishlistViewModel {
        let now = now
        return CreateWishlistViewModel(
            createWishListService: MockWishlistService(),
            productMetadataService: MockProductMetadataService(),
            calendar: calendar,
            now: { now }
        )
    }

    // MARK: - Defaults

    @Test func themeIsPreselectedSoCreateIsNeverBlocked() {
        #expect(makeViewModel().selectedTheme == .coral)
    }

    @Test func dueDateDefaultsToOneWeekFromToday() {
        let viewModel = makeViewModel()
        let expected = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
        #expect(calendar.isDate(viewModel.dueDate, inSameDayAs: expected))
    }

    @Test func flowStartsOnBasics() {
        #expect(makeViewModel().step == .basics)
    }

    // MARK: - Steps

    @Test func basicsNeedsANonBlankName() {
        let viewModel = makeViewModel()
        #expect(viewModel.isPrimaryActionEnabled == false)
        viewModel.name = "   "
        #expect(viewModel.isPrimaryActionEnabled == false)
        viewModel.name = " Birthday "
        #expect(viewModel.isPrimaryActionEnabled)
    }

    @Test func nextIsRefusedOnBasicsWithoutAName() {
        let viewModel = makeViewModel()
        #expect(viewModel.goToNextStep() == false)
        #expect(viewModel.step == .basics)
    }

    @Test func nextWalksBasicsGiftsVibeThenStops() {
        let viewModel = makeViewModel()
        viewModel.name = "Birthday"
        #expect(viewModel.goToNextStep())
        #expect(viewModel.step == .gifts)
        #expect(viewModel.isPrimaryActionEnabled, "gifts are optional")
        #expect(viewModel.goToNextStep())
        #expect(viewModel.step == .vibe)
        #expect(viewModel.isPrimaryActionEnabled)
        #expect(viewModel.goToNextStep() == false, "the last step creates instead of moving on")
        #expect(viewModel.step == .vibe)
    }

    @Test func backReturnsFalseOnTheFirstStepSoTheScreenDismisses() {
        let viewModel = makeViewModel()
        viewModel.name = "Birthday"
        viewModel.goToNextStep()
        #expect(viewModel.goToPreviousStep())
        #expect(viewModel.step == .basics)
        #expect(viewModel.goToPreviousStep() == false)
    }

    @Test func closingAnEmptyDraftDismissesWithoutAsking() {
        let viewModel = makeViewModel()
        viewModel.name = "Birthday"
        #expect(viewModel.goBack() == .dismiss)
    }

    @Test func closingADraftWithGiftsAsksFirst() {
        let viewModel = makeViewModel()
        viewModel.items = [WishlistItem(id: "a", name: "Book")]
        #expect(viewModel.goBack() == .confirmDiscard)
        #expect(viewModel.step == .basics)
    }

    @Test func backOnALaterStepMovesBackEvenWithGifts() {
        let viewModel = makeViewModel()
        viewModel.name = "Birthday"
        viewModel.items = [WishlistItem(id: "a", name: "Book")]
        viewModel.goToNextStep()
        #expect(viewModel.goBack() == .movedBack)
        #expect(viewModel.step == .basics)
    }

    // MARK: - Step direction (drives the slide transition)

    @Test func flowStartsMovingForward() {
        #expect(makeViewModel().stepDirection == .forward)
    }

    @Test func nextMovesForwardAndBackMovesBackward() {
        let viewModel = makeViewModel()
        viewModel.name = "Birthday"
        viewModel.goToNextStep()
        #expect(viewModel.stepDirection == .forward)
        viewModel.goToNextStep()
        #expect(viewModel.stepDirection == .forward)
        #expect(viewModel.goBack() == .movedBack)
        #expect(viewModel.stepDirection == .backward, "vibe → gifts slides in from the left")
        #expect(viewModel.goBack() == .movedBack)
        #expect(viewModel.stepDirection == .backward, "gifts → basics slides in from the left")
        viewModel.goToNextStep()
        #expect(viewModel.stepDirection == .forward)
    }

    @Test func refusedMovesKeepTheDirection() {
        let viewModel = makeViewModel()
        viewModel.name = "Birthday"
        viewModel.goToNextStep()
        _ = viewModel.goBack()
        #expect(viewModel.goToPreviousStep() == false)
        #expect(viewModel.stepDirection == .backward)
        viewModel.name = ""
        #expect(viewModel.goToNextStep() == false)
        #expect(viewModel.stepDirection == .backward, "a blocked Next does not change the direction")
    }

    @Test func forwardSlidesInFromTheRightAndBackwardFromTheLeft() {
        #expect(CreateWishlistStepDirection.forward.insertionEdge == .trailing)
        #expect(CreateWishlistStepDirection.forward.removalEdge == .leading)
        #expect(CreateWishlistStepDirection.backward.insertionEdge == .leading)
        #expect(CreateWishlistStepDirection.backward.removalEdge == .trailing)
    }

    @Test(arguments: [
        (TransitionPhase.identity, CreateWishlistStepDirection.forward, CGFloat(0)),
        (.identity, .backward, 0),
        (.willAppear, .forward, 1),
        (.didDisappear, .forward, -1),
        (.willAppear, .backward, -1),
        (.didDisappear, .backward, 1)
    ])
    func slideOffsetSignMatchesPhaseAndDirection(
        phase: TransitionPhase,
        direction: CreateWishlistStepDirection,
        expectedSign: CGFloat
    ) {
        #expect(CreateStepSlideTransition.offsetSign(phase: phase, direction: direction) == expectedSign)
    }

    @Test func stepCopyMatchesTheSpec() {
        #expect(CreateWishlistStep.basics.progressLabel == "Step 1 of 3")
        #expect(CreateWishlistStep.gifts.accessibilityProgress == "Step 2 of 3, Gifts")
        #expect(CreateWishlistStep.basics.primaryActionTitle == "Next: add gifts")
        #expect(CreateWishlistStep.gifts.primaryActionTitle == "Next: pick a vibe")
        #expect(CreateWishlistStep.vibe.primaryActionTitle == "Create wishlist")
    }

    // MARK: - Due date

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func defaultDueDateIsTheOneWeekChip() {
        #expect(makeViewModel().selectedQuickPick == .oneWeek)
    }

    @Test func oneMonthChipMovesTheDateAMonthOut() {
        let viewModel = makeViewModel()
        viewModel.applyQuickPick(.oneMonth)
        #expect(calendar.isDate(viewModel.dueDate, inSameDayAs: day(2027, 1, 1)))
        #expect(viewModel.selectedQuickPick == .oneMonth)
    }

    @Test func oneWeekChipMovesTheDateBack() {
        let viewModel = makeViewModel()
        viewModel.applyQuickPick(.oneMonth)
        viewModel.applyQuickPick(.oneWeek)
        #expect(calendar.isDate(viewModel.dueDate, inSameDayAs: day(2026, 12, 8)))
    }

    @Test func anyOtherDateSelectsThePickADateChip() {
        let viewModel = makeViewModel()
        viewModel.dueDate = day(2026, 12, 25)
        #expect(viewModel.selectedQuickPick == .custom)
        viewModel.applyQuickPick(.custom)
        #expect(calendar.isDate(viewModel.dueDate, inSameDayAs: day(2026, 12, 25)), "Pick a date opens the sheet, it doesn't move the date")
    }

    @Test func dueDateRowTextReadsLikeTheSpec() {
        let viewModel = makeViewModel()
        viewModel.dueDate = day(2026, 12, 25)
        #expect(viewModel.dueDateText.title == "Fri, 25 Dec 2026")
        #expect(viewModel.dueDateText.month == "DEC")
        #expect(viewModel.dueDateText.day == "25")
        #expect(viewModel.dueDateText.countdown == "24 days left")
    }

    @Test func quickPickTitles() {
        #expect(DueDateQuickPick.allCases.map(\.title) == ["In 1 week", "In 1 month", "Pick a date"])
    }

    // MARK: - Gifts

    @Test func toggleTopWishKeepsAtMostOne() {
        let viewModel = makeViewModel()
        viewModel.items = [WishlistItem(id: "a"), WishlistItem(id: "b")]
        viewModel.toggleTopWish(itemId: "a")
        viewModel.toggleTopWish(itemId: "b")
        #expect(viewModel.items.filter(\.isMostDesired).map(\.id) == ["b"])
        viewModel.toggleTopWish(itemId: "b")
        #expect(viewModel.items.contains(where: \.isMostDesired) == false)
    }

    @Test func savingANewGiftAppendsIt() {
        let viewModel = makeViewModel()
        viewModel.items = [WishlistItem(id: "a", name: "Book")]
        viewModel.saveGift(WishlistItem(id: "b", name: "Switch"))
        #expect(viewModel.items.map(\.id) == ["a", "b"])
    }

    @Test func savingAnExistingGiftReplacesItInPlace() {
        let viewModel = makeViewModel()
        viewModel.items = [WishlistItem(id: "a", name: "Book"), WishlistItem(id: "b", name: "Switch")]
        viewModel.saveGift(WishlistItem(id: "a", name: "Kindle"))
        #expect(viewModel.items.map(\.name) == ["Kindle", "Switch"])
    }

    @Test func savingAGiftAsTopWishClearsTheOldOne() {
        let viewModel = makeViewModel()
        viewModel.items = [WishlistItem(id: "a", isMostDesired: true), WishlistItem(id: "b")]
        viewModel.saveGift(WishlistItem(id: "b", name: "Switch", isMostDesired: true))
        #expect(viewModel.items.filter(\.isMostDesired).map(\.id) == ["b"])
    }

    @Test func savingAGiftWithABlankNameIsRefused() {
        let viewModel = makeViewModel()
        #expect(viewModel.saveGift(WishlistItem(id: "a", name: "  ")) == false)
        #expect(viewModel.items.isEmpty)
    }

    @Test func deleteGiftRemovesIt() {
        let viewModel = makeViewModel()
        viewModel.items = [WishlistItem(id: "a"), WishlistItem(id: "b")]
        viewModel.deleteGift(itemId: "a")
        #expect(viewModel.items.map(\.id) == ["b"])
    }

    @Test func giftCaptionShowsPriceAndShopHost() {
        #expect(GiftCaption.text(price: "đ1,390,000", link: "https://www.herogame.vn/switch-2") == "đ1,390,000 · herogame.vn")
        #expect(GiftCaption.text(price: nil, link: "") == "No price yet")
        #expect(GiftCaption.text(price: "  ", link: "not a link") == "No price yet")
        #expect(GiftCaption.text(price: nil, link: "https://tiki.vn/p/1") == "No price yet · tiki.vn")
        #expect(GiftCaption.text(price: "$20", link: "") == "$20")
    }

    // MARK: - Draft

    @Test func draftCarriesTheFormAndTheTheme() {
        let viewModel = makeViewModel()
        viewModel.name = "  Khang's farewell "
        viewModel.description = "Bye"
        viewModel.selectedTheme = .mint
        viewModel.items = [WishlistItem(id: "a", name: "Switch")]

        let draft = viewModel.draftWishlist(userId: "u1")

        #expect(draft.name == "Khang's farewell")
        #expect(draft.description == "Bye")
        #expect(draft.themeColor == "mint")
        #expect(draft.items.map(\.id) == ["a"])
        #expect(draft.userCreateId == "u1")
        #expect(draft.dueDate == viewModel.dueDate)
    }

    @Test func previewLabelNamesListThemeAndDate() {
        let viewModel = makeViewModel()
        viewModel.name = "Khang's farewell"
        viewModel.selectedTheme = .mint
        viewModel.dueDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 25))!
        #expect(viewModel.previewAccessibilityLabel == "Preview: Khang's farewell, Mint, 25 December")
    }

    // MARK: - Success card

    @Test func successCardKeepsLocalPhotosTheServerHasNotReturnedYet() {
        let viewModel = makeViewModel()
        let photo = UIImage()
        viewModel.items = [WishlistItem(id: "a", name: "Book", isMostDesired: true, localImage: photo)]
        let saved = WishlistModel(id: "w1", name: "Birthday", items: [WishlistItem(id: "a", name: "Book")], themeColor: "mint", userCreateId: "u1")

        let card = viewModel.successWishlist(from: saved)

        #expect(card.id == "w1")
        #expect(card.themeColor == "mint")
        #expect(card.items.first?.localImage === photo)
    }

    @Test func successCardFallsBackToDraftGiftsWhenTheResponseHasNone() {
        let viewModel = makeViewModel()
        viewModel.selectedTheme = .grape
        viewModel.items = [WishlistItem(id: "a", name: "Book"), WishlistItem(id: "b", name: "Lamp")]
        let saved = WishlistModel(id: "w1", name: "Birthday", userCreateId: "u1")

        let card = viewModel.successWishlist(from: saved)

        #expect(card.items.map(\.id) == ["a", "b"])
        #expect(card.themeColor == "grape")
    }

    @Test func descriptionIsCappedAtTwoHundredCharacters() {
        let viewModel = makeViewModel()
        viewModel.description = String(repeating: "a", count: 250)
        #expect(viewModel.description.count == CreateWishlistViewModel.descriptionLimit)
    }
}
