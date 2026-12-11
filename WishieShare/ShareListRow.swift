//
//  ShareListRow.swift
//  WishieShare
//

import SwiftUI

/// One selectable list in the "Add to list" picker: radio, theme dot, name and days left.
struct ShareListRow: View {
    let option: ShareListOption
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                radio
                Circle()
                    .fill(themeColor)
                    .frame(width: 14, height: 14)
                Text(option.name)
                    .font(.wishies(.bold, 17, relativeTo: .body))
                    .foregroundStyle(Color.obInk)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(option.daysLeftText)
                    .font(.wishies(.medium, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.darkGrey)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? Color.lightYellow : Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.obInk.opacity(isSelected ? 1 : 0.12), lineWidth: isSelected ? 2 : 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ShareSheetRules.accessibilityLabel(for: option, isSelected: isSelected))
        // "selected" is already in the label (spec wording), so no `.isSelected` trait: VoiceOver would say it twice.
        .accessibilityAddTraits(.isButton)
    }

    private var radio: some View {
        ZStack {
            Circle()
                .strokeBorder(Color.obInk, lineWidth: 2)
            if isSelected {
                Circle()
                    .fill(Color.obInk)
                    .padding(5)
            }
        }
        .frame(width: 22, height: 22)
    }

    /// Same `GradientTheme` lookup as the widget's palette, falling back to coral for unknown themes.
    private var themeColor: Color {
        Color(hex: (GradientTheme(rawValue: option.theme) ?? .coral).primary)
    }
}

#Preview {
    VStack(spacing: 10) {
        ShareListRow(
            option: ShareListOption(id: "w1", name: "Birthday Bash", theme: "gold", daysLeftText: "12d"),
            isSelected: true,
            action: {}
        )
        ShareListRow(
            option: ShareListOption(id: "w2", name: "Tết 2027", theme: "mint", daysLeftText: "53d"),
            isSelected: false,
            action: {}
        )
    }
    .padding()
    .background(Color.obScreenBg)
}
