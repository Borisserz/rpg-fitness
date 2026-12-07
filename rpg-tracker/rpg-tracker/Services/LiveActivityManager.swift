import Foundation
import ActivityKit

@MainActor
public final class LiveActivityManager {
    public static let shared = LiveActivityManager()
    
    private init() {}
    
    private var activeActivity: Activity<FitRPGLiveActivityAttributes>? = nil
    private var updateQueueTask: Task<Void, Never>? = nil
    private var latestUpdateGeneration: UInt64 = 0

    private func enqueueOperation(_ work: @escaping @MainActor () async -> Void) {
        let previous = updateQueueTask
        updateQueueTask = Task { @MainActor in
            await previous?.value
            await work()
        }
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
        // End any previous or orphaned FitRPG Live Activities without racing the new assignment.
        let existingActivities = Activity<FitRPGLiveActivityAttributes>.activities
        let previousActive = activeActivity
        activeActivity = nil
        if !existingActivities.isEmpty || previousActive != nil {
            var toEnd: [Activity<FitRPGLiveActivityAttributes>] = existingActivities
            if let prev = previousActive, !toEnd.contains(where: { $0.id == prev.id }) {
                toEnd.append(prev)
            }
            enqueueOperation {
                for stale in toEnd {
                    let finalContent = ActivityContent(state: stale.content.state, staleDate: nil)
                    await stale.end(finalContent, dismissalPolicy: .immediate)
                }
            }
        }
        
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            #if DEBUG
            print("Live Activities are not enabled.")
            #endif
            return nil
        }
        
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
        
        do {
            activeActivity = try Activity.request(
                attributes: attributes,
                content: activityContent,
                pushType: nil
            )
            #if DEBUG
            print("Successfully requested Live Activity: \(activeActivity?.id ?? "nil")")
            #endif
            return activeActivity?.id
        } catch {
            #if DEBUG
            print("Error requesting Live Activity: \(error.localizedDescription)")
            #endif
            return nil
        }
    }
    
    public func updateLiveActivity(
        repCount: Int,
        bossCurrentHP: Int,
        bossMaxHP: Int,
        endDate: Date
    ) {
        guard let activity = activeActivity else { return }
        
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
            guard let self, self.latestUpdateGeneration == targetGeneration else { return }
            await activity.update(activityContent)
        }
    }
    
    public func endLiveActivity(activityId: String? = nil) async {
        if let targetId = activityId {
            // Only end if it matches the currently active activity or is still registered by ActivityKit
            if let current = activeActivity, current.id == targetId {
                activeActivity = nil
                let finalContent = ActivityContent(state: current.content.state, staleDate: nil)
                await current.end(finalContent, dismissalPolicy: .immediate)
                #if DEBUG
                print("Live Activity ended (\(targetId)).")
                #endif
            } else if let orphan = Activity<FitRPGLiveActivityAttributes>.activities.first(where: { $0.id == targetId }) {
                let finalContent = ActivityContent(state: orphan.content.state, staleDate: nil)
                await orphan.end(finalContent, dismissalPolicy: .immediate)
                #if DEBUG
                print("Orphaned Live Activity ended (\(targetId)).")
                #endif
            }
            return
        }

        // Clear reference before awaiting so a concurrent startLiveActivity cannot be wiped out.
        let activity = activeActivity
        activeActivity = nil
        let allToEnd = Activity<FitRPGLiveActivityAttributes>.activities
        if let activity, !allToEnd.contains(where: { $0.id == activity.id }) {
            let finalContent = ActivityContent(state: activity.content.state, staleDate: nil)
            await activity.end(finalContent, dismissalPolicy: .immediate)
        }
        for item in allToEnd {
            let finalContent = ActivityContent(state: item.content.state, staleDate: nil)
            await item.end(finalContent, dismissalPolicy: .immediate)
        }
        #if DEBUG
        if activity != nil || !allToEnd.isEmpty {
            print("Live Activity ended.")
        }
        #endif
    }
}
