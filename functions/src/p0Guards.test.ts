import {
  findBlockedTerm,
  validateClanDescription,
  validateClanEmblem,
  validateClanName,
  validateHeroName,
} from "./ugcText";
import {
  applyBotTick,
  applyPlayerStrike,
  botTickDamage,
  cooldownReady,
  strikeDamage,
} from "./battleStrike";
import {
  addClanMember,
  addMemberReps,
  kickClanMember,
  removeClanMember,
  setClanRole,
} from "./clanGuards";
import {
  fitrpgAuthDeleteSafe,
  isFitRpgPlayerReport,
  moderationAfterReport,
} from "./accountSafety";

function assert(cond: boolean, msg: string) {
  if (!cond) throw new Error(msg);
}

const hero = { id: "u1", name: "Ada", health: 100, reps: 0 };
const foe = { id: "u2", name: "Bea", health: 80, reps: 0 };

assert(validateHeroName("Ada").ok, "plain hero name");
assert(!validateHeroName("a").ok, "one letter rejected");
assert(!validateHeroName("bad fuck name").ok, "slur rejected");
assert(!validateHeroName("see https://x.test").ok, "url rejected");
assert(findBlockedTerm("xxXPORN") === "porn", "blocked term case");
assert(validateClanName("Iron Guild").ok, "clan name");
assert(!validateClanDescription("mail me a@b.co").ok, "description contact");
assert(validateClanDescription("").ok, "empty description");
assert(validateClanEmblem("shield.fill").ok, "emblem");
assert(!validateClanEmblem("shield fill").ok, "emblem spaces");

assert(strikeDamage(100, true) === 15, "strike from base power");
assert(strikeDamage(100, false) === 7, "bad form halves");
assert(strikeDamage(99999, true) === 250, "strike cap");
assert(botTickDamage(1) === 13, "bot tick level 1");
assert(cooldownReady(undefined, 1000, 450), "first strike");
assert(!cooldownReady(1000, 1200, 450), "cooldown holds");

const strike = applyPlayerStrike({
  localTeam: [hero],
  opponentTeam: [foe],
  uid: "u1",
  damage: 30,
  eventId: "e1",
});
assert(strike.ok, "strike lands");
if (strike.ok) {
  assert(strike.opponentTeam[0].health === 50, "hp dropped on server");
  assert(strike.localTeam[0].reps === 1, "rep counted");
  assert(hero.health === 100, "input not mutated");
}
assert(!applyPlayerStrike({
  localTeam: [hero],
  opponentTeam: [foe],
  uid: "stranger",
  damage: 10,
  eventId: "e2",
}).ok, "stranger cannot strike");

const ticked = applyBotTick({
  localTeam: [hero],
  opponentTeam: [{ id: "bot_1", name: "Goblin", health: 90, reps: 0 }],
  damage: 10,
  rng: () => 0,
  eventId: () => "b1",
});
assert(ticked.didHit, "bot hits");
assert((ticked.localTeam[0].health || 0) === 90, "bot damage applied");

const clan = {
  members: [
    { id: "lead", role: "Leader", repsContributed: 0 },
    { id: "mem", role: "Member", repsContributed: 1 },
  ],
  memberIds: ["lead", "mem"],
  leaderId: "lead",
  level: 1,
  totalReps: 4,
};
const joined = addClanMember(clan, { id: "new", username: "Nova", role: "Member" });
assert(joined.ok && joined.members.length === 3, "open join appends self");
assert(!addClanMember(
  { ...clan, members: Array.from({ length: 10 }, (_, i) => ({ id: `m${i}` })) },
  { id: "overflow" }
).ok, "full clan rejects");
const left = removeClanMember(clan, "lead");
assert(left.ok && !left.empty && left.leaderId === "mem", "leader leave hands off");
assert(kickClanMember(clan, "mem", "lead").ok === false, "member cannot kick");
const promoted = setClanRole(clan, "lead", "mem", "Leader");
assert(promoted.ok && promoted.leaderId === "mem", "leader promotes");
const reps = addMemberReps(clan, "mem", 10);
assert(reps.ok && reps.totalReps === 14, "reps increment capped path");
assert(!addMemberReps(clan, "mem", 51).ok, "rep jump rejected");
assert(!addMemberReps(clan, "ghost", 1).ok, "outsider reps rejected");

assert(fitrpgAuthDeleteSafe(["username", "selectedClass", "gold"], [], "Archer"), "solo hero can drop auth");
assert(fitrpgAuthDeleteSafe(["username", "selectedClass", "bestStreak"], ["notifications"], "Mage"), "fitrpg extras ok");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass", "mealLogs"], [], "Archer"), "food field keeps auth");
assert(!fitrpgAuthDeleteSafe(["username", "selectedClass"], ["workouts"], "Archer"), "foreign subcollection keeps auth");
assert(!fitrpgAuthDeleteSafe(["calories"], [], undefined), "non hero keeps auth");
assert(isFitRpgPlayerReport({ app: "fitrpg", targetUid: "b", reporterUid: "a" }), "fitrpg report");
assert(!isFitRpgPlayerReport({ workoutId: "w", reporterUid: "a" }), "workout report is not fitrpg");
assert(moderationAfterReport(2).hideProfile, "third report hides profile");
assert(!moderationAfterReport(0).hideProfile, "first report stays visible");

console.log("p0Guards.test.ts: OK");
