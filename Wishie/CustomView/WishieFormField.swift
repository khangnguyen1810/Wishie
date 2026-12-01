//
//  WishieFormField.swift
//  Wishie
//
//  White form fields of the "Warm Refined" screens (Create wishlist, item editor). The auth
//  screens keep `WishieTextField`, whose bordered box and keyboard kinds are auth-specific.
//

import SwiftUI

/// "52/200" counter under a capped text input. Turns into a warning at 90% of the cap.
struct WishieCharacterCounter: Equatable {
    let count: Int
    let limit: Int

    var text: String { "\(count)/\(limit)" }

    var isNearLimit: Bool { count * 10 >= limit * 9 }

    static func clamp(_ text: String, to limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) : text
    }
}

/// White rounded box: no border at rest, 2pt ink border when focused, 2pt error border on error.
private struct WishieFormFieldChrome: ViewModifier {
    let isFocused: Bool
    let hasError: Bool

    private var borderColor: Color {
        if hasError { return .obError }
        return isFocused ? .obInk : .clear
    }

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.wishieWhite))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 2)
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

extension View {
    func wishieFormFieldChrome(isFocused: Bool, hasError: Bool = false) -> some View {
        modifier(WishieFormFieldChrome(isFocused: isFocused, hasError: hasError))
    }
}

/// "Name" / "Description   Optional" label above a form field.
struct WishieFormFieldLabel: View {
    let title: String
    var isOptional: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.wishies(.bold, 14))
                .foregroundStyle(Color.obInk)
            Spacer(minLength: 8)
            if isOptional {
                Text("Optional")
                    .font(.wishies(.bold, 13))
                    .foregroundStyle(HomePalette.mutedText)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Inline error message under a field.
struct WishieFormFieldError: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.wishies(.bold, 13))
            .foregroundStyle(Color.obError)
    }
}

/// Single-line labelled field. Focus is driven by the screen's own `@FocusState` so its keyboard
/// toolbar and submit chain can move between fields.
struct WishieFormField<Field: Hashable>: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isOptional: Bool = false
    var error: String?
    var keyboardType: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization = .sentences
    var submitLabel: SubmitLabel = .next
    var onSubmit: () -> Void = {}
    let focus: FocusState<Field?>.Binding
    let field: Field

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WishieFormFieldLabel(title: label, isOptional: isOptional)
            TextField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(HomePalette.placeholderIcon)
            )
            .font(.wishies(.medium, 17))
            .foregroundStyle(Color.obInk)
            .keyboardType(keyboardType)
            .textInputAutocapitalization(capitalization)
            .submitLabel(submitLabel)
            .onSubmit(onSubmit)
            .focused(focus, equals: field)
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .wishieFormFieldChrome(isFocused: isFocused, hasError: error != nil)
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = field }
            .accessibilityLabel(label)
            .accessibilityHint(error ?? "")
            if let error {
                WishieFormFieldError(message: error)
            }
        }
    }
}

/// Multi-line labelled field, 96pt tall at rest and growing to 5 lines, with a "52/200" counter
/// inside the box. Input past `maxLength` is trimmed.
struct WishieFormTextView<Field: Hashable>: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isOptional: Bool = false
    var maxLength: Int?
    let focus: FocusState<Field?>.Binding
    let field: Field

    private var isFocused: Bool { focus.wrappedValue == field }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WishieFormFieldLabel(title: label, isOptional: isOptional)
            TextField(
                "",
                text: $text,
                prompt: Text(placeholder).foregroundStyle(HomePalette.placeholderIcon),
                axis: .vertical
            )
            .lineLimit(1...5)
            .font(.wishies(.medium, 17))
            .foregroundStyle(Color.obInk)
            .focused(focus, equals: field)
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, maxLength == nil ? 16 : 30)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                if let maxLength {
                    let counter = WishieCharacterCounter(count: text.count, limit: maxLength)
                    Text(counter.text)
                        .font(.wishies(.bold, 12))
                        .foregroundStyle(counter.isNearLimit ? Color.obError : HomePalette.mutedText)
                        .padding(.trailing, 14)
                        .padding(.bottom, 10)
                        .accessibilityLabel("\(text.count) of \(maxLength) characters")
                }
            }
            .wishieFormFieldChrome(isFocused: isFocused)
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = field }
            .onChange(of: text) { _, newValue in
                if let maxLength, newValue.count > maxLength {
                    text = WishieCharacterCounter.clamp(newValue, to: maxLength)
                }
            }
            .accessibilityLabel(label)
        }
    }
}

#Preview {
    struct Demo: View {
        enum Field: Hashable { case name, description, price }
        @State private var name = "Khang's farewell"
        @State private var description = "Things I'd love before I move to Da Nang."
        @State private var price = ""
        @FocusState private var focus: Field?

        var body: some View {
            VStack(spacing: 18) {
                WishieFormField(label: "Name", placeholder: "e.g. My 30th birthday", text: $name, focus: $focus, field: .name)
                WishieFormTextView(
                    label: "Description",
                    placeholder: "What's it for?",
                    text: $description,
                    isOptional: true,
                    maxLength: 200,
                    focus: $focus,
                    field: .description
                )
                WishieFormField(
                    label: "Price",
                    placeholder: "đ500,000",
                    text: $price,
                    isOptional: true,
                    error: "Use numbers only",
                    focus: $focus,
                    field: .price
                )
            }
            .padding(20)
            .background(Color.obScreenBg)
        }
    }
    return Demo()
}
