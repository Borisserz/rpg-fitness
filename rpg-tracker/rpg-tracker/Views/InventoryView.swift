import SwiftUI

struct InventoryView: View {
    @ObservedObject var firebaseService = FirebaseService.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: EquipmentSlot
    @State private var selectedItem: EquipmentItem? = nil
    @State private var showArmoryShop = false

    init(initialSlot: EquipmentSlot = .weapon) {
        _selectedTab = State(initialValue: initialSlot)
    }

    private var character: Character {
        firebaseService.currentCharacter ?? Character(id: "local", username: "Hero", selectedClass: .archer)
    }

    private var ownedWeapons: [EquipmentItem] {
        character.ownedEquipmentIds
            .compactMap { EquipmentItem.findWeapon(by: $0) }
            .sorted {
                if $0.rarity.sortRank != $1.rarity.sortRank { return $0.rarity.sortRank > $1.rarity.sortRank }
                return $0.combatPowerBonus > $1.combatPowerBonus
            }
    }

    private var ownedArmors: [EquipmentItem] {
        character.ownedEquipmentIds
            .compactMap { EquipmentItem.findArmor(by: $0) }
            .sorted {
                if $0.rarity.sortRank != $1.rarity.sortRank { return $0.rarity.sortRank > $1.rarity.sortRank }
                return $0.defense > $1.defense
            }
    }

    private var ownedRings: [EquipmentItem] {
        character.ownedEquipmentIds
            .compactMap { EquipmentItem.findRing(by: $0) }
            .sorted { $0.rarity.sortRank > $1.rarity.sortRank }
    }

    private var ownedAmulets: [EquipmentItem] {
        character.ownedEquipmentIds
            .compactMap { EquipmentItem.findAmulet(by: $0) }
            .sorted { $0.rarity.sortRank > $1.rarity.sortRank }
    }

    private var slotSelectionIndex: Binding<Int> {
        let slots: [EquipmentSlot] = [.weapon, .armor, .ring, .amulet]
        return Binding(
            get: { slots.firstIndex(of: selectedTab) ?? 0 },
            set: { idx in
                if slots.indices.contains(idx) {
                    selectedTab = slots[idx]
                }
            }
        )
    }

    var body: some View {
        ZStack {
            AnimatedBackgroundView(backgroundType: .shop, isAnimated: false)

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("MY INVENTORY")
                            .font(.system(.title3, design: .rounded).weight(.black))
                            .foregroundStyle(Theme.kingdomGoldBright)
                            .tracking(1.0)

                        Text(AppLanguageManager.shared.localizedFormat("%d ITEMS", ownedWeapons.count + ownedArmors.count + ownedRings.count + ownedAmulets.count))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    RPGCloseButton(action: { dismiss() }, biome: .royalKingdom)
                }
                .padding(.horizontal)
                .padding(.top, 18)
                .padding(.bottom, 14)

                PillSegmentPicker(
                    selection: slotSelectionIndex,
                    items: ["WEAPONS", "ARMOR", "RINGS", "AMULETS"],
                    accentColor: Theme.kingdomGoldBright
                )
                .padding(.horizontal)
                .padding(.bottom, 16)

                ScrollView(showsIndicators: false) {
                    let items: [EquipmentItem] = {
                        switch selectedTab {
                        case .weapon: return ownedWeapons
                        case .armor: return ownedArmors
                        case .ring: return ownedRings
                        case .amulet: return ownedAmulets
                        }
                    }()

                    if items.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "backpack.fill")
                                .font(.system(size: 42))
                                .foregroundStyle(Theme.kingdomGold.opacity(0.6))
                            Text(AppLanguageManager.shared.localizedFormat("No %@ owned yet", AppLanguageManager.shared.localized(selectedTab.rawValue).lowercased()))
                                .font(.headline)
                                .foregroundStyle(Theme.textSecondary)

                            Button("Visit Armory Shop") {
                                HapticManager.selection()
                                showArmoryShop = true
                            }
                            .buttonStyle(KingdomGoldButtonStyle(verticalPadding: 12))
                            .frame(maxWidth: 230)
                        }
                        .padding(.top, 70)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 16)], spacing: 16) {
                            ForEach(items) { item in
                                let isEquipped = (character.equippedWeaponId == item.id)
                                    || (character.equippedArmorId == item.id)
                                    || (character.equippedRingId == item.id)
                                    || (character.equippedAmuletId == item.id)
                                let isClassLocked = item.classRestriction != nil && item.classRestriction != character.selectedClass
                                InventoryGridCell(item: item, isEquipped: isEquipped, isClassLocked: isClassLocked) {
                                    withAnimation(reduceMotion ? nil : Theme.Motion.snappy) {
                                        selectedItem = item
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 40)
                    }
                }
            }
            .readableContainer()

            if let item = selectedItem {
                ZStack {
                    Color.black.opacity(0.65)
                        .ignoresSafeArea()
                        .onTapGesture {
                            withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) { selectedItem = nil }
                        }

                    VStack {
                        Spacer()
                        InventoryItemSheet(item: item, character: character) {
                            withAnimation(reduceMotion ? nil : Theme.Motion.easeOut) { selectedItem = nil }
                        }
                        .transition(.move(edge: .bottom))
                    }
                }
                .zIndex(100)
            }
        }
        .sheet(isPresented: $showArmoryShop) {
            ArmoryShopView(initialSlot: selectedTab)
        }
    }
}

struct TabButton: View {
    var title: String
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(LocalizedStringKey(title))
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundStyle(isSelected ? Color.black : Theme.textSecondary)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.kingdomGoldBright)
                    }
                }
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct InventoryGridCell: View {
    var item: EquipmentItem
    var isEquipped: Bool
    var isClassLocked: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    ItemIconView(item: item, fallbackIcon: "shield.fill")
                        .frame(width: 82, height: 82)
                        .foregroundStyle(item.rarity.color)
                        .opacity(isClassLocked ? 0.55 : 1.0)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isEquipped ? Theme.kingdomGoldBright : item.rarity.color.opacity(0.42), lineWidth: isEquipped ? 2 : 1)
                        )

                    if isEquipped {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Theme.success)
                                    .background(Circle().fill(Color.black))
                                    .padding(4)
                            }
                        }
                    } else if isClassLocked {
                        VStack {
                            HStack {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Theme.warning)
                                    .padding(5)
                                    .background(Color.black.opacity(0.75))
                                    .clipShape(Circle())
                                Spacer()
                            }
                            Spacer()
                        }
                        .padding(4)
                    }
                }

                Text(LocalizedStringKey(item.name))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isClassLocked ? Theme.textSecondary : .white)
                    .lineLimit(1)
            }
        }
        .buttonStyle(TactileButtonStyle())
    }
}

struct InventoryItemSheet: View {
    var item: EquipmentItem
    var character: Character
    var onClose: () -> Void
    @ObservedObject var firebaseService = FirebaseService.shared
    @State private var isApplying: Bool = false
    @State private var actionError: String? = nil

    var isEquipped: Bool {
        character.equippedWeaponId == item.id
            || character.equippedArmorId == item.id
            || character.equippedRingId == item.id
            || character.equippedAmuletId == item.id
    }

    private var isWrongClass: Bool {
        if let restriction = item.classRestriction, restriction != character.selectedClass {
            return true
        }
        return false
    }

    private var equippedInSameSlot: EquipmentItem? {
        switch item.slot {
        case .weapon: return character.equippedWeapon
        case .armor: return character.equippedArmor
        case .ring: return character.equippedRing
        case .amulet: return character.equippedAmulet
        }
    }

    private var comparisonDelta: (text: String, isNetUpgrade: Bool)? {
        guard !isEquipped, let eq = equippedInSameSlot else { return nil }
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
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                HStack(alignment: .top) {
                    ItemIconView(item: item, fallbackIcon: "shield.fill")
                        .frame(width: 78, height: 78)
                        .foregroundStyle(item.rarity.color)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(item.rarity.color.opacity(0.6), lineWidth: 1.5)
                        )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(LocalizedStringKey(item.name))
                            .font(.title3.weight(.black))
                            .foregroundStyle(.white)

                        Text(LocalizedStringKey(item.rarity.rawValue.uppercased()))
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(item.rarity.color.opacity(0.2))
                            .foregroundStyle(item.rarity.color)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                        if let restricted = item.classRestriction {
                            Text(AppLanguageManager.shared.localizedFormat("Class: %@", AppLanguageManager.shared.localized(restricted.rawValue)))
                                .font(.caption)
                                .foregroundStyle(restricted == character.selectedClass ? Theme.success : Theme.danger)
                        } else {
                            Text("Class: All")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(.leading, 8)

                    Spacer()

                    RPGCloseButton(action: onClose, biome: .royalKingdom)
                }

                Text(LocalizedStringKey(item.description))
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let delta = comparisonDelta {
                    Text(delta.text)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(delta.isNetUpgrade ? Theme.success : Theme.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack {
                    if item.slot == .weapon || item.combatPowerBonus > 0 {
                        StatBadge(icon: "bolt.fill", title: "POWER", value: "+\(item.combatPowerBonus)", color: Theme.kingdomGoldBright)
                    }
                    if item.slot == .armor || item.defense > 0 {
                        StatBadge(icon: "shield.fill", title: "DEFENSE", value: "+\(item.defense)", color: Theme.success)
                    }
                }

                if let actionError {
                    Text(LocalizedStringKey(actionError))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                }

                if isEquipped {
                    Button {
                        guard !isApplying else { return }
                        isApplying = true
                        actionError = nil
                        firebaseService.unequipItem(slot: item.slot) { ok, err in
                            isApplying = false
                            if ok {
                                HapticManager.selection()
                                onClose()
                            } else {
                                HapticManager.warning()
                                actionError = err ?? AppLanguageManager.shared.localized("Couldn't unequip item. Check your connection.")
                            }
                        }
                    } label: {
                        if isApplying {
                            ProgressView().tint(.white)
                        } else {
                            Text("UNEQUIP ITEM")
                        }
                    }
                    .disabled(isApplying)
                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .royalKingdom))
                } else if isWrongClass {
                    Button(action: {}) {
                        HStack {
                            Image(systemName: "lock.fill")
                            let restrictedLabel = item.classRestriction.map { AppLanguageManager.shared.localized($0.rawValue).uppercased() } ?? ""
                            Text(AppLanguageManager.shared.localizedFormat("WRONG CLASS (%@)", restrictedLabel))
                        }
                    }
                    .buttonStyle(RPGSecondaryButtonStyle(accentColor: Theme.danger, biome: .tavernMoss))
                    .disabled(true)
                } else {
                    Button {
                        guard !isApplying else { return }
                        isApplying = true
                        actionError = nil
                        firebaseService.equipItem(itemId: item.id, slot: item.slot) { ok, err in
                            isApplying = false
                            if ok {
                                HapticManager.medium()
                                onClose()
                            } else {
                                HapticManager.warning()
                                actionError = err ?? AppLanguageManager.shared.localized("Couldn't equip item. Check your connection.")
                            }
                        }
                    } label: {
                        if isApplying {
                            ProgressView().tint(.black)
                        } else {
                            Text("EQUIP ITEM")
                        }
                    }
                    .disabled(isApplying)
                    .buttonStyle(KingdomGoldButtonStyle())
                }
            }
            .royalCard(cornerRadius: 24, padding: 24, accentColor: item.rarity.color)
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .readableContainer(maxWidth: 500)
        }
    }
}

struct StatBadge: View {
    var icon: String
    var title: String
    var value: String
    var color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(color)
                .monospacedDigit()
            Text(LocalizedStringKey(title))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.11))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(color.opacity(0.32), lineWidth: 1)
        )
    }
}
