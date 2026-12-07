if (process.env.FITRPG_SAFE_DEPLOY !== "1") {
  console.error(
    "ABORT: Do NOT run bare firebase deploy from rpg-fitness (shared default codebase hosts FoodTracker, WorkoutTracker, Wardrobe). Run ./scripts/deploy-fitrpg-safe.sh instead."
  );
  process.exit(1);
}
