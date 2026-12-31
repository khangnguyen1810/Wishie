//
//  PhotoSourceTests.swift
//  WishieTests
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import Testing
@testable import Wishie

struct PhotoSourceTests {
    @Test func aPhotoCanBeEditedOrReplaced() {
        #expect(PhotoSource.options(hasPhoto: true, isCameraAvailable: true) == [.current, .library, .camera])
    }

    @Test func withoutAPhotoThereIsNothingToEdit() {
        #expect(PhotoSource.options(hasPhoto: false, isCameraAvailable: true) == [.library, .camera])
    }

    @Test func theCameraIsOnlyOfferedWhenThereIsOne() {
        #expect(PhotoSource.options(hasPhoto: true, isCameraAvailable: false) == [.current, .library])
        #expect(PhotoSource.options(hasPhoto: false, isCameraAvailable: false) == [.library])
    }
}
