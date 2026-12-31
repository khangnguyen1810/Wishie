//
//  PhotoSourceSheet.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import SwiftUI

/// Asks what to do with a photo spot: edit the photo that is there, pick another one or take one.
struct PhotoSourceSheet: View {
    let hasPhoto: Bool
    let options: [PhotoSource]
    let onSelect: (PhotoSource) -> Void

    @State private var contentHeight: CGFloat = 280

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(hasPhoto ? "Change photo" : "Add a photo")
                    .font(.wishiesDisplay(.bold, 22, relativeTo: .title2))
                    .foregroundStyle(Color.obInk)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 4)
                ForEach(options) { option in
                    PhotoSourceRow(option: option) { onSelect(option) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 20)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.obScreenBg)
    }
}

private struct PhotoSourceRow: View {
    let option: PhotoSource
    let action: () -> Void

    private var title: String {
        switch option {
        case .current: "Edit current photo"
        case .library: "Choose from library"
        case .camera: "Take a photo"
        }
    }

    private var systemImage: String {
        switch option {
        case .current: "crop.rotate"
        case .library: "photo.on.rectangle"
        case .camera: "camera"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.wishiesSymbol(17, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lightYellow))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.wishies(.bold, 16))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.obInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.wishieWhite))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    Color.obScreenBg.sheet(isPresented: .constant(true)) {
        PhotoSourceSheet(hasPhoto: true, options: [.current, .library, .camera]) { _ in }
    }
}
