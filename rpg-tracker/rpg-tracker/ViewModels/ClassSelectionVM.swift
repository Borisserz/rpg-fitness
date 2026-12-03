import Foundation
import Combine
import FirebaseAuth
import FirebaseFunctions

class ClassSelectionVM: ObservableObject {
    @Published var username: String = ""
    @Published var selectedClass: CharacterClass
    @Published var isSubmitting: Bool = false
    @Published var showError: Bool = false
    @Published var errorMessage: String = ""

    private let firebaseService = FirebaseService.shared

    nonisolated deinit {}

    init() {
        if let existing = FirebaseService.shared.currentCharacter {
            self.selectedClass = existing.selectedClass
            self.username = existing.username
        } else if let prefRaw = UserDefaults.standard.string(forKey: "preferred_starter_class"),
                  let pref = CharacterClass(rawValue: prefRaw) {
            self.selectedClass = pref
        } else {
            self.selectedClass = .swordsman
        }
    }

    var isSwitchingExistingCharacter: Bool {
        firebaseService.currentCharacter != nil
    }

    var selectedWeapon: EquipmentItem? {
        EquipmentItem.starterWeapons[selectedClass]
    }

    var selectedArmor: EquipmentItem? {
        EquipmentItem.starterArmors[selectedClass]
    }

    func confirmSelection(completion: @escaping (Bool) -> Void) {
        if isSwitchingExistingCharacter {
            isSubmitting = true
            showError = false
            firebaseService.switchPrimaryClass(selectedClass) { [weak self] ok, errMsg in
                guard let self else {
                    completion(ok)
                    return
                }
                self.isSubmitting = false
                if !ok {
                    self.errorMessage = errMsg ?? AppLanguageManager.shared.localized("Failed to switch class. Check your connection.")
                    self.showError = true
                }
                completion(ok)
            }
            return
        }

        guard let cleanName = UGCText.heroName(username) else {
            errorMessage = AppLanguageManager.shared.localized("Use 2–18 letters or numbers. No links or slurs.")
            showError = true
            completion(false)
            return
        }

        guard let uid = Auth.auth().currentUser?.uid else {
            errorMessage = AppLanguageManager.shared.localized("Not connected to server. Please check your internet connection.")
            showError = true
            completion(false)
            return
        }

        isSubmitting = true
        showError = false

        Task { @MainActor [weak self] in
            guard let self = self else { return }

            do {
                _ = try await Functions.functions().httpsCallable("createFitRPGHero").call([
                    "username": cleanName,
                    "selectedClass": self.selectedClass.rawValue,
                ])
                if FirebaseService.shared.currentCharacter == nil {
                    let defaultWeapon = EquipmentItem.starterWeapons[self.selectedClass]
                    let defaultArmor = EquipmentItem.starterArmors[self.selectedClass]
                    FirebaseService.shared.currentCharacter = Character(
                        id: uid,
                        username: cleanName,
                        selectedClass: self.selectedClass,
                        level: 1,
                        xp: 0,
                        gold: 100,
                        energy: 100,
                        maxEnergy: 100,
                        basePower: 100,
                        stats: CharacterStats(),
                        equippedWeaponId: defaultWeapon?.id,
                        equippedArmorId: defaultArmor?.id,
                        clanId: nil,
                        avatarName: self.selectedClass.defaultAvatarName
                    )
                }
                FirebaseService.shared.isLoadingCharacter = false
                FirebaseService.shared.startListeningToCharacter(uid: uid)
                TrackingManager.shared.track(.heroCreated(characterClass: self.selectedClass.rawValue))
                self.isSubmitting = false
                completion(true)
            } catch let error as NSError {
                self.isSubmitting = false
                let code = FunctionsErrorCode(rawValue: error.code)
                if code == .alreadyExists {
                    self.errorMessage = AppLanguageManager.shared.localized("This name is already taken. Please choose another.")
                } else if code == .invalidArgument {
                    self.errorMessage = AppLanguageManager.shared.localized("Use 2–18 letters or numbers. No links or slurs.")
                } else {
                    self.errorMessage = FirebaseService.userFacingCallableError(
                        error,
                        fallback: AppLanguageManager.shared.localized("Failed to save your character. Please try again.")
                    )
                }
                self.showError = true
                completion(false)
                #if DEBUG
                print("Error creating character via createFitRPGHero: \(error)")
                #endif
            }
        }
    }
}
