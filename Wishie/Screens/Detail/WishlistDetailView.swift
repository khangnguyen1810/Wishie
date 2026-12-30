//
//  WishlistDetailScreen.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 18/3/26.
//

import SwiftUI
import DotLottie
import SDWebImageSwiftUI

private struct SheetHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = .zero
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// Sizing rules for Detail's content on wide windows.
enum WishlistDetailLayout {
    /// Widest the content column grows to in `.column` mode; the header and white background still span the window.
    static let contentMaxWidth: CGFloat = 720

    static func itemColumnCount(mode: WindowLayoutMode, isAccessibilitySize: Bool) -> Int {
        // Large text needs the room, so accessibility sizes always fall back to two columns.
        guard !isAccessibilitySize else { return 2 }
        switch mode {
        case .phone: return 2
        case .column: return 3
        case .split: return 4
        }
    }
}

/// Why Detail asks its host to close it.
enum WishlistDetailCloseReason {
    case back
    case noLongerMember
}

struct WishlistDetailView: View {
    @State private var offsetY: CGFloat = 0
    @State private var channelExpnand: Bool = true
    @State private var appExpnand: Bool = true
    @State private var sheetHeight: CGFloat = .zero
    @State private var showSuggestGiftsSheet: Bool = false
    @State private var isEditing: Bool = false
    @State private var hasAppliedInitialWishlist: Bool = false
    @State private var showLinkNotValidOrNotExist: Bool = false
    /// A pick dialog to show once the item sheet has finished closing (set by the sheet's buttons,
    /// consumed by its `onDismiss`), so the dialog never lands on top of a sheet still animating out.
    @State private var dialogAfterItemSheet: ItemSheetFollowUp?
    @StateObject private var viewModel: WishlistDetailViewController = WishlistDetailViewController()
    @EnvironmentObject private var shareDrainPresenter: ShareDrainPresenter
    @Namespace private var ns
    @Environment(\.windowLayoutMode) private var layoutMode
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var isTitleFocused: Bool
    let wishlistId: String
    let wishlist: WishlistModel?
    let owner: UserModel?
    let showsBackButton: Bool
    let onClose: (WishlistDetailCloseReason) -> Void
    let onWishlistChange: (WishlistModel) -> Void
    let onEditInfo: (() -> Void)?
    var currentUserId: String? {
        UserDefaults.standard.string(forKey: WishieConstants.userIdKey)
    }

    init(
        wishlistId: String,
        wishlist: WishlistModel?,
        owner: UserModel?,
        showsBackButton: Bool = true,
        onClose: @escaping (WishlistDetailCloseReason) -> Void,
        onWishlistChange: @escaping (WishlistModel) -> Void = { _ in },
        onEditInfo: (() -> Void)? = nil
    ) {
        self.wishlistId = wishlistId
        self.wishlist = wishlist
        self.owner = owner
        self.showsBackButton = showsBackButton
        self.onClose = onClose
        self.onWishlistChange = onWishlistChange
        self.onEditInfo = onEditInfo
    }

    var body: some View {
        // One view hierarchy for both bodies, with the sheets and dialogs attached once below,
        // so rotating or resizing between phone and wide keeps open sheets and typed text.
        Group {
            if layoutMode == .phone {
                phoneBody
            } else {
                wideBody
            }
        }
        .sheet(isPresented: $viewModel.showBottomSheet, onDismiss: presentDialogAfterItemSheet) {
            bottomSheet()
                .onPreferenceChange(SheetHeightPreferenceKey.self) { height in
                    sheetHeight = height
                }
                .presentationDetents([.height(sheetHeight)])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(26)
        }
        .fullScreenCover(isPresented: $viewModel.isSharing) {
            WishlistQRCodeView(wishlist: viewModel.wishlistInfo)
        }
        .sheet(isPresented: $viewModel.showAddItemOptionSheet) {
            AddItemOptionSheet(
                onPasteLink: {
                    viewModel.showAddItemOptionSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        viewModel.showAddItemPasteLinkSheet = true
                    }
                },
                onManual: {
                    viewModel.showAddItemOptionSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        viewModel.showAddItemManualSheet = true
                    }
                },
                onSuggestGifts: {
                    viewModel.showAddItemOptionSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showSuggestGiftsSheet = true
                    }
                }
            )
            .navigationTransition(.zoom(sourceID: "addButton", in: ns))
            // iPad shows a wide floating form sheet: fitted hugs the options instead, with room
            // above the grabber. Its height is the content's, so the 340pt detent is iPhone-only
            // (on iPad it would clip the last option once the top padding is added).
            .padding(.top, layoutMode == .phone ? 0 : 16)
            .frame(idealWidth: layoutMode == .phone ? nil : 420)
            .presentationSizing(.fitted)
            .presentationDetents(layoutMode == .phone ? [.height(340)] : [.large])
        }
        .sheet(
            isPresented: $viewModel.showAddItemManualSheet,
            onDismiss: {
                viewModel.newItemName = ""
                viewModel.newItemDescription = ""
                viewModel.newItemImage = nil
                viewModel.newItemLink = ""
                viewModel.newItemRemoteImageUrl = nil
                viewModel.metadataFetchError = nil
            }
        ) {
            WishItemDetailView(viewModel: viewModel, wishlistId: wishlist?.id ?? wishlistId, isEdit: false)
                .environmentObject(viewModel)
                .presentationDetents([.large])
        }
        .sheet(
            isPresented: $viewModel.showAddItemPasteLinkSheet,
            onDismiss: {
                viewModel.newItemName = ""
                viewModel.newItemDescription = ""
                viewModel.newItemImage = nil
                viewModel.newItemLink = ""
                viewModel.newItemRemoteImageUrl = nil
                viewModel.metadataFetchError = nil
            }
        ) {
            AddItemPasteLinkDetailSheet(viewModel: viewModel, wishlistId: wishlist?.id ?? wishlistId)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showSuggestGiftsSheet) {
            GiftSuggestionsSheet(
                existingItemNames: GiftSuggestionInputBuilder.existingItemNames(from: viewModel.wishlistInfo.items)
            ) { item in
                do {
                    try await viewModel.addSuggestedItem(item, wishlistId: viewModel.wishlistInfo.id)
                    return true
                } catch {
                    viewModel.errorMessage = error.localizedDescription
                    viewModel.isShowError = true
                    return false
                }
            }
            .presentationDetents([.large])
        }
        .sheet(
            isPresented: $viewModel.showEditItemSheet,
            onDismiss: {
                viewModel.newItemName = ""
                viewModel.newItemDescription = ""
                viewModel.newItemImage = nil
                viewModel.newItemLink = ""
                viewModel.newItemRemoteImageUrl = nil
                viewModel.newItemPrice = ""
                viewModel.metadataFetchError = nil
            }
        ) {
            WishItemDetailView(viewModel: viewModel, wishlistId: wishlist?.id ?? wishlistId, isEdit: true, wishItem: viewModel.itemSelected)
                .environmentObject(viewModel)
                .presentationDetents([.large])
        }
        .showFullScreenDialog($viewModel.isShowLoading)
        .showDialogIfNeeded(
            $viewModel.isShowError,
            title: "General Error",
            message: viewModel.errorMessage
        )
        .showDialogIfNeeded(
            $showLinkNotValidOrNotExist,
            title: "Not have a link",
            message: "This item doesn't have a link yet."
        )
        .showDialogIfNeeded(
            $viewModel.showDeleteConfirmation,
            title: "Delete item?",
            message: "This action cannot be undone.",
            showCancel: true,
            onOk: {
                Task {
                    let wId = viewModel.wishlistInfo.id
                    await viewModel.deleteWishlistItem(wishlistId: wId)
                }
            },
            onCancel: {
                viewModel.showBottomSheet = true
            }
        )
        .showDialogIfNeeded(
            $viewModel.showReplaceMostDesiredConfirmation,
            title: "Replace most desired?",
            message: "\"\(viewModel.currentMostDesiredItem?.name ?? "")\" is currently your most desired gift. Marking \"\(viewModel.itemSelected.name)\" will replace it.",
            showCancel: true,
            onOk: {
                Task {
                    await viewModel.setDesired(
                        wishlistId: viewModel.wishlistInfo.id,
                        isDesired: true
                    )
                }
            },
            onCancel: {
                viewModel.showBottomSheet = true
            }
        )
        .showDialogIfNeeded(
            $viewModel.showReserveConfirmation,
            title: "Reserve this gift?",
            message: "Do you want to select this gift?",
            showCancel: true,
            onOk: {
                Task {
                    let wId = viewModel.wishlistInfo.id
                    await viewModel.pickItem(wishlistId: wId)
                }
            },
            onCancel: {
                viewModel.showBottomSheet = true
            }
        )
        .showDialogIfNeeded(
            $viewModel.showUnpickConfirmation,
            title: "Unpick this gift?",
            message: "Other members will be able to pick \"\(viewModel.itemSelected.name)\" again.",
            showCancel: true,
            onOk: {
                Task {
                    await viewModel.unpickItem(wishlistId: viewModel.wishlistInfo.id)
                }
            },
            onCancel: {
                viewModel.showBottomSheet = true
            }
        )
        .showDialogIfNeeded(
            $viewModel.showAlreadyPickedNotice,
            title: "Already picked",
            message: "Someone has already picked this gift. Have a look at the others!"
        )
        .showDialogIfNeeded(
            $viewModel.showOwnerOnlyShareNotice,
            title: WishlistQRCodeViewModel.cannotShareTitle,
            message: WishlistQRCodeViewModel.ownerOnlyMessage
        )
        .showDialogIfNeeded(
            $viewModel.showNoLongerMemberNotice,
            title: "You're no longer in this list",
            message: "You've left this wishlist, so its gifts can't be picked from here.",
            onOk: { onClose(.noLongerMember) }
        )
        .task {
            await viewModel.getDetailWishlist(wishlistId: wishlistId, showInitialLoading: wishlist == nil)
        }
        .onAppear(perform: {
            // Without a back button, move VoiceOver to the title instead of an empty header corner.
            if !showsBackButton { isTitleFocused = true }
            // `wishlist` is the copy from when Detail was created. On a later appearance (back from
            // Edit info or another pushed screen) it is stale: reapplying it would flash old data and
            // push it back into Home. The `.task` above reloads on every appearance anyway.
            guard !hasAppliedInitialWishlist else { return }
            hasAppliedInitialWishlist = true
            guard let wishlist else { return }
            viewModel.setInitialWishlist(wishlist)
        })
        // Items shared from other apps are uploaded when Wishie comes back to the foreground, often
        // while this screen is still open: without a reload they only appear after leaving it.
        .onChange(of: shareDrainPresenter.itemsAddedCount) { _, _ in
            Task { await viewModel.getDetailWishlist(wishlistId: wishlistId) }
        }
        .onChange(of: viewModel.wishlistInfo) { _, newValue in
            onWishlistChange(newValue)
        }
        .navigationBarBackButtonHidden()
    }
    @ViewBuilder
    private var phoneBody: some View {
        ZStack(alignment: .bottom) {
            StickyHeaderView(
                headerBgColor: viewModel.wishlistInfo.theme.primary,
                buttonColor: viewModel.wishlistInfo.theme.secondary,
                titlePage: "Wishlist detail",
                wishlistTitle: viewModel.wishlistInfo.name,
                // Reached by route (QR join, deep link) there is no `owner` model to pass in;
                // fall back to the owner name the detail response already carries.
                owner: owner?.getFullName() ?? viewModel.wishlistInfo.ownerName,
                titleFocus: $isTitleFocused,
                backAction: showsBackButton ? { onClose(.back) } : nil,
                onShare: { Task { await viewModel.shareWishlist(wishlistId: wishlistId) } }
            ) {
                VStack (spacing: 20) {
                    headerContent()
                        .padding(.horizontal, 15)
                        .padding(.top, 15)
                    if let mostDesiredItem = viewModel.currentMostDesiredItem {
                        mostDesiredSection(item: mostDesiredItem)
                            .padding(.horizontal, 15)
                    }
                    listContent()
                }
                .padding(.bottom, 100)
                .frame(maxWidth: layoutMode == .column ? WishlistDetailLayout.contentMaxWidth : .infinity)
                .frame(maxWidth: .infinity)
            }
            if viewModel.wishlistInfo.isOwner() {
                if #available(iOS 26.0, *) {
                    Button {
                        viewModel.showAddItemOptionSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 45, height: 45)
                            .matchedTransitionSource(id: "addButton", in: ns)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .padding(.bottom, 24)
                    .padding(.trailing, 20)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    Button {
                        viewModel.showAddItemOptionSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 50, height: 50)
                            .background(Color(hex: viewModel.wishlistInfo.theme.secondary).lightened(by: 0.4))
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
                    }
                    .padding(.bottom, 24)
                    .padding(.trailing, 20)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                
            }
        }
    }

    private var wideBody: some View {
        WishlistDetailWideBody(
            wishlist: viewModel.wishlistInfo,
            summary: WishlistDetailSummary(
                wishlist: viewModel.wishlistInfo,
                ownerName: owner?.getFullName() ?? viewModel.wishlistInfo.ownerName ?? "",
                currentUserId: currentUserId
            ),
            mostDesiredItem: viewModel.currentMostDesiredItem,
            isOwner: viewModel.wishlistInfo.isOwner(),
            showsBackButton: showsBackButton,
            addButtonNamespace: ns,
            titleFocus: $isTitleFocused,
            onBack: { onClose(.back) },
            onEdit: onEditInfo,
            onShare: { Task { await viewModel.shareWishlist(wishlistId: wishlistId) } },
            onAdd: { viewModel.showAddItemOptionSheet = true },
            onSelectItem: { item in
                viewModel.itemSelected = item
                viewModel.showBottomSheet = true
            }
        )
    }

    @ViewBuilder
    func headerContent() -> some View {
        let pickedCount = viewModel.wishlistInfo.items.filter(\.isPicked).count
        let totalCount = viewModel.wishlistInfo.items.count
        let progress = totalCount > 0 ? Double(pickedCount) / Double(totalCount) : 0.0
        VStack(spacing: 15) {
            HStack {
                HStack(spacing: 6) {
                    Text("🎁")
                        .font(.system(size: 20))
                    Text("\(totalCount) items")
                        .font(.wishies(.bold, 16))
                        .foregroundStyle(.black)
                }

                Spacer()
                Image("date_wishlist")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(.darkGrey)
                Text(viewModel.wishlistInfo.dueDate.toShortDateString())
                    .font(Font.wishies(.regular, 16))
                    .foregroundStyle(.darkGrey)
            }
            HStack(spacing: 0) {
                HStack(spacing: 15) {
                    GiftProgressView(progress: progress)
                        .frame(width: 32, height: 32)
                    Text("\(pickedCount)/\(totalCount) gifts selected")
                        .font(.wishies(.regular, 14))
                        .foregroundStyle(.darkGrey)
                }
                Spacer()
                HStack(spacing: -8) {
                    ForEach(Array(viewModel.memberUsers.prefix(3)), id: \.self) { user in
                        ZStack {
                            Circle()
                                .fill(Color(hex: viewModel.wishlistInfo.theme.secondary))
                                .frame(width: 28, height: 28)
                            Text(String(user.firstName.prefix(1).uppercased()))
                                .font(.wishies(.bold, 14))
                                .foregroundStyle(.white)
                        }
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: 2)
                        )
                    }
                    if viewModel.memberUsers.count > 3 {
                        ZStack {
                            Circle()
                                .fill(Color(hex: viewModel.wishlistInfo.theme.secondary))
                                .frame(width: 28, height: 28)
                            Text("+\(viewModel.memberUsers.count - 3)")
                                .font(.wishies(.bold, 12))
                                .foregroundStyle(.white)
                        }
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: 2)
                        )
                    }
                }
            }
            Text(viewModel.wishlistInfo.description)
                .font(.wishies(.regular, 15))
                .multilineTextAlignment(.leading)
                .foregroundStyle(.darkGrey)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Color.lightYellow1)
                .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 3)
        )
    }

    @ViewBuilder
    func mostDesiredSection(item: WishlistItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("🌟")
                    .font(.system(size: 14))
                Text("Most Desired")
                    .font(.wishies(.bold, 14))
                    .foregroundStyle(Color(hex: "#5B3F0F"))
            }
            TopPickCard(item: item) {
                viewModel.itemSelected = item
                viewModel.showBottomSheet = true
            }
            .equatable()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    func listContent() -> some View {
        let items = viewModel.wishlistInfo.items
        let columnCount = WishlistDetailLayout.itemColumnCount(
            mode: layoutMode,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
        VStack(alignment: .leading, spacing: 10) {
            Text("All Wishes · \(items.count)")
                .font(.wishies(.bold, 14))
                .foregroundStyle(Color(hex: "#5B3F0F"))
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(items, id: \.self) { item in
                    gridItemCard(item: item)
                }
            }
        }
        .padding(.horizontal, 15)
    }

    @ViewBuilder
    func gridItemCard(item: WishlistItem) -> some View {
        let accent = Color(hex: viewModel.wishlistInfo.theme.secondary)
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(hex: viewModel.wishlistInfo.theme.primary).lightened(by: 0.8))
                    .frame(height: 64)
                    .overlay {
                        WebImage(url: URL(string: item.image ?? ""), content: { image in
                            image
                                .resizable()
                                .scaledToFit()
                        }, placeholder: {
                            DotLottieAnimation(
                                fileName: "giftloading",
                                config: AnimationConfig(autoplay: true, loop: true)
                            )
                            .view()
                            .frame(width: 30, height: 30)
                        })
                        .frame(width: 44, height: 44)
                    }
                if item.isPicked {
                    HStack(spacing: 3) {
                        Text("🎁")
                            .font(.system(size: 9.5))
                        Text("Picked")
                            .font(.wishies(.bold, 9.5))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent))
                    .padding(8)
                }
            }
            Text(item.name)
                .font(.wishies(.bold, 13.5))
                .foregroundStyle(Color(hex: "#3B2A0F"))
                .lineLimit(1)
                .padding(.top, 8)
            if let price = item.price, !price.isEmpty {
                Text(price)
                    .font(.wishies(.bold, 12))
                    .foregroundStyle(Color(hex: "#8C7A5A"))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white)
                .shadow(
                    color: item.isPicked
                        ? accent.opacity(0.18)
                        : Color(hex: "#B48C3C").opacity(0.08),
                    radius: item.isPicked ? 9 : 7,
                    x: 0,
                    y: item.isPicked ? 8 : 6
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    item.isPicked ? accent : Color(hex: "#F1E4C4"),
                    lineWidth: item.isPicked ? 2 : 1
                )
        )
        .onTapGesture {
            viewModel.itemSelected = item
            viewModel.showBottomSheet = true
        }
    }
    @ViewBuilder
    func bottomSheet() -> some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color(hex: "#E9DCC0"))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)

            itemImageBlock()
            itemTextBlock()

            // `viewModel.wishlistInfo` rather than the `wishlist` argument: reached by route there
            // is no `wishlist`, and the owner would otherwise get member actions (and a Reserve
            // button the server rejects with 403).
            let isOwner = viewModel.wishlistInfo.isOwner()
            if isOwner {
                ownerActionsRow()
            } else {
                nonOwnerActionsRow()
            }

            Rectangle()
                .fill(Color(hex: "#EFE4C8"))
                .frame(height: 1)

            if isOwner {
                deleteItemRow()
            } else {
                pickControl()
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 22)
        // iPad shows a floating form sheet with no bottom safe area, so without this the last
        // button sits on the rounded bottom edge and gets clipped. Measured into the detent below.
        .padding(.bottom, layoutMode == .phone ? 0 : 22)
        .background(Color.white)
        .overlay(
            GeometryReader { proxy in
                Color.clear
                    .preference(key: SheetHeightPreferenceKey.self, value: proxy.size.height)
            }
        )
    }

    @ViewBuilder
    func itemImageBlock() -> some View {
        let placeholderColor = Color(hex: viewModel.wishlistInfo.theme.secondary).lightened(by: 0.85)
        Group {
            if let selectedImage = viewModel.selectedImage {
                Image(uiImage: selectedImage)
                    .resizable()
                    .scaledToFit()
            } else {
                WebImage(url: URL(string: viewModel.itemSelected.image ?? ""), content: { image in
                    image
                        .resizable()
                        .scaledToFit()
                }, placeholder: {
                    placeholderColor
                        .overlay {
                            DotLottieAnimation(
                                fileName: "giftloading",
                                config: AnimationConfig(autoplay: true, loop: true)
                            )
                            .view()
                            .frame(width: 40)
                        }
                })
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .background(placeholderColor)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(alignment: .topTrailing) {
            Button {
                viewModel.showBottomSheet = false
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 30, height: 30)
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(hex: "#8C7A5A"))
                }
            }
            .buttonStyle(.plain)
            .padding(10)
        }
        .overlay(alignment: .bottomLeading) {
            if viewModel.itemSelected.isPicked {
                pickedStatusPill()
                    .padding(10)
            }
        }
    }

    @ViewBuilder
    func itemTextBlock() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(viewModel.itemSelected.name)
                    .font(.wishies(.bold, 20))
                    .foregroundStyle(Color(hex: "#2A1E0B"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let price = viewModel.itemSelected.price, !price.isEmpty {
                    Text(price)
                        .font(.wishies(.bold, 16))
                        .foregroundStyle(Color(hex: "#38B7B0"))
                        .fixedSize()
                }
            }
            if !viewModel.itemSelected.description.isEmpty {
                Text(viewModel.itemSelected.description)
                    .font(.wishies(.regular, 13.5))
                    .foregroundStyle(Color(hex: "#5B4A32"))
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    func pickedStatusPill() -> some View {
        let isPickedByMe = viewModel.itemSelected.pickedUserId != nil && viewModel.itemSelected.pickedUserId == currentUserId
        let textColor = isPickedByMe ? Color(hex: "#1F8F89") : Color(hex: viewModel.wishlistInfo.theme.secondary)
        HStack(spacing: 6) {
            Text("🎁")
                .font(.system(size: 11))
            Text(isPickedByMe ? "Picked by you" : "Picked")
                .font(.wishies(.bold, 11.5))
                .foregroundStyle(textColor)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.92)))
    }

    @ViewBuilder
    func mostDesiredCTAButton() -> some View {
        let selectedItem = viewModel.itemSelected
        HStack(spacing: 7) {
            Image("most_desired_icon")
                .resizable()
                .frame(width: 25, height: 25)
            Text( selectedItem.isMostDesired ? "Remove Most Desired": "Most Desired")
                .font(.wishies(.bold, 13))
        }
        .foregroundStyle(Color(hex: "#6B4A0E"))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            LinearGradient(
                colors: [Color(hex: "#FFD66B"), Color(hex: "#F3B23A")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .shadow(color: Color(hex: "#E6AA32").opacity(0.3), radius: 8, x: 0, y: 8)
        .onTapGesture {
            if viewModel.wouldReplaceMostDesired {
                viewModel.showBottomSheet = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    viewModel.showReplaceMostDesiredConfirmation = true
                }
                return
            }
            Task {
                await viewModel.setDesired(
                    wishlistId: viewModel.wishlistInfo.id,
                    isDesired: !viewModel.itemSelected.isMostDesired
                )
            }
        }
    }

    @ViewBuilder
    func squareIconButton(systemIcon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(hex: "#F7F1E3"))
                    .frame(width: 46, height: 46)
                Image(systemName: systemIcon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(hex: "#5B4A32"))
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    func ownerActionsRow() -> some View {
        HStack(spacing: 10) {
            mostDesiredCTAButton()
            squareIconButton(systemIcon: "pencil") {
                let itemSelected = viewModel.itemSelected
                viewModel.newItemName = itemSelected.name
                viewModel.newItemRemoteImageUrl = itemSelected.image
                // Cleared so a photo picked during a previous edit can't leak into this one.
                viewModel.newItemImage = nil
                viewModel.newItemLink = itemSelected.itemLink
                viewModel.newItemDescription = itemSelected.description
                viewModel.newItemPrice = itemSelected.price ?? ""
                viewModel.showBottomSheet = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    viewModel.showEditItemSheet = true
                }
            }
            squareIconButton(systemIcon: "link") {
                viewModel.openProductLink()
            }
        }
    }

    @ViewBuilder
    func nonOwnerActionsRow() -> some View {
            ZStack {
                HStack {
                    Image(systemName: "link")
                        .resizable()
                        .frame(width: 25, height: 25)
                        .padding(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("Link")
                    .font(.wishies(.bold, 13))
            }
            .foregroundStyle(Color(hex: "#6B4A0E"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(hex: "#F7F1E3"))
            }
            .onTapGesture {
                viewModel.openProductLink()
            }
    }

    @ViewBuilder
    func deleteItemRow() -> some View {
        let isDisabled = viewModel.itemSelected.isPicked
        HStack(spacing: 8) {
            Image(systemName: "trash")
                .font(.system(size: 15, weight: .semibold))
            Text("Delete item")
                .font(.wishies(.bold, 14))
        }
        .foregroundStyle(isDisabled ? Color.darkGrey : Color(hex: "#D9375A"))
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isDisabled else { return }
            viewModel.showBottomSheet = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                viewModel.showDeleteConfirmation = true
            }
        }
    }

    @ViewBuilder
    func pickControl() -> some View {
        ItemPickControl(
            action: viewModel.pickAction(for: viewModel.itemSelected),
            onPick: {
                dialogAfterItemSheet = .reserveConfirmation
                viewModel.showBottomSheet = false
            },
            onUnpick: {
                dialogAfterItemSheet = .unpickConfirmation
                viewModel.showBottomSheet = false
            }
        )
    }

    private func presentDialogAfterItemSheet() {
        guard let followUp = dialogAfterItemSheet else { return }
        dialogAfterItemSheet = nil
        switch followUp {
        case .reserveConfirmation: viewModel.showReserveConfirmation = true
        case .unpickConfirmation: viewModel.showUnpickConfirmation = true
        }
    }
}

/// Dialogs the item sheet hands off to the Detail screen once it has closed.
private enum ItemSheetFollowUp {
    case reserveConfirmation
    case unpickConfirmation
}
