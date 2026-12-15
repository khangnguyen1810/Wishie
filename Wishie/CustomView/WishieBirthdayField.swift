//
//  WishieBirthdayField.swift
//  Wishie
//

import SwiftUI

/// The Sign up birthday field. Looks like an `WishieTextField`; tapping it opens a date picker sheet.
struct WishieBirthdayField: View {
    @Binding var date: Date
    var label = "Birthday"

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var showPicker = false
    /// The picker edits a copy, so the binding changes only when Done is tapped.
    @State private var draft = Date()

    private var formattedDate: String {
        date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.wishies(.bold, 15))
                .foregroundStyle(Color("obInk"))
                .accessibilityHidden(true)
            Button {
                hideKeyboard()
                draft = date
                showPicker = true
            } label: {
                Text(formattedDate)
                    .font(.wishies(.regular, 17))
                    .foregroundStyle(Color("obInk"))
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .padding(.horizontal, 16)
                    .wishieTextFieldChrome(showPicker ? .focused : .idle)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityValue(formattedDate)
            .accessibilityIdentifier("auth.field.birthday")
        }
        .sheet(isPresented: $showPicker) {
            VStack(spacing: 16) {
                DatePicker(
                    label,
                    selection: $draft,
                    displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                WishieButton(
                    title: "Done",
                    enabled: true,
                    filColor: Color("obInk"),
                    titleColor: .white
                ) {
                    date = draft
                    showPicker = false
                }
                .accessibilityIdentifier("auth.birthdayDoneButton")
            }
            .padding(.horizontal, 30)
            .padding(.top, 16)
            // On iPad the sheet is a wide form sheet; fitted lets it hug the content instead.
            // The ideal width and bottom padding only apply there: iPhone keeps its 340pt detent.
            .frame(idealWidth: isRegularWidth ? 360 : nil)
            .padding(.bottom, isRegularWidth ? 24 : 0)
            .presentationSizing(.fitted)
            .presentationDetents([.height(340)])
            .presentationBackground(Color("obScreenBg"))
        }
    }
}
