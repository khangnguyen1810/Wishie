//
//  WishieBirthdayField.swift
//  Wishie
//

import SwiftUI

/// The Sign up birthday field. Looks like an `WishieTextField`; tapping it opens a date picker sheet.
struct WishieBirthdayField: View {
    @Binding private var date: Date?
    private let label: String

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var showPicker = false
    /// The picker edits a copy, so the binding changes only when Done is tapped.
    @State private var draft = Date()

    /// For a birthday that may not be known yet.
    init(date: Binding<Date?>, label: String = "Birthday") {
        _date = date
        self.label = label
    }

    init(date: Binding<Date>, label: String = "Birthday") {
        self.init(date: Binding<Date?>(date), label: label)
    }

    /// Where the wheel starts when no date is set. Not today, which Done would save as a birthday.
    private static let unsetPickerStart =
        Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date()

    private var formattedDate: String {
        date?.formatted(.dateTime.day().month(.abbreviated).year()) ?? "Not set"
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
                draft = date ?? Self.unsetPickerStart
                showPicker = true
            } label: {
                Text(formattedDate)
                    .font(.wishies(.regular, 17))
                    .foregroundStyle(date == nil ? Color.darkGrey : Color("obInk"))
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
