import SwiftUI
import SDWebImageSwiftUI

private enum DetailField: Hashable {
    case name, description, price, link
}

private struct FocusableFieldBackground: ViewModifier {
    let fillColor: Color
    let borderColor: Color
    let isFocused: Bool
    var cornerRadius: CGFloat = 10

    func body(content: Content) -> some View {
        content
            .background(fillColor)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: 2)
                    .opacity(isFocused ? 1 : 0)
            )
            .animation(.easeInOut(duration: 0.2), value: isFocused)
    }
}

private extension View {
    func focusableFieldBackground(fillColor: Color, borderColor: Color, isFocused: Bool) -> some View {
        modifier(FocusableFieldBackground(fillColor: fillColor, borderColor: borderColor, isFocused: isFocused))
    }
}

struct WishItemDetailView: View {
    @ObservedObject var viewModel: WishlistDetailViewController
    let wishlistId: String
    @Environment(\.dismiss) private var dismiss
    @State private var keyboardHeight: CGFloat = 0
    @FocusState private var focusedField: DetailField?
    let isEdit: Bool
    var wishItem: WishlistItem? {
        didSet {
            viewModel.newItemName = wishItem?.name ?? ""
            viewModel.newItemRemoteImageUrl = wishItem?.image ?? ""
            viewModel.newItemImage = wishItem?.localImage ?? nil
            viewModel.newItemPrice = wishItem?.price ?? ""
            viewModel.newItemDescription = wishItem?.description ?? ""
            viewModel.newItemLink = wishItem?.itemLink ?? ""
        }
    }
    private var hasImage: Bool {
        viewModel.newItemImage != nil || viewModel.newItemRemoteImageUrl?.isEmpty == false
    }

    private var editPhotoBadge: some View {
        Image(systemName: "pencil")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color(hex: "#5B4A32"))
            .frame(width: 36, height: 36)
            .background(Circle().fill(Color.white))
            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 2)
    }

    var body: some View {
        let primaryColor =  Color(hex: viewModel.wishlistInfo.theme.primary)
        let secondaryColor =  Color(hex: viewModel.wishlistInfo.theme.secondary).lightened(by: 0.85)
        ZStack {
            Color.white.ignoresSafeArea()
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color.gray.opacity(0.4))
                    .frame(width: 40, height: 5)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                
                Text(isEdit ? "Edit item" : "Add a gift idea")
                    .font(.wishies(.bold, 20))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                ImagePickerBox(
                    height: 160,
                    selectedImage: $viewModel.newItemImage,
                    currentImageURL: viewModel.newItemRemoteImageUrl,
                    editorStyle: .gift(name: viewModel.newItemName)
                ) {
                    ZStack(alignment: .bottomTrailing) {
                        Group {
                            if hasImage {
                                WishieProductImage(
                                    localImage: viewModel.newItemImage,
                                    url: viewModel.newItemRemoteImageUrl
                                )
                            } else {
                                VStack(spacing: 8) {
                                    Image("upload")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 32, height: 32)
                                    Text("Add photo")
                                        .font(.wishies(.regular, 14))
                                        .foregroundStyle(.black)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 160)
                        .background(Color.wishiePink)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: secondaryColor.opacity(0.65), radius: 30, x: 0, y: 10)

                        // Sits half outside the artwork, so it stays legible over a busy photo.
                        if hasImage {
                            editPhotoBadge
                                .offset(x: 14, y: 14)
                        }
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 14)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                Text("TITLE")
                    .font(.wishies(.bold, 12))
                    .foregroundStyle(Color(hex: "#8C7A5A"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                TextField("Item name", text: $viewModel.newItemName)
                    .font(.wishies(.bold, 17))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .focused($focusedField, equals: .name)
                    .focusableFieldBackground(fillColor: secondaryColor, borderColor: primaryColor, isFocused: focusedField == .name)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                
                Text("DESCRIPTION")
                    .font(.wishies(.bold, 12))
                    .foregroundStyle(Color(hex: "#8C7A5A"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                TextField("About this item...", text: $viewModel.newItemDescription, axis: .vertical)
                    .font(.wishies(.italic, 14))
                    .lineLimit(2...4)
                    .frame(height: 74, alignment: .topLeading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .focused($focusedField, equals: .description)
                    .focusableFieldBackground(fillColor: secondaryColor, borderColor: primaryColor, isFocused: focusedField == .description)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                
                Text("PRICE")
                    .font(.wishies(.bold, 12))
                    .foregroundStyle(Color(hex: "#8C7A5A"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                TextField("Item's price", text: $viewModel.newItemPrice)
                    .font(.wishies(.bold, 17))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .focused($focusedField, equals: .price)
                    .focusableFieldBackground(fillColor: secondaryColor, borderColor: primaryColor, isFocused: focusedField == .price)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                
                Text("LINK")
                    .font(.wishies(.bold, 12))
                    .foregroundStyle(Color(hex: "#8C7A5A"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                TextField("Paste product link", text: $viewModel.newItemLink)
                    .font(.wishies(.regular, 15))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .focused($focusedField, equals: .link)
                    .focusableFieldBackground(fillColor: secondaryColor, borderColor: primaryColor, isFocused: focusedField == .link)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                
                Spacer()
                
                WishieButton(
                    title: isEdit ? "Save" : "Add to wishlist",
                    enabled: !viewModel.newItemName.trimmingCharacters(in: .whitespaces).isEmpty,
                    filColor: secondaryColor
                ) {
                    Task {
                        if isEdit {
                            await viewModel
                                .editWishlistItem(
                                    wishListId: wishlistId
                                )
                        } else {
                            await viewModel.addNewWishlistItem(wishlistId: wishlistId)
                        }
                        dismiss()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .onTapGesture {
            hideKeyboard()
        }
        .showFullScreenDialog($viewModel.isShowLoading)
    }
}
