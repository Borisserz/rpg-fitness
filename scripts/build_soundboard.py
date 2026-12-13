#!/usr/bin/env python3
"""
Generate a self-contained dark-fantasy HTML soundboard (scripts/soundboard.html)
referencing all 67 mastered .m4a assets in rpg-tracker/rpg-tracker/Resources/Audio/.
"""

from __future__ import annotations

import html
import json
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = REPO_ROOT / "rpg-tracker" / "rpg-tracker" / "Resources" / "Audio"
RAW_AI_DIR = REPO_ROOT / "assets" / "audio_raw"
OUT_HTML = REPO_ROOT / "scripts" / "soundboard.html"
RAW_EXTS = (".wav", ".mp3", ".m4a", ".flac")

SECTIONS: list[tuple[str, str, list[tuple[str, str]]]] = [
    (
        "Boss Voices (6 Archetypes x 4 Cues)",
        "bosses",
        [
            ("boss_dragon_intro", "Dragon · Intro Roar"),
            ("boss_dragon_telegraph", "Dragon · Telegraph Snarl"),
            ("boss_dragon_enrage", "Dragon · Enrage (<40% HP)"),
            ("boss_dragon_death", "Dragon · Death"),
            ("boss_colossus_intro", "Colossus · Intro Rumble"),
            ("boss_colossus_telegraph", "Colossus · Telegraph Slam"),
            ("boss_colossus_enrage", "Colossus · Enrage (<40% HP)"),
            ("boss_colossus_death", "Colossus · Death Shatter"),
            ("boss_brute_intro", "Brute · Intro Bellow"),
            ("boss_brute_telegraph", "Brute · Telegraph Grunt"),
            ("boss_brute_enrage", "Brute · Enrage (<40% HP)"),
            ("boss_brute_death", "Brute · Death Collapse"),
            ("boss_vampire_undead_intro", "Vampire/Undead · Intro Shriek"),
            ("boss_vampire_undead_telegraph", "Vampire/Undead · Telegraph Hiss"),
            ("boss_vampire_undead_enrage", "Vampire/Undead · Enrage (<40% HP)"),
            ("boss_vampire_undead_death", "Vampire/Undead · Death Dissolve"),
            ("boss_abyssal_void_intro", "Abyssal Void · Intro Tear"),
            ("boss_abyssal_void_telegraph", "Abyssal Void · Telegraph Pulse"),
            ("boss_abyssal_void_enrage", "Abyssal Void · Enrage (<40% HP)"),
            ("boss_abyssal_void_death", "Abyssal Void · Death Implode"),
            ("boss_leviathan_intro", "Leviathan · Intro Roar"),
            ("boss_leviathan_telegraph", "Leviathan · Telegraph Growl"),
            ("boss_leviathan_enrage", "Leviathan · Enrage (<40% HP)"),
            ("boss_leviathan_death", "Leviathan · Death Fade"),
        ],
    ),
    (
        "Loot Chest Choreography",
        "chest",
        [
            ("chest_drop_slam", "1. Drop Slam"),
            ("chest_tap_crack", "2. Tap 1 Crack"),
            ("chest_charge_riser", "3. Tap 2 Charge Riser"),
            ("chest_burst_open", "4. Explosive Lid Burst"),
            ("chest_card_spin", "5. 3D Mystery Card Spin"),
            ("chest_reveal_standard", "6a. Reveal (Common/Rare)"),
            ("chest_reveal_epic", "6b. Reveal (Epic/Legendary/Mythical)"),
            ("cat_presenter_chirp", "7. Awakened Cat Chirp"),
        ],
    ),
    (
        "Combat, Heal & Match Flow",
        "combat",
        [
            ("combat_heal_chime", "Heal Chime (3v3 / Paladin)"),
            ("combat_crit_layer", "Crit Sub-Impact Layer"),
            ("combat_weakness_crack", "Boss Weakness Armor Crack"),
            ("combat_combo_up", "Combo Tier Up"),
            ("combat_player_hit", "Incoming Player Hit"),
            ("combat_low_hp_pulse", "Low HP Heartbeat (<25%)"),
            ("countdown_tick", "Countdown Tick (3 · 2 · 1)"),
            ("countdown_fight", "FIGHT! Taiko + Horn"),
            ("dungeon_wave_gong", "Dungeon Wave Gong"),
            ("combat_defeat_toll", "Defeat Bell"),
        ],
    ),
    (
        "Hero, Launch & Classes",
        "hero",
        [
            ("app_launch_stinger", "App Launch / Enter Tavern"),
            ("victory_fanfare", "Victory Fanfare"),
            ("level_up_fanfare", "Level Up Fanfare"),
            ("duel_challenge_horn", "Duel / 3v3 Invite War Horn"),
            ("class_select_archer", "Class · Archer"),
            ("class_select_mage", "Class · Mage"),
            ("class_select_swordsman", "Class · Swordsman"),
            ("class_select_healer", "Class · Healer"),
        ],
    ),
    (
        "UI, Progression & Camera",
        "ui",
        [
            ("ui_tap", "UI Tactile Tap (Soft)"),
            ("camera_target_lock", "Camera Body Lock-On"),
            ("ui_error_soft", "Soft Error / Warning"),
            ("ui_constellation_star", "Constellation Star Awaken"),
            ("ui_shop_coins", "Armory Shop Purchase Coins"),
            ("ui_equip_clank", "Equip Gear Clank"),
            ("ui_quest_claim", "Quest / Health Reward Claim"),
        ],
    ),
    (
        "5 Tab Companions",
        "companions",
        [
            ("companion_arcane_guide", "Tavern · Arcane Guide"),
            ("companion_forest_sage", "Training · Forest Sage"),
            ("companion_ignis", "Arena · Ignis"),
            ("companion_guild_herald", "Clan · Guild Herald"),
            ("companion_frost_slime", "World Boss · Frost Slime"),
        ],
    ),
    (
        "5 Living Screen Ambiences (Loopable)",
        "ambience",
        [
            ("amb_tavern", "Tavern Hearth & Wood"),
            ("amb_training_ruins", "Training Ruins Wind"),
            ("amb_arena", "Colosseum Night Arena"),
            ("amb_clan_hall", "Royal Clan Hall"),
            ("amb_mountain", "World Boss Storm Peak"),
        ],
    ),
]


def detect_source_tag(cue_id: str) -> str:
    if any((RAW_AI_DIR / f"{cue_id}{ext}").exists() for ext in RAW_EXTS):
        return "AI"
    if cue_id.startswith("boss_") and cue_id.endswith("_enrage"):
        intro_id = cue_id[: -len("_enrage")] + "_intro"
        if any((RAW_AI_DIR / f"{intro_id}{ext}").exists() for ext in RAW_EXTS):
            return "AI-DRV"
    return "DSP"


def main() -> int:
    missing: list[str] = []
    sections_html: list[str] = []
    ai_highlights: list[str] = []
    total_count = 0

    for section_title, section_key, items in SECTIONS:
        cards: list[str] = []
        is_ambience = section_key == "ambience"
        for cue_id, label in items:
            m4a = AUDIO_DIR / f"{cue_id}.m4a"
            if not m4a.exists():
                missing.append(cue_id)
                continue
            total_count += 1
            size_kb = m4a.stat().st_size / 1024.0
            tag = detect_source_tag(cue_id)
            if tag == "AI" and not is_ambience:
                ai_highlights.append(cue_id)
            tag_class = "badge-ai" if tag == "AI" else ("badge-drv" if tag == "AI-DRV" else "badge-dsp")
            rel_src = f"../rpg-tracker/rpg-tracker/Resources/Audio/{cue_id}.m4a"
            cards.append(
                f"""
                <div class="card" data-cue="{html.escape(cue_id)}" data-loop="{str(is_ambience).lower()}">
                  <div class="card-top">
                    <span class="badge {tag_class}">{tag}</span>
                    <span class="size">{size_kb:.1f} KB</span>
                  </div>
                  <div class="label">{html.escape(label)}</div>
                  <div class="cue-id">{html.escape(cue_id)}.m4a</div>
                  <div class="actions">
                    <button class="btn-play" onclick="playCue('{html.escape(cue_id)}', {str(is_ambience).lower()})">▶ Play</button>
                    <button class="btn-stop" onclick="stopCue('{html.escape(cue_id)}')">■</button>
                  </div>
                  <audio id="audio-{html.escape(cue_id)}" preload="none" src="{html.escape(rel_src)}" {"loop" if is_ambience else ""}></audio>
                </div>
                """
            )

        extra_btn = ""
        if section_key == "chest":
            extra_btn = '<button class="btn-gold" onclick="playChestSequence()">▶ Play Full Chest Choreography</button>'

        sections_html.append(
            f"""
            <section class="section">
              <div class="section-head">
                <h2>{html.escape(section_title)}</h2>
                {extra_btn}
              </div>
              <div class="grid">{''.join(cards)}</div>
            </section>
            """
        )

    if missing:
        raise FileNotFoundError(f"Missing .m4a files: {missing}")

    doc = f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>FitRPG Cinematic Soundboard ({total_count} SFX)</title>
  <style>
    :root {{
      --bg: #080b11;
      --card: #121826;
      --border: #263147;
      --gold: #e6b84f;
      --gold-bright: #fff0b5;
      --moss: #6bae52;
      --crimson: #ef4444;
      --cyan: #38bdf8;
      --text: #f3f4f6;
      --muted: #94a3b8;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      padding: 24px;
      background: radial-gradient(circle at top, #171226 0%, var(--bg) 55%);
      color: var(--text);
      font-family: ui-sans-serif, -apple-system, BlinkMacSystemFont, "SF Pro Rounded", sans-serif;
    }}
    header {{
      max-width: 1200px;
      margin: 0 auto 24px auto;
      padding: 20px 24px;
      background: rgba(18, 24, 38, 0.9);
      border: 1px solid rgba(230, 184, 79, 0.35);
      border-radius: 18px;
      display: flex;
      flex-wrap: wrap;
      gap: 16px;
      align-items: center;
      justify-content: space-between;
    }}
    h1 {{
      margin: 0 0 4px 0;
      font-size: 22px;
      letter-spacing: 0.04em;
      color: var(--gold-bright);
    }}
    .sub {{
      color: var(--muted);
      font-size: 13px;
    }}
    .controls {{
      display: flex;
      flex-wrap: wrap;
      gap: 12px;
      align-items: center;
    }}
    button {{
      cursor: pointer;
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 8px 14px;
      font-weight: 700;
      font-size: 12px;
      color: var(--text);
      background: #1b2436;
      transition: transform 0.08s ease, border-color 0.15s ease;
    }}
    button:active {{ transform: scale(0.96); }}
    .btn-gold {{
      background: linear-gradient(135deg, #b88424, #e6b84f);
      color: #0b0e14;
      border-color: var(--gold-bright);
    }}
    .btn-danger {{
      background: rgba(239, 68, 68, 0.18);
      border-color: rgba(239, 68, 68, 0.45);
      color: #fecaca;
    }}
    .section {{
      max-width: 1200px;
      margin: 0 auto 28px auto;
    }}
    .section-head {{
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      margin-bottom: 12px;
    }}
    h2 {{
      margin: 0;
      font-size: 15px;
      font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
      letter-spacing: 0.08em;
      text-transform: uppercase;
      color: var(--gold);
    }}
    .grid {{
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
      gap: 12px;
    }}
    .card {{
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 14px;
      padding: 12px;
      display: flex;
      flex-direction: column;
      gap: 6px;
      transition: border-color 0.15s ease, box-shadow 0.15s ease;
    }}
    .card.playing {{
      border-color: var(--gold-bright);
      box-shadow: 0 0 18px rgba(230, 184, 79, 0.28);
    }}
    .card-top {{
      display: flex;
      justify-content: space-between;
      align-items: center;
      font-family: ui-monospace, Menlo, monospace;
      font-size: 10px;
    }}
    .badge {{
      padding: 2px 7px;
      border-radius: 999px;
      font-weight: 800;
    }}
    .badge-ai {{ background: rgba(230, 184, 79, 0.2); color: var(--gold-bright); border: 1px solid rgba(230, 184, 79, 0.5); }}
    .badge-drv {{ background: rgba(239, 68, 68, 0.2); color: #fca5a5; border: 1px solid rgba(239, 68, 68, 0.45); }}
    .badge-dsp {{ background: rgba(56, 189, 248, 0.16); color: var(--cyan); border: 1px solid rgba(56, 189, 248, 0.4); }}
    .size {{ color: var(--muted); }}
    .label {{ font-weight: 700; font-size: 13px; line-height: 1.25; }}
    .cue-id {{ font-family: ui-monospace, Menlo, monospace; font-size: 10px; color: var(--muted); overflow: hidden; text-overflow: ellipsis; }}
    .actions {{ display: flex; gap: 6px; margin-top: 4px; }}
    .btn-play {{ flex: 1; }}
    .btn-stop {{ width: 38px; }}
    .vol-wrap {{
      display: flex;
      align-items: center;
      gap: 8px;
      font-size: 12px;
      font-family: ui-monospace, Menlo, monospace;
      color: var(--muted);
    }}
    input[type="range"] {{ accent-color: var(--gold); }}
    #nowPlaying {{
      font-family: ui-monospace, Menlo, monospace;
      font-size: 12px;
      color: var(--moss);
    }}
  </style>
</head>
<body>
  <header>
    <div>
      <h1>FitRPG Cinematic Audio Soundboard</h1>
      <div class="sub">{total_count} mastered AAC (.m4a) cues · ElevenLabs AI + Derived Enrage + DSP</div>
      <div id="nowPlaying">Ready — click any sound or run a showcase.</div>
    </div>
    <div class="controls">
      <div class="vol-wrap">
        <span>VOL</span>
        <input id="masterVol" type="range" min="0" max="1" step="0.01" value="0.85" oninput="updateVolumes()" />
        <span id="volPct">85%</span>
      </div>
      <button class="btn-gold" onclick="playAIHighlights()">▶ Play AI Highlights</button>
      <button class="btn-danger" onclick="stopAll()">■ Stop All</button>
    </div>
  </header>

  {''.join(sections_html)}

  <script>
    const AI_HIGHLIGHTS = {json.dumps(ai_highlights)};
    let sequenceTimers = [];
    let highlightAbort = false;

    function masterGain() {{
      const v = parseFloat(document.getElementById('masterVol').value);
      return v * v;
    }}

    function updateVolumes() {{
      const raw = parseFloat(document.getElementById('masterVol').value);
      document.getElementById('volPct').textContent = Math.round(raw * 100) + '%';
      const g = masterGain();
      document.querySelectorAll('audio').forEach(a => {{ a.volume = g; }});
    }}

    function cardFor(cueId) {{
      return document.querySelector(`.card[data-cue="${{cueId}}"]`);
    }}

    function playCue(cueId, isLoop) {{
      const el = document.getElementById('audio-' + cueId);
      if (!el) return;
      if (window.location.protocol.startsWith('http')) {{
        const wavUrl = '/preview/' + cueId + '.wav';
        if (!el.getAttribute('src') || !el.getAttribute('src').startsWith('/preview/')) {{
          el.src = wavUrl;
        }}
      }}
      el.loop = !!isLoop;
      el.volume = masterGain();
      el.currentTime = 0;
      const card = cardFor(cueId);
      if (card) card.classList.add('playing');
      document.getElementById('nowPlaying').textContent = 'Playing: ' + cueId;
      el.onerror = () => {{
        if (card) card.classList.remove('playing');
        const code = el.error ? el.error.code : 'unknown';
        document.getElementById('nowPlaying').textContent = 'Audio error (' + cueId + ', code ' + code + ')';
      }};
      el.onended = () => {{ if (card && !el.loop) card.classList.remove('playing'); }};
      el.play().catch(err => {{
        if (card) card.classList.remove('playing');
        document.getElementById('nowPlaying').textContent = 'Blocked or error: ' + err;
      }});
    }}

    function stopCue(cueId) {{
      const el = document.getElementById('audio-' + cueId);
      if (!el) return;
      el.pause();
      el.currentTime = 0;
      const card = cardFor(cueId);
      if (card) card.classList.remove('playing');
    }}

    function stopAll() {{
      highlightAbort = true;
      sequenceTimers.forEach(t => clearTimeout(t));
      sequenceTimers = [];
      document.querySelectorAll('audio').forEach(a => {{
        a.pause();
        a.currentTime = 0;
      }});
      document.querySelectorAll('.card.playing').forEach(c => c.classList.remove('playing'));
      document.getElementById('nowPlaying').textContent = 'Stopped.';
    }}

    function playChestSequence() {{
      stopAll();
      const cues = [
        [0, 'chest_drop_slam'],
        [1050, 'chest_tap_crack'],
        [1950, 'chest_charge_riser'],
        [2350, 'chest_burst_open'],
        [2780, 'chest_card_spin'],
        [3500, 'chest_reveal_epic'],
        [4350, 'cat_presenter_chirp']
      ];
      cues.forEach(([ms, id]) => {{
        sequenceTimers.push(setTimeout(() => playCue(id, false), ms));
      }});
    }}

    async function playAIHighlights() {{
      stopAll();
      highlightAbort = false;
      for (const cueId of AI_HIGHLIGHTS) {{
        if (highlightAbort) break;
        await new Promise(resolve => {{
          const el = document.getElementById('audio-' + cueId);
          if (!el) return resolve();
          el.onended = () => {{
            const card = cardFor(cueId);
            if (card) card.classList.remove('playing');
            setTimeout(resolve, 260);
          }};
          playCue(cueId, false);
        }});
      }}
    }}

    updateVolumes();
  </script>
</body>
</html>
"""
    OUT_HTML.write_text(doc, encoding="utf-8")
    print(f"Generated {OUT_HTML.relative_to(REPO_ROOT)} with {total_count} cues ({len(ai_highlights)} AI one-shot highlights).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
