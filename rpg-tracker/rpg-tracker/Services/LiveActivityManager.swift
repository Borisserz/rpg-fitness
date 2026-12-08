import Foundation
import ActivityKit

@MainActor
public final class LiveActivityManager {
    public static let shared = LiveActivityManager()

    private var activeSessionToken: String? = nil
    private var activeActivityId: String? = nil
    private var updateQueueTask: Task<Void, Never>? = nil
    private var latestUpdateGeneration: UInt64 = 0

    private let areActivitiesEnabled: @MainActor () -> Bool
    private let existingActivityIds: @MainActor () -> [String]
    private let requestActivity: @MainActor (FitRPGLiveActivityAttributes, ActivityContent<FitRPGLiveActivityAttributes.ContentState>) -> String?
    private let updateActivity: @MainActor (String, ActivityContent<FitRPGLiveActivityAttributes.ContentState>) async -> Void
    private let endActivity: @MainActor (String) async -> Void

    private convenience init() {
        var activityCache: [String: Activity<FitRPGLiveActivityAttributes>] = [:]
        self.init(
            areActivitiesEnabled: {
                ActivityAuthorizationInfo().areActivitiesEnabled
            },
            existingActivityIds: {
                let liveIds = Activity<FitRPGLiveActivityAttributes>.activities.map(\.id)
                var combined = liveIds
                for cachedId in activityCache.keys where !combined.contains(cachedId) {
                    combined.append(cachedId)
                }
                return combined
            },
            requestActivity: { attributes, content in
                do {
                    let activity = try Activity.request(
                        attributes: attributes,
                        content: content,
                        pushType: nil
                    )
                    activityCache[activity.id] = activity
                    #if DEBUG
                    print("Successfully requested Live Activity: \(activity.id)")
                    #endif
                    return activity.id
                } catch {
                    #if DEBUG
                    print("Error requesting Live Activity: \(error.localizedDescription)")
                    #endif
                    return nil
                }
            },
            updateActivity: { id, content in
                if let activity = activityCache[id]
                    ?? Activity<FitRPGLiveActivityAttributes>.activities.first(where: { $0.id == id }) {
                    await activity.update(content)
                }
            },
            endActivity: { id in
                let activity = activityCache.removeValue(forKey: id)
                    ?? Activity<FitRPGLiveActivityAttributes>.activities.first(where: { $0.id == id })
                guard let activity else { return }
                let finalContent = ActivityContent(state: activity.content.state, staleDate: nil)
                await activity.end(finalContent, dismissalPolicy: .immediate)
                #if DEBUG
                print("Live Activity ended (\(id)).")
                #endif
            }
        )
    }

    internal init(
        areActivitiesEnabled: @escaping @MainActor () -> Bool,
        existingActivityIds: @escaping @MainActor () -> [String],
        requestActivity: @escaping @MainActor (FitRPGLiveActivityAttributes, ActivityContent<FitRPGLiveActivityAttributes.ContentState>) -> String?,
        updateActivity: @escaping @MainActor (String, ActivityContent<FitRPGLiveActivityAttributes.ContentState>) async -> Void,
        endActivity: @escaping @MainActor (String) async -> Void
    ) {
        self.areActivitiesEnabled = areActivitiesEnabled
        self.existingActivityIds = existingActivityIds
        self.requestActivity = requestActivity
        self.updateActivity = updateActivity
        self.endActivity = endActivity
    }

    @discardableResult
    private func enqueueOperation(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = updateQueueTask
        let task = Task { @MainActor in
            await previous?.value
            await work()
        }
        updateQueueTask = task
        return task
    }

    internal func flushPendingOperationsForTesting() async {
        await updateQueueTask?.value
    }

    @discardableResult
    public func startLiveActivity(
        bossName: String?,
        bossImage: String?,
        exerciseName: String,
        initialReps: Int,
        bossCurrentHP: Int,
        bossMaxHP: Int,
        endDate: Date
    ) -> String? {
        latestUpdateGeneration &+= 1
        let previousActivityId = activeActivityId
        activeActivityId = nil

        guard areActivitiesEnabled() else {
            activeSessionToken = nil
            enqueueOperation { [weak self] in
                guard let self else { return }
                await self.endStaleActivities(including: previousActivityId)
            }
            #if DEBUG
            print("Live Activities are not enabled.")
            #endif
            return nil
        }

        let sessionToken = UUID().uuidString
        activeSessionToken = sessionToken

        let attributes = FitRPGLiveActivityAttributes(
            bossName: bossName,
            bossImage: bossImage,
            exerciseName: exerciseName
        )

        let initialContentState = FitRPGLiveActivityAttributes.ContentState(
            repCount: initialReps,
            bossCurrentHP: bossCurrentHP,
            bossMaxHP: bossMaxHP,
            endDate: endDate
        )

        let activityContent = ActivityContent(
            state: initialContentState,
            staleDate: Date().addingTimeInterval(3600),
            relevanceScore: 100
        )

        // Serialize stale cleanup BEFORE requesting the new Live Activity so rapid restarts
        // or immediate ends never race or leak an orphaned Live Activity.
        enqueueOperation { [weak self] in
            guard let self else { return }
            await self.endStaleActivities(including: previousActivityId)
            guard self.activeSessionToken == sessionToken else { return }
            if let newId = self.requestActivity(attributes, activityContent) {
                if self.activeSessionToken == sessionToken {
                    self.activeActivityId = newId
                } else {
                    await self.endActivity(newId)
                }
            }
        }

        return sessionToken
    }

    public func updateLiveActivity(
        repCount: Int,
        bossCurrentHP: Int,
        bossMaxHP: Int,
        endDate: Date
    ) {
        guard let expectedSession = activeSessionToken else { return }

        let updatedContentState = FitRPGLiveActivityAttributes.ContentState(
            repCount: repCount,
            bossCurrentHP: bossCurrentHP,
            bossMaxHP: bossMaxHP,
            endDate: endDate
        )

        let activityContent = ActivityContent(
            state: updatedContentState,
            staleDate: Date().addingTimeInterval(3600),
            relevanceScore: 100
        )

        latestUpdateGeneration &+= 1
        let targetGeneration = latestUpdateGeneration
        enqueueOperation { [weak self] in
            guard let self,
                  self.latestUpdateGeneration == targetGeneration,
                  self.activeSessionToken == expectedSession,
                  let activityId = self.activeActivityId else { return }
            await self.updateActivity(activityId, activityContent)
        }
    }

    public func endLiveActivity(activityId: String? = nil) async {
        if let targetId = activityId {
            let matchesCurrent = (activeSessionToken == targetId) || (activeActivityId == targetId)
            let capturedActiveId: String?
            if matchesCurrent {
                // Bump generation & clear session synchronously so any in-flight update or pending start is cancelled.
                latestUpdateGeneration &+= 1
                activeSessionToken = nil
                capturedActiveId = activeActivityId
                activeActivityId = nil
            } else {
                capturedActiveId = nil
            }

            let op = enqueueOperation { [weak self] in
                guard let self else { return }
                var idsToEnd: [String] = []
                if let capturedActiveId {
                    idsToEnd.append(capturedActiveId)
                }
                for existingId in self.existingActivityIds() where existingId == targetId || existingId == capturedActiveId {
                    if !idsToEnd.contains(existingId) {
                        idsToEnd.append(existingId)
                    }
                }
                for id in idsToEnd {
                    await self.endActivity(id)
                }
            }
            await op.value
            return
        }

        // Global teardown (e.g. cold launch / sign out): invalidate all queued updates and serialize ending everything.
        latestUpdateGeneration &+= 1
        activeSessionToken = nil
        let capturedActiveId = activeActivityId
        activeActivityId = nil

        let op = enqueueOperation { [weak self] in
            guard let self else { return }
            await self.endStaleActivities(including: capturedActiveId)
        }
        await op.value
    }

    private func endStaleActivities(including extraId: String?) async {
        var idsToEnd = existingActivityIds()
        if let extraId, !idsToEnd.contains(extraId) {
            idsToEnd.append(extraId)
        }
        for id in idsToEnd {
            await endActivity(id)
        }
    }
}
