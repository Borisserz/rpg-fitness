import SwiftUI

/// Royal Kingdom Gold Armory & Shop with slot browsing, stat comparison deltas,
/// class-restriction enforcement, and flat accessible gesture hierarchy.
struct ArmoryShopView: View {
    var initialSlot: EquipmentSlot = .weapon

    @ObservedObject var firebaseService = FirebaseService.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedSlot: EquipmentSlot = .weapon
    @State private var selectedItem: EquipmentItem? = nil
    @State private var filterByClass = true
    @State private var inFlightItemId: String? = nil
    @State private var toastMessage: String? = nil
    @State private var toastIsSuccess = true
    @State private var toastDismissTask: Task<Void, Never>? = nil

    private var character: Character {
        firebaseService.currentCharacter ?? Character(id: "local", username: "Hero", selectedClass: .archer)
    }

    var body: some View {
        ZStack(alignment: .top) {
            AnimatedBackgroundView(backgroundType: .shop)

            VStack(spacing: 0) {
                ArmoryHeaderView(
                    character: character,
                    selectedSlot: $selectedSlot,
                    filterByClass: $filterByClass,
                    dismiss: { dismiss() }
                )
                .uberEntrance(index: 0, offsetY: 10)

                EquippedPreviewStrip(character: character, selectedSlot: $selectedSlot)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 4)
                    .uberEntrance(index: 1)
                    .uberSheen(cornerRadius: 16, color: Theme.kingdomGoldBright, period: 5.5)

                ShopItemList(
                    character: character,
                    slot: selectedSlot,
                    filterByClass: filterByClass,
                    inFlightItemId: inFlightItemId,
                    selectedItem: $selectedItem,
                    onAction: handleItemAction
                )
            }
            .readableContainer()
            .onAppear {
                selectedSlot = initialSlot
                DailyQuestProgressStore.record(.visitShop, amount: 1)
            }
            .onChange(of: selectedSlot) { _, _ in
                selectedItem = nil
            }

            if let msg = toastMessage {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: toastIsSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(toastIsSuccess ? Theme.success : Theme.danger)
                        Text(LocalizedStringKey(msg))
                            .font(.system(.subheadline, design: .monospaced).weight(.bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .royalCard(cornerRadius: 20, padding: 0, accentColor: toastIsSuccess ? Theme.success : Theme.danger)
                    .padding(.bottom, 32)
                }
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(200)
            }

            SubscreenPixelCompanionView(kind: .shopHero, bottomPadding: 22)
                .zIndex(150)
        }
    }

    private func handleItemAction(_ action: ItemAction, _ item: EquipmentItem) {
        guard let char = firebaseService.currentCharacter else { return }
        guard inFlightItemId == nil else { return }

        switch action {
        case .buy:
            guard char.gold >= item.cost else {
                HapticManager.warning()
                FitRPGAudioEngine.shared.play(.uiErrorSoft)
                showToast("Not enough gold!", success: false)
                return
            }
            let canAutoEquip = item.classRestriction == nil || item.classRestriction == char.selectedClass
            let slotIsEmpty: Bool = {
                switch item.slot {
                case .weapon: return char.equippedWeaponId == nil
                case .armor:  return char.equippedArmorId == nil
                case .ring:   return char.equippedRingId == nil
                case .amulet: return char.equippedAmuletId == nil
                }
            }()
            inFlightItemId = item.id
            firebaseService.purchaseItem(itemId: item.id) { ok, message in
                inFlightItemId = nil
                if ok {
                    if message == "Already owned" {
                        HapticManager.selection()
                        FitRPGAudioEngine.shared.play(.uiTap)
                        showToast(AppLanguageManager.shared.localized("Already owned"), success: false)
                    } else {
                        HapticManager.success()
                        FitRPGAudioEngine.shared.play(.uiShopCoins)
                        ASCIIBackgroundEventBus.shared.triggerBurst(.forgeHammer, intensity: 1.6)
                        showToast(AppLanguageManager.shared.localizedFormat("Purchased %@!", AppLanguageManager.shared.localized(item.name)), success: true)
                        // Server purchaseItem CF already auto-equips empty class-compatible slots.
                        if canAutoEquip && slotIsEmpty {
                            DailyQuestProgressStore.record(.equipItem)
                        }
                    }
                } else {
                    HapticManager.warning()
                    FitRPGAudioEngine.shared.play(.uiErrorSoft)
                    showToast(message ?? AppLanguageManager.shared.localized("Purchase failed. Try again."), success: false)
                }
            }

        case .equip:
            if let restricted = item.classRestriction, restricted != char.selectedClass {
                HapticManager.warning()
                FitRPGAudioEngine.shared.play(.uiErrorSoft)
                showToast(AppLanguageManager.shared.localizedFormat("Requires %@ class", AppLanguageManager.shared.localized(restricted.rawValue)), success: false)
                return
            }
            inFlightItemId = item.id
            firebaseService.equipItem(itemId: item.id, slot: item.slot) { ok, message in
                inFlightItemId = nil
                if ok {
                    // FirebaseService.equipItem already records DailyQuestProgressStore.record(.equipItem).
                    HapticManager.medium()
                    FitRPGAudioEngine.shared.play(.uiEquipClank)
                    showToast(AppLanguageManager.shared.localizedFormat("Equipped %@!", AppLanguageManager.shared.localized(item.name)), success: true)
                } else {
                    HapticManager.warning()
                    FitRPGAudioEngine.shared.play(.uiErrorSoft)
                    showToast(message ?? AppLanguageManager.shared.localized("Couldn't equip. Try again."), success: false)
                }
            }

        case .unequip:
            inFlightItemId = item.id
            firebaseService.unequipItem(slot: item.slot) { ok, message in
                inFlightItemId = nil
                if ok {
                    HapticManager.selection()
                    FitRPGAudioEngine.shared.play(.uiTap)
                    showToast(AppLanguageManager.shared.localizedFormat("%@ unequipped", AppLanguageManager.shared.localized(item.name)), success: true)
                } else {
                    HapticManager.warning()
                    FitRPGAudioEngine.shared.play(.uiErrorSoft)
                    showToast(message ?? AppLanguageManager.shared.localized("Couldn't unequip. Try again."), success: false)
                }
            }
        }
    }

    private func showToast(_ msg: String, success: Bool) {
        withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
            toastMessage = msg
            toastIsSuccess = success
        }
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) {
                toastMessage = nil
            }
        }
    }
}

enum ItemAction {
    case buy, equip, unequip
}

// MARK: – Header

private struct ArmoryHeaderView: View {
    let character: Character
    @Binding var selectedSlot: EquipmentSlot
    @Binding var filterByClass: Bool
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("ROYAL ARMORY")
                    .font(.system(.title3, design: .rounded).weight(.black))
                    .foregroundStyle(Theme.kingdomGoldBright)
                    .tracking(1.0)

                HStack(spacing: 6) {
                    Image(systemName: Theme.goldCoinIcon)
                        .foregroundStyle(Theme.kingdomGoldBright)
                    Text("\(character.gold) GOLD")
                        .font(.system(.subheadline, design: .monospaced).weight(.black))
                        .foregroundStyle(Theme.kingdomGoldBright)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 10) {
                RPGCloseButton(action: dismiss, biome: .royalKingdom)

                HStack(spacing: 8) {
                    Text("MY CLASS")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(filterByClass ? character.selectedClass.themeColor : Theme.textMuted)
                    Toggle("Filter by class", isOn: $filterByClass)
                        .labelsHidden()
                        .tint(character.selectedClass.themeColor)
                        .scaleEffect(0.84)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .royalCard(cornerRadius: 12, padding: 0, accentColor: filterByClass ? character.selectedClass.themeColor : nil)
            }
        }
        .padding(.horizontal)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
}

// MARK: – Equipped preview strip at top

private struct EquippedPreviewStrip: View {
    let character: Character
    @Binding var selectedSlot: EquipmentSlot

    private var equippedWeapon: EquipmentItem? {
        guard let id = character.equippedWeaponId else { return nil }
        return EquipmentItem.findWeapon(by: id) ?? EquipmentItem.allShopWeapons.first { $0.id == id }
    }

    private var equippedArmor: EquipmentItem? {
        guard let id = character.equippedArmorId else { return nil }
        return EquipmentItem.findArmor(by: id)
    }

    private func chipItem(for slot: EquipmentSlot) -> EquipmentItem? {
        switch slot {
        case .weapon: return equippedWeapon
        case .armor:  return equippedArmor
        case .ring:   return character.equippedRing
        case .amulet: return character.equippedAmulet
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            ForEach([EquipmentSlot.weapon, .armor, .ring, .amulet], id: \.rawValue) { slot in
                let item = chipItem(for: slot)
                let isActive = slot == selectedSlot
                Button {
                    HapticManager.selection()
                    selectedSlot = slot
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill((item?.rarity.color ?? Color.gray).opacity(isActive ? 0.25 : 0.1))
                                .frame(width: 44, height: 44)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(isActive ? Theme.kingdomGoldBright : Theme.border, lineWidth: isActive ? 2 : 1)
                                )

                            ItemIconView(item: item, fallbackIcon: slotIcon(slot))
                                .frame(width: 28, height: 28)
                                .foregroundStyle(item?.rarity.color ?? Theme.textMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }

                        Text(LocalizedStringKey(slot.rawValue.uppercased()))
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                            .foregroundStyle(isActive ? Theme.kingdomGoldBright : Theme.textMuted)
                            .lineLimit(1)

                        Capsule()
                            .fill(isActive ? Theme.kingdomGoldBright : Color.clear)
                            .frame(width: 24, height: 2.5)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 62)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
        .royalCard(cornerRadius: 16, padding: 10, accentColor: Theme.kingdomGold)
    }

    private func slotIcon(_ slot: EquipmentSlot) -> String {
        switch slot {
        case .weapon: return "bolt.fill"
        case .armor:  return "shield.fill"
        case .ring:   return "circle.dotted"
        case .amulet: return "sparkles"
        }
    }
}

// MARK: – Slot tab row

private struct SlotTabRow: View {
    @Binding var selectedSlot: EquipmentSlot
    let accentColor: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach([EquipmentSlot.weapon, .armor, .ring, .amulet], id: \.rawValue) { slot in
                Button(action: {
                    HapticManager.selection()
                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                        selectedSlot = slot
                    }
                }) {
                    VStack(spacing: 4) {
                        Image(systemName: slotIcon(slot))
                            .font(.system(size: 14, weight: .bold))
                        Text(LocalizedStringKey(slot.rawValue.uppercased()))
                            .font(.system(size: 10, weight: .black, design: .monospaced))
                    }
                    .foregroundStyle(selectedSlot == slot ? accentColor : Theme.textMuted)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .overlay(alignment: .bottom) {
                        if selectedSlot == slot {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(accentColor)
                                .frame(height: 2.5)
                        }
                    }
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
        .background(Theme.royalObsidian.opacity(0.9))
    }

    private func slotIcon(_ slot: EquipmentSlot) -> String {
        switch slot {
        case .weapon: return "bolt.fill"
        case .armor:  return "shield.fill"
        case .ring:   return "circle.dotted"
        case .amulet: return "sparkles"
        }
    }
}

// MARK: – Shop item list

private struct ShopItemList: View {
    let character: Character
    let slot: EquipmentSlot
    let filterByClass: Bool
    let inFlightItemId: String?
    @Binding var selectedItem: EquipmentItem?
    let onAction: (ItemAction, EquipmentItem) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var allItems: [EquipmentItem] {
        switch slot {
        case .weapon: return EquipmentItem.allShopWeapons
        case .armor:  return EquipmentItem.allShopArmors
        case .ring:   return EquipmentItem.allShopRings
        case .amulet: return EquipmentItem.allShopAmulets
        }
    }

    private var filteredItems: [EquipmentItem] {
        if filterByClass {
            return allItems.filter { $0.classRestriction == nil || $0.classRestriction == character.selectedClass }
        }
        return allItems
    }

    private var starterItems: [EquipmentItem] {
        let raw: [EquipmentItem]
        switch slot {
        case .weapon: raw = Array(EquipmentItem.starterWeapons.values)
        case .armor:  raw = Array(EquipmentItem.starterArmors.values)
        default: raw = []
        }
        return raw
            .filter { character.ownedEquipmentIds.contains($0.id) }
            .filter { !filterByClass || $0.classRestriction == nil || $0.classRestriction == character.selectedClass }
            .sorted { $0.id < $1.id }
    }

    private var displayItems: [EquipmentItem] {
        let owned = filteredItems.filter { character.ownedEquipmentIds.contains($0.id) }
        let unowned = filteredItems.filter { !character.ownedEquipmentIds.contains($0.id) }
        let starters = starterItems.filter { item in !filteredItems.contains(where: { $0.id == item.id }) }
        return starters + owned + unowned
    }

    private func equippedItem(for slot: EquipmentSlot) -> EquipmentItem? {
        switch slot {
        case .weapon: return character.equippedWeapon
        case .armor:  return character.equippedArmor
        case .ring:   return character.equippedRing
        case .amulet: return character.equippedAmulet
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 10) {
                if displayItems.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: slot == .ring ? "circle.dotted" : "sparkles")
                            .font(.system(size: 44, weight: .light))
                            .foregroundStyle(Theme.kingdomGold.opacity(0.6))
                        Text(AppLanguageManager.shared.localizedFormat("No %@ Available", AppLanguageManager.shared.localized(slot.rawValue)))
                            .font(.system(.headline, design: .monospaced).weight(.black))
                            .foregroundStyle(Theme.textSecondary)
                        Text("Toggle off MY CLASS or level up to browse more gear.")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .royalCard(cornerRadius: 18, padding: 28, accentColor: Theme.kingdomGold)
                    .padding(.top, 10)
                }

                let currentEquipped = equippedItem(for: slot)

                ForEach(Array(displayItems.enumerated()), id: \.element.id) { idx, item in
                    let isOwned    = character.ownedEquipmentIds.contains(item.id)
                    let isEquipped = currentEquipped?.id == item.id
                    let canAfford  = character.gold >= item.cost
                    let isSelected = selectedItem?.id == item.id
                    let isClassAllowed = item.classRestriction == nil || item.classRestriction == character.selectedClass

                    ShopItemRow(
                        item: item,
                        equippedInSlot: currentEquipped,
                        isOwned: isOwned,
                        isEquipped: isEquipped,
                        canAfford: canAfford,
                        isClassAllowed: isClassAllowed,
                        isBusy: inFlightItemId == item.id,
                        isExpanded: isSelected,
                        accentColor: character.selectedClass.themeColor,
                        onTap: {
                            withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                selectedItem = (selectedItem?.id == item.id) ? nil : item
                            }
                        },
                        onAction: { action in onAction(action, item) }
                    )
                    .uberEntrance(index: min(idx, 6), trigger: slot)
                    .uberScrollDepth()
                }

                Color.clear.frame(height: 100)
            }
            .padding(.horizontal)
            .padding(.top, 10)
        }
    }
}

// MARK: – Individual shop row (No nested Button)

private struct ShopItemRow: View {
    let item: EquipmentItem
    let equippedInSlot: EquipmentItem?
    let isOwned: Bool
    let isEquipped: Bool
    let canAfford: Bool
    let isClassAllowed: Bool
    let isBusy: Bool
    let isExpanded: Bool
    let accentColor: Color
    let onTap: () -> Void
    let onAction: (ItemAction) -> Void

    private var statLabel: String {
        var parts: [String] = []
        if item.combatPowerBonus > 0 { parts.append("+\(item.combatPowerBonus) PWR") }
        if item.defense > 0 { parts.append("+\(item.defense) DEF") }
        return parts.joined(separator: "  ")
    }

    private var comparisonDelta: (text: String, isNetUpgrade: Bool)? {
        guard !isEquipped, let eq = equippedInSlot else { return nil }
        let pwrDelta = item.combatPowerBonus - eq.combatPowerBonus
        let defDelta = item.defense - eq.defense
        let vsText = AppLanguageManager.shared.localized("vs equipped")
        var parts: [String] = []
        if pwrDelta != 0 { parts.append("\(pwrDelta > 0 ? "+" : "")\(pwrDelta) PWR \(vsText)") }
        if defDelta != 0 { parts.append("\(defDelta > 0 ? "+" : "")\(defDelta) DEF \(vsText)") }
        guard !parts.isEmpty else { return nil }
        return (parts.joined(separator: " · "), (pwrDelta + defDelta) >= 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onTap) {
                HStack(spacing: 14) {
                    ItemIconView(item: item, fallbackIcon: "shield.fill")
                        .frame(width: 52, height: 52)
                        .foregroundStyle(item.rarity.color)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isEquipped ? Theme.kingdomGoldBright : item.rarity.color.opacity(0.45), lineWidth: isEquipped ? 2 : 1)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(LocalizedStringKey(item.name))
                                .font(.subheadline.weight(.black))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)

                            RarityBadge(rarity: item.rarity)

                            if isEquipped {
                                Text("EQUIPPED")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(Color(hex: "1B1206"))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Theme.kingdomGoldBright)
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                        }

                        if let restrict = item.classRestriction {
                            Text(AppLanguageManager.shared.localizedFormat("%@ ONLY", AppLanguageManager.shared.localized(restrict.rawValue).uppercased()))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(isClassAllowed ? restrict.themeColor : Theme.danger)
                        }

                        Text(statLabel)
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundStyle(Theme.success)
                    }

                    Spacer(minLength: 6)

                    if isOwned || isEquipped {
                        VStack(spacing: 3) {
                            Image(systemName: isEquipped ? "checkmark.circle.fill" : "bag.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(isEquipped ? Theme.kingdomGoldBright : Theme.textSecondary)
                            Text(isEquipped ? "EQUIP." : "OWNED")
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundStyle(isEquipped ? Theme.kingdomGoldBright : Theme.textSecondary)
                        }
                    } else {
                        VStack(spacing: 3) {
                            Image(systemName: Theme.goldCoinIcon)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(canAfford ? Theme.kingdomGoldBright : Theme.textMuted)
                            Text("\(item.cost)")
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundStyle(canAfford ? Theme.kingdomGoldBright : Theme.textMuted)
                                .monospacedDigit()
                        }
                    }

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(14)
                .contentShape(Rectangle())
            }
            .buttonStyle(TactileButtonStyle(scale: 0.99))

            if isExpanded {
                Divider().background(Theme.kingdomGold.opacity(0.22)).padding(.horizontal, 14)

                VStack(alignment: .leading, spacing: 12) {
                    Text(LocalizedStringKey(item.description))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)

                    if let delta = comparisonDelta {
                        Text(delta.text)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(delta.isNetUpgrade ? Theme.success : Theme.warning)
                    }

                    if !isOwned, !isClassAllowed, let restriction = item.classRestriction {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text(AppLanguageManager.shared.localizedFormat("For %@ class — switch class to equip", restriction.localizedName))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(Theme.warning)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.warning.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    HStack(spacing: 12) {
                        if item.combatPowerBonus > 0 {
                            StatChip(icon: "bolt.fill", label: "POWER", value: "+\(item.combatPowerBonus)", color: accentColor)
                        }
                        if item.defense > 0 {
                            StatChip(icon: "shield.fill", label: "DEFENSE", value: "+\(item.defense)", color: Theme.success)
                        }
                    }

                    HStack(spacing: 10) {
                        if !isOwned {
                            let missingGold = max(0, item.cost - (FirebaseService.shared.currentCharacter?.gold ?? 0))
                            let buyLabel = canAfford
                                ? AppLanguageManager.shared.localizedFormat("BUY %lldg", item.cost)
                                : AppLanguageManager.shared.localizedFormat("NEED %lldg MORE", missingGold)
                            let holdBuyLabel = AppLanguageManager.shared.localizedFormat("HOLD TO BUY · %lldg", item.cost)
                            if canAfford && (item.rarity.sortRank >= 2 || !isClassAllowed) {
                                HoldToConfirmButton(
                                    title: isBusy ? "PROCESSING..." : holdBuyLabel,
                                    holdingTitle: "FORGING GEAR...",
                                    icon: "hammer.fill",
                                    accentColor: isClassAllowed ? Theme.kingdomGoldBright : Theme.warning,
                                    textColor: isClassAllowed ? Theme.kingdomGoldBright : Theme.warning,
                                    holdDuration: 0.75,
                                    biome: .royalKingdom,
                                    isDisabled: isBusy
                                ) {
                                    onAction(.buy)
                                }
                            } else {
                                ActionButton(
                                    label: isBusy ? "PROCESSING..." : buyLabel,
                                    icon: canAfford ? "cart.fill" : "lock.fill",
                                    color: canAfford ? Theme.kingdomGoldBright : Color.gray,
                                    textColor: canAfford ? Color(hex: "1B1206") : Theme.textMuted,
                                    enabled: canAfford && !isBusy
                                ) { onAction(.buy) }
                            }
                        } else if isEquipped {
                            ActionButton(
                                label: isBusy ? "PROCESSING..." : "UNEQUIP",
                                icon: "xmark.circle.fill",
                                color: Theme.danger,
                                textColor: .white,
                                enabled: !isBusy
                            ) { onAction(.unequip) }
                        } else if !isClassAllowed, let restriction = item.classRestriction {
                            ActionButton(
                                label: AppLanguageManager.shared.localizedFormat("%@ ONLY", restriction.localizedName.uppercased()),
                                icon: "lock.fill",
                                color: Theme.danger,
                                textColor: Theme.textMuted,
                                enabled: false
                            ) {}
                        } else {
                            let equipForeground = FirebaseService.shared.currentCharacter?.selectedClass.contrastingForeground ?? .white
                            ActionButton(
                                label: isBusy ? "PROCESSING..." : "EQUIP",
                                icon: "checkmark.circle.fill",
                                color: accentColor,
                                textColor: equipForeground,
                                enabled: !isBusy
                            ) { onAction(.equip) }
                        }
                    }
                }
                .padding(14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .royalCard(
            cornerRadius: 16,
            padding: 0,
            accentColor: isEquipped ? Theme.kingdomGoldBright : item.rarity.color
        )
        .overlay {
            if item.rarity.sortRank >= 2 {
                RoyalSheenOverlay(cornerRadius: 16, ambientPeriodSeconds: 3.8)
            }
        }
    }
}

// MARK: – Sub-components

private struct RarityBadge: View {
    let rarity: ItemRarity
    var body: some View {
        Text(LocalizedStringKey(rarity.rawValue.uppercased()))
            .font(.system(size: 10, weight: .black, design: .monospaced))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(rarity.color.opacity(0.2))
            .foregroundStyle(rarity.color)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

private struct StatChip: View {
    let icon: String
    let label: String
    let value: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(LocalizedStringKey(label))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.textMuted)
                Text(value)
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundStyle(color)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(color.opacity(0.11))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(color.opacity(0.24), lineWidth: 1))
        .frame(maxWidth: .infinity)
    }
}

private struct ActionButton: View {
    let label: String
    let icon: String
    let color: Color
    let textColor: Color
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                Text(LocalizedStringKey(label))
                    .font(.system(size: 12, weight: .black, design: .monospaced))
            }
            .frame(maxWidth: .infinity)
        }
        .disabled(!enabled)
        .buttonStyle(
            TactileCapButtonStyle(
                fill: color,
                lipColor: color.opacity(0.45),
                textColor: textColor,
                cornerRadius: 12,
                biome: .royalKingdom,
                verticalPadding: 11
            )
        )
    }
}
