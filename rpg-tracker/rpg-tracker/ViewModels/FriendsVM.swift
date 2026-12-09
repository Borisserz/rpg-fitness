import Foundation
import Combine
import SwiftUI

private struct FriendsSyncSignature: Equatable {
    let id: String?
    let friends: [String]
    let friendRequests: [String]
}

@MainActor
class FriendsVM: ObservableObject {
    @Published var friends: [Character] = []
    @Published var friendRequests: [Character] = []
    @Published var searchResults: [Character] = []
    @Published var isLoading = false
    @Published var searchIsLoading = false
    @Published var pendingRequestUids: Set<String> = []
    @Published var searchText: String = ""
    
    private var cancellables = Set<AnyCancellable>()
    nonisolated(unsafe) private var searchTask: Task<Void, Never>?
    nonisolated(unsafe) private var fetchTask: Task<Void, Never>?

    nonisolated deinit {
        searchTask?.cancel()
        fetchTask?.cancel()
    }
    
    init() {
        FirebaseService.shared.$currentCharacter
            .map { char -> FriendsSyncSignature in
                FriendsSyncSignature(
                    id: char?.id,
                    friends: char?.unwrappedFriends ?? [],
                    friendRequests: char?.unwrappedFriendRequests ?? []
                )
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                guard let char = FirebaseService.shared.currentCharacter else {
                    self.fetchTask?.cancel()
                    self.searchTask?.cancel()
                    self.friends = []
                    self.friendRequests = []
                    self.searchResults = []
                    self.pendingRequestUids.removeAll()
                    self.isLoading = false
                    self.searchIsLoading = false
                    return
                }
                self.fetchData(for: char)
            }
            .store(in: &cancellables)

        FirebaseService.shared.$blockedUsersRevision
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, let char = FirebaseService.shared.currentCharacter else { return }
                self.fetchData(for: char)
                if !self.searchText.isEmpty {
                    self.performSearch(query: self.searchText)
                }
            }
            .store(in: &cancellables)
        
        // Debounced search
        $searchText
            .debounce(for: .milliseconds(350), scheduler: DispatchQueue.main)
            .removeDuplicates()
            .sink { [weak self] query in
                self?.performSearch(query: query)
            }
            .store(in: &cancellables)
    }
    
    func refresh() {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        fetchData(for: char)
    }

    func refreshAsync() async {
        guard let char = FirebaseService.shared.currentCharacter else { return }
        await fetchDataAsync(for: char)
    }

    func fetchData(for char: Character) {
        fetchTask?.cancel()
        if friends.isEmpty && friendRequests.isEmpty {
            isLoading = true
        }
        fetchTask = Task { [weak self] in
            await self?.fetchDataAsync(for: char)
        }
    }

    private func fetchDataAsync(for char: Character) async {
        let fetchedFriends = await FirebaseService.shared.fetchCharacters(byUids: char.unwrappedFriends)
        let fetchedRequests = await FirebaseService.shared.fetchCharacters(byUids: char.unwrappedFriendRequests)
        guard !Task.isCancelled else { return }

        let blocked = BlockedUsersStore.blockedUIDs
        self.friends = fetchedFriends.filter { !blocked.contains($0.id) }
        self.friendRequests = fetchedRequests.filter { !blocked.contains($0.id) }
        self.isLoading = false
    }
    
    private func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchTask?.cancel()
            searchIsLoading = false
            searchResults = []
            return
        }
        searchTask?.cancel()
        searchTask = Task {
            await MainActor.run { self.searchIsLoading = true }
            let results = await FirebaseService.shared.searchPlayers(query: trimmed)
            guard !Task.isCancelled else { return }
            let myId = FirebaseService.shared.currentCharacter?.id ?? ""
            let blocked = BlockedUsersStore.blockedUIDs
            await MainActor.run {
                self.searchResults = results.filter { $0.id != myId && !blocked.contains($0.id) }
                self.searchIsLoading = false
            }
        }
    }
    
    func sendFriendRequest(to uid: String) {
        pendingRequestUids.insert(uid)
        Task { [weak self] in
            let ok = await FirebaseService.shared.sendFriendRequest(to: uid)
            if !ok {
                await MainActor.run {
                    _ = self?.pendingRequestUids.remove(uid)
                }
            }
        }
    }
    
    func acceptRequest(from uid: String) {
        Task {
            await FirebaseService.shared.acceptFriendRequest(from: uid)
        }
    }
    
    func declineRequest(from uid: String) {
        FirebaseService.shared.declineFriendRequest(from: uid)
    }
    
    func isFriend(_ uid: String) -> Bool {
        friends.contains(where: { $0.id == uid })
    }
    
    func hasPendingRequest(to uid: String) -> Bool {
        pendingRequestUids.contains(uid)
    }
    
    func isIncomingRequest(from uid: String) -> Bool {
        friendRequests.contains(where: { $0.id == uid })
    }
}
