//
//  WishlistStatTile.swift
//  Wishie
//

import SwiftUI

/// A small value + label tile in the iPad detail header (e.g. "6/8" over "picked").
struct WishlistStatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.wishiesDisplay(.extraBold, 22))
                .foregroundStyle(Color.obInk)
            Text(label)
                .font(.wishies(.bold, 12))
                .foregroundStyle(Color.darkGrey)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minWidth: 88, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.obScreenBg))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HStack(spacing: 12) {
        WishlistStatTile(value: "8", label: "items")
        WishlistStatTile(value: "3/8", label: "picked")
        WishlistStatTile(value: "12 days", label: "to go")
    }
    .padding()
    .background(Color.white)
}
