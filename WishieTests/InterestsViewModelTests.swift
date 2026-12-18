//
//  InterestsViewModelTests.swift
//  WishieTests
//

import Testing
@testable import Wishie

@MainActor
struct InterestsViewModelTests {
    /// Saving nothing would leave the user without interests, so interests setup would come
    /// back on every login.
    @Test func cannotSaveWithNoInterestSelected() {
        let viewModel = InterestsViewModel(authService: MockAuthenticateService())
        #expect(viewModel.canSave == false)
    }

    @Test func canSaveOnceAnInterestIsSelected() throws {
        let viewModel = InterestsViewModel(authService: MockAuthenticateService())
        let item = try #require(viewModel.categories.first?.items.first)

        viewModel.toggle(item: item)

        #expect(viewModel.canSave)
    }

    @Test func cannotSaveWhileSaving() {
        let viewModel = InterestsViewModel(existingInterests: ["books"], authService: MockAuthenticateService())
        viewModel.isLoading = true
        #expect(viewModel.canSave == false)
    }

    @Test func saveWithNoInterestSelectedDoesNothing() async {
        let viewModel = InterestsViewModel(authService: MockAuthenticateService())

        await viewModel.saveInterests()

        #expect(viewModel.isSaveSuccess == false)
        #expect(viewModel.errorMessage.isEmpty)
    }
}
