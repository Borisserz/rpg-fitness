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

    deinit {}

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
            firebaseService.switchPrimaryClass(selectedClass)
            completion(true)
            return
        }

        guard let cleanName = UGCText.heroName(username) else {
            errorMessage = "Use 2–18 letters or numbers. No links or slurs."
            showError = true
            return
        }

        guard Auth.auth().currentUser?.uid != nil else {
            errorMessage = "Not connected to server. Please check your internet connection."
            showError = true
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
                self.isSubmitting = false
                completion(true)
            } catch let error as NSError {
                self.isSubmitting = false
                let code = FunctionsErrorCode(rawValue: error.code)
                if code == .alreadyExists {
                    self.errorMessage = "This name is already taken. Please choose another."
                } else if code == .invalidArgument {
                    self.errorMessage = "Use 2–18 letters or numbers. No links or slurs."
                } else {
                    self.errorMessage = "Failed to save your character. Please try again."
                }
                self.showError = true
                print("Error creating character via createFitRPGHero: \(error)")
            }
        }
    }
}
