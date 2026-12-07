//
//  ItemPickControl.swift
//  Wishie
//

import SwiftUI

/// The pick / unpick button at the bottom of the item sheet. Renders nothing for `.hidden`.
struct ItemPickControl: View {
    let action: ItemPickAction
    var onPick: () -> Void = {}
    var onUnpick: () -> Void = {}

    var body: some View {
        switch action {
        case .hidden:
            EmptyView()
        case .pick:
            capsuleButton(title: "Reserve", fill: .wishiePink, isEnabled: true, action: onPick)
                .accessibilityHint("Lets other members know you'll get this gift")
        case .unpick:
            Button(action: onUnpick) {
                Text("Unpick")
                    .font(.wishies(.bold, 14.5))
                    .foregroundStyle(Color.obInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(Color.wishieWhite))
                    .overlay(Capsule().stroke(Color.obInk, lineWidth: 1.5))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Unpick this gift")
            .accessibilityHint("Releases your pick so other members can choose it")
        case .pickedByOther:
            capsuleButton(title: "Already picked", fill: .lightGrey, isEnabled: false, action: {})
                .accessibilityLabel("Already picked by someone else")
        }
    }

    private func capsuleButton(title: String, fill: Color, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.wishies(.bold, 14.5))
                .foregroundStyle(isEnabled ? Color.obInk : Color.darkGrey)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

#Preview("Pick states") {
    VStack(spacing: 16) {
        ItemPickControl(action: .pick)
        ItemPickControl(action: .unpick)
        ItemPickControl(action: .pickedByOther)
        ItemPickControl(action: .hidden)
    }
    .padding(22)
    .background(Color.obScreenBg)
}
