// WishieTests/CreateWishlistViewModelTests.swift
import Testing
import Foundation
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

    @Test func descriptionIsCappedAtTwoHundredCharacters() {
        let viewModel = makeViewModel()
        viewModel.description = String(repeating: "a", count: 250)
        #expect(viewModel.description.count == CreateWishlistViewModel.descriptionLimit)
    }
}
