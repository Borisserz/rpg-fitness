import Foundation
import FirebaseAuth
import FirebaseFirestore

/// FitRPG-isolated UGC block list (Guideline 1.2). Local cache + Firestore `users/{uid}/fitrpg_blocked/{targetUid}`.
/// Kept strictly separate from shared WorkoutTracker `users/{uid}/blocked` so deleting a FitRPG
/// account never touches sibling apps, while solo FitRPG accounts remain 100% cleanly deletable.
enum BlockedUsersStore {
    private static let keyPrefix = "fitrpg_blocked_uids"
    private static let remoteCollection = "fitrpg_blocked"

    private static func storageKey(for uid: String? = Auth.auth().currentUser?.uid) -> String {
        guard let uid, !uid.isEmpty else { return keyPrefix }
        return "\(keyPrefix)_\(uid)"
    }

    static var blockedUIDs: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: storageKey()) ?? [])
    }

    static func clearLocalCache(for uid: String? = Auth.auth().currentUser?.uid) {
        UserDefaults.standard.removeObject(forKey: storageKey(for: uid))
        UserDefaults.standard.removeObject(forKey: keyPrefix)
    }

    static func isBlocked(_ uid: String) -> Bool {
        blockedUIDs.contains(uid)
    }

    static func block(_ uid: String) {
        guard !uid.isEmpty else { return }
        if let me = Auth.auth().currentUser?.uid, me == uid { return }
        var next = blockedUIDs
        next.insert(uid)
        persistLocal(next)
        writeRemoteBlock(uid)
    }

    static func unblock(_ uid: String) {
        var next = blockedUIDs
        next.remove(uid)
        persistLocal(next)
        removeRemoteBlock(uid)
    }

    /// Load server list on login, union with device cache, push local-only entries up.
    static func syncWithServer(ownerUid: String) async {
        guard !ownerUid.isEmpty else { return }
        let ref = Firestore.firestore()
            .collection("users").document(ownerUid)
            .collection(remoteCollection)
        do {
            let snap = try await ref.getDocuments()
            let remote = Set(snap.documents.map(\.documentID).filter { !$0.isEmpty && $0 != ownerUid })
            let local = Set(UserDefaults.standard.stringArray(forKey: storageKey(for: ownerUid)) ?? [])
                .filter { $0 != ownerUid }
            let merged = remote.union(local)
            persistLocal(merged, for: ownerUid)

            let missingOnServer = merged.subtracting(remote)
            for target in missingOnServer {
                try await ref.document(target).setData([
                    "blockedAt": FieldValue.serverTimestamp()
                ], merge: true)
            }
        } catch {
            #if DEBUG
            print("BlockedUsersStore sync failed: \(error)")
            #endif
        }
    }

    private static func persistLocal(_ uids: Set<String>, for uid: String? = Auth.auth().currentUser?.uid) {
        UserDefaults.standard.set(Array(uids), forKey: storageKey(for: uid))
    }

    private static func writeRemoteBlock(_ uid: String) {
        guard let owner = Auth.auth().currentUser?.uid, owner != uid else { return }
        Firestore.firestore()
            .collection("users").document(owner)
            .collection(remoteCollection).document(uid)
            .setData(["blockedAt": FieldValue.serverTimestamp()], merge: true)
    }

    private static func removeRemoteBlock(_ uid: String) {
        guard let owner = Auth.auth().currentUser?.uid else { return }
        Firestore.firestore()
            .collection("users").document(owner)
            .collection(remoteCollection).document(uid)
            .delete()
    }
}
