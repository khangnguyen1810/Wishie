//
//  DueDateRow.swift
//  Wishie
//

import SwiftUI

/// One tappable white row for a due date: a small calendar tile, the full date and how far away it is.
/// At accessibility text sizes the caption wraps under the title instead of truncating.
struct DueDateRow: View {
    let text: DueDateText
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                calendarTile
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.title)
                        .font(.wishies(.bold, 16))
                        .foregroundStyle(Color.obInk)
                    Text(text.countdown)
                        .font(.wishies(.bold, 13))
                        .foregroundStyle(HomePalette.mutedText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.wishiesSymbol(14, weight: .bold))
                    .foregroundStyle(HomePalette.placeholderIcon)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.wishieWhite))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Due date, \(text.title), \(text.countdown)")
        .accessibilityHint("Opens a calendar")
        .accessibilityAddTraits(.isButton)
    }

    private var calendarTile: some View {
        VStack(spacing: -2) {
            Text(text.month)
                .font(.wishies(.bold, 8))
                .foregroundStyle(HomePalette.mutedText)
            Text(text.day)
                .font(.wishiesDisplay(.extraBold, 15))
                .foregroundStyle(HomePalette.accent)
        }
        .frame(width: 40, height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(HomePalette.emptyTile))
    }
}

/// Medium sheet with a graphical calendar from today onwards and a Done button.
struct DueDatePickerSheet: View {
    @Binding var date: Date
    let minimumDate: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            DatePicker("Due date", selection: $date, in: minimumDate..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(HomePalette.accent)
                .labelsHidden()
            WishiePrimaryButton(title: "Done") { dismiss() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(Color.obScreenBg)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.obScreenBg)
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    VStack {
        DueDateRow(text: DueDateText(month: "DEC", day: "25", title: "Fri, 25 Dec 2026", countdown: "24 days left")) {}
    }
    .padding(20)
    .background(Color.obScreenBg)
}
