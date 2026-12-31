//
//  ItemEditorSheet.swift
//  Wishie
//

import SwiftUI

/// Add or edit one gift while creating a wishlist: photo, name, about, link and price.
/// Works on a copy; nothing changes in the list until Save.
struct ItemEditorSheet: View {
    enum Field: Hashable {
        case name, description, link, price
    }

    let isNew: Bool
    let theme: GradientTheme
    let onSave: (WishlistItem) -> Bool
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: WishlistItem
    @FocusState private var focusedField: Field?

    init(
        item: WishlistItem,
        isNew: Bool,
        theme: GradientTheme,
        onSave: @escaping (WishlistItem) -> Bool,
        onDelete: @escaping () -> Void
    ) {
        self._draft = State(initialValue: item)
        self.isNew = isNew
        self.theme = theme
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isNew ? "New gift" : "Edit gift")
                    .font(.wishiesDisplay(.extraBold, 24))
                    .foregroundStyle(Color.obInk)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                CircleIconButton(systemImage: "xmark", accessibilityLabel: "Close") { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    photoPicker
                    WishieFormField(
                        label: "Name",
                        placeholder: "e.g. Kindle Paperwhite",
                        text: $draft.name,
                        onSubmit: { focusedField = .description },
                        focus: $focusedField,
                        field: .name
                    )
                    WishieFormTextView(
                        label: "About",
                        placeholder: "Size, colour, anything friends should know",
                        text: $draft.description,
                        isOptional: true,
                        focus: $focusedField,
                        field: .description
                    )
                    WishieFormField(
                        label: "Link",
                        placeholder: "https://",
                        text: $draft.itemLink,
                        isOptional: true,
                        keyboardType: .URL,
                        capitalization: .never,
                        onSubmit: { focusedField = .price },
                        focus: $focusedField,
                        field: .link
                    )
                    WishieFormField(
                        label: "Price",
                        placeholder: "e.g. đ500,000",
                        text: priceBinding,
                        isOptional: true,
                        submitLabel: .done,
                        onSubmit: { focusedField = nil },
                        focus: $focusedField,
                        field: .price
                    )
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CreateBottomDock {
                    VStack(spacing: 4) {
                        WishiePrimaryButton(title: isNew ? "Add gift" : "Save", isEnabled: canSave) {
                            if onSave(draft) { dismiss() }
                        }
                        if !isNew {
                            Button(role: .destructive) {
                                onDelete()
                                dismiss()
                            } label: {
                                Text("Delete gift")
                                    .font(.wishies(.bold, 15))
                                    .foregroundStyle(Color.obError)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .background(Color.obScreenBg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationBackground(Color.obScreenBg)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
                    .font(.wishies(.bold, 17))
            }
        }
    }

    private var priceBinding: Binding<String> {
        Binding(
            get: { draft.price ?? "" },
            set: { draft.price = $0.isEmpty ? nil : $0 }
        )
    }

    private var photoPicker: some View {
        ImagePickerBox(
            height: 160,
            selectedImage: $draft.localImage,
            currentImageURL: draft.image,
            editorStyle: .gift(name: draft.name)
        ) {
            ZStack {
                Color(hex: theme.tile)
                if draft.localImage != nil || !(draft.image ?? "").isEmpty {
                    WishieProductImage(localImage: draft.localImage, url: draft.image, placeholderSize: 40)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.plus")
                            .font(.wishiesSymbol(26, weight: .medium))
                        Text("Add a photo")
                            .font(.wishies(.bold, 14))
                    }
                    .foregroundStyle(Color.obInk)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .accessibilityLabel(draft.localImage == nil && (draft.image ?? "").isEmpty ? "Add a photo" : "Change photo")
    }
}

#Preview {
    Color.obScreenBg
        .sheet(isPresented: .constant(true)) {
            ItemEditorSheet(
                item: WishlistItem(name: "Kindle Paperwhite", itemLink: "https://tiki.vn/kindle", price: "đ3,490,000"),
                isNew: false,
                theme: .coral,
                onSave: { _ in true },
                onDelete: {}
            )
        }
}
