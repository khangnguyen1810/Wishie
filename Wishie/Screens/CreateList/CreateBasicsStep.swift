//
//  CreateBasicsStep.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 15/12/25.
//

import SwiftUI

/// Step 1: name, optional description and the due date.
struct CreateBasicsStep: View {
    enum Field: Hashable {
        case name
        case description
    }

    @EnvironmentObject private var viewModel: CreateWishlistViewModel
    @FocusState private var focusedField: Field?
    @State private var isShowingDatePicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WishieFormField(
                label: "Name",
                placeholder: "e.g. My 30th birthday",
                text: $viewModel.name,
                capitalization: .sentences,
                submitLabel: .next,
                onSubmit: { focusedField = .description },
                focus: $focusedField,
                field: .name
            )
            WishieFormTextView(
                label: "Description",
                placeholder: "What's it for? Any sizes or colours?",
                text: $viewModel.description,
                isOptional: true,
                maxLength: CreateWishlistViewModel.descriptionLimit,
                focus: $focusedField,
                field: .description
            )
            VStack(alignment: .leading, spacing: 8) {
                WishieFormFieldLabel(title: "Due date")
                DueDateRow(text: viewModel.dueDateText) {
                    focusedField = nil
                    isShowingDatePicker = true
                }
                DueDateQuickPickChips(selected: viewModel.selectedQuickPick) { pick in
                    if pick == .custom {
                        focusedField = nil
                        isShowingDatePicker = true
                    } else {
                        withAnimation(.easeOut(duration: 0.2)) { viewModel.applyQuickPick(pick) }
                    }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
                    .font(.wishies(.bold, 17))
            }
        }
        .sheet(isPresented: $isShowingDatePicker) {
            DueDatePickerSheet(date: $viewModel.dueDate, minimumDate: viewModel.today)
        }
    }
}

/// "In 1 week" · "In 1 month" · "Pick a date". 36pt capsules padded to a 44pt hit area.
struct DueDateQuickPickChips: View {
    let selected: DueDateQuickPick
    let onPick: (DueDateQuickPick) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips }
            VStack(alignment: .leading, spacing: 0) { chips }
        }
    }

    private var chips: some View {
        ForEach(DueDateQuickPick.allCases, id: \.self) { pick in
            let isSelected = pick == selected
            Button { onPick(pick) } label: {
                Text(pick.title)
                    .font(.wishies(.bold, 14))
                    .foregroundStyle(isSelected ? Color.obScreenBg : HomePalette.bodyText)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 14)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(isSelected ? Color.obInk : HomePalette.track))
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

#Preview {
    ScrollView {
        CreateBasicsStep()
            .padding(20)
    }
    .background(Color.obScreenBg)
    .environmentObject(CreateWishlistViewModel())
}
