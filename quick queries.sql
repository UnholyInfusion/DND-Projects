-- SQLite
CREATE TABLE IF NOT EXISTS categories (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS monsters (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    category_id INTEGER NOT NULL,
    challenge_rating REAL NOT NULL
        CHECK (challenge_rating BETWEEN 0 AND 40),
    eco_role TEXT,
    tpk_role TEXT,
    tmkwtd_archetype TEXT,
    harvest_skill TEXT,
    -- Set to 1 when the corresponding tag was explicitly provided on insert.
    eco_role_manual INTEGER NOT NULL DEFAULT 0 CHECK (eco_role_manual IN (0, 1)),
    tpk_role_manual INTEGER NOT NULL DEFAULT 0 CHECK (tpk_role_manual IN (0, 1)),
    tmkwtd_archetype_manual INTEGER NOT NULL DEFAULT 0 CHECK (tmkwtd_archetype_manual IN (0, 1)),
    harvest_skill_manual INTEGER NOT NULL DEFAULT 0 CHECK (harvest_skill_manual IN (0, 1)),
    FOREIGN KEY (category_id) REFERENCES categories(id)
);

CREATE TABLE IF NOT EXISTS sources (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS monster_sources (
    monster_id INTEGER NOT NULL,
    source_id INTEGER NOT NULL,
    PRIMARY KEY (monster_id, source_id),
    FOREIGN KEY (monster_id) REFERENCES monsters(id),
    FOREIGN KEY (source_id) REFERENCES sources(id)
);

CREATE TABLE IF NOT EXISTS nations (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS monster_nations (
    monster_id INTEGER NOT NULL,
    nation_id INTEGER NOT NULL,
    PRIMARY KEY (monster_id, nation_id),
    FOREIGN KEY (monster_id) REFERENCES monsters(id),
    FOREIGN KEY (nation_id) REFERENCES nations(id)
);

CREATE TABLE IF NOT EXISTS biomes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS monster_biomes (
    monster_id INTEGER NOT NULL,
    biome_id INTEGER NOT NULL,
    PRIMARY KEY (monster_id, biome_id),
    FOREIGN KEY (monster_id) REFERENCES monsters(id),
    FOREIGN KEY (biome_id) REFERENCES biomes(id)
);

CREATE TABLE IF NOT EXISTS tags (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS monster_tags (
    monster_id INTEGER NOT NULL,
    tag_id INTEGER NOT NULL,
    PRIMARY KEY (monster_id, tag_id),
    FOREIGN KEY (monster_id) REFERENCES monsters(id),
    FOREIGN KEY (tag_id) REFERENCES tags(id)
);

CREATE TABLE IF NOT EXISTS stat_blocks (
    monster_id INTEGER PRIMARY KEY,
    size TEXT,
    armor_class INTEGER,
    armor_class_notes TEXT,
    hit_points INTEGER,
    hit_points_formula TEXT,
    strength INTEGER,
    dexterity INTEGER,
    constitution INTEGER,
    intelligence INTEGER,
    wisdom INTEGER,
    charisma INTEGER,
    -- Set these flags from the creature's stat block when known.
    has_legendary INTEGER NOT NULL DEFAULT 0 CHECK (has_legendary IN (0, 1)),
    has_ranged INTEGER NOT NULL DEFAULT 0 CHECK (has_ranged IN (0, 1)),
    has_spells INTEGER NOT NULL DEFAULT 0 CHECK (has_spells IN (0, 1)),
    has_stealth INTEGER NOT NULL DEFAULT 0 CHECK (has_stealth IN (0, 1)),
    alignment TEXT,
    FOREIGN KEY (monster_id) REFERENCES monsters(id)
);

CREATE TABLE IF NOT EXISTS monster_speeds (
    monster_id INTEGER NOT NULL,
    movement_type TEXT NOT NULL,
    feet INTEGER NOT NULL CHECK (feet >= 0),
    PRIMARY KEY (monster_id, movement_type),
    FOREIGN KEY (monster_id) REFERENCES monsters(id)
);

CREATE TABLE IF NOT EXISTS stat_block_entries (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    monster_id INTEGER NOT NULL,
    entry_type TEXT NOT NULL CHECK (entry_type IN (
        'saving_throw', 'skill',
        'damage_vulnerability', 'damage_resistance', 'damage_immunity',
        'condition_immunity', 'sense', 'language',
        'trait', 'action', 'bonus_action', 'reaction',
        'legendary_action', 'lair_action'
    )),
    name TEXT NOT NULL,
    details TEXT,
    sort_order INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (monster_id) REFERENCES monsters(id)
);

CREATE TABLE IF NOT EXISTS monster_images (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    monster_id INTEGER NOT NULL,
    file_path TEXT NOT NULL,
    caption TEXT,
    attribution TEXT,
    license TEXT,
    UNIQUE (monster_id, file_path),
    FOREIGN KEY (monster_id) REFERENCES monsters(id)
);

-- Existing databases do not gain columns from CREATE TABLE IF NOT EXISTS.
-- Before creating the view and triggers below on an existing database, run
-- these ALTER TABLE statements once (omit any column already present):
ALTER TABLE monsters ADD COLUMN eco_role TEXT;
ALTER TABLE monsters ADD COLUMN tpk_role TEXT;
ALTER TABLE monsters ADD COLUMN tmkwtd_archetype TEXT;
ALTER TABLE monsters ADD COLUMN harvest_skill TEXT;
ALTER TABLE monsters ADD COLUMN eco_role_manual INTEGER NOT NULL DEFAULT 0 CHECK (eco_role_manual IN (0, 1));
ALTER TABLE monsters ADD COLUMN tpk_role_manual INTEGER NOT NULL DEFAULT 0 CHECK (tpk_role_manual IN (0, 1));
ALTER TABLE monsters ADD COLUMN tmkwtd_archetype_manual INTEGER NOT NULL DEFAULT 0 CHECK (tmkwtd_archetype_manual IN (0, 1));
ALTER TABLE monsters ADD COLUMN harvest_skill_manual INTEGER NOT NULL DEFAULT 0 CHECK (harvest_skill_manual IN (0, 1));
ALTER TABLE stat_blocks ADD COLUMN has_legendary INTEGER NOT NULL DEFAULT 0 CHECK (has_legendary IN (0, 1));
ALTER TABLE stat_blocks ADD COLUMN has_ranged INTEGER NOT NULL DEFAULT 0 CHECK (has_ranged IN (0, 1));
ALTER TABLE stat_blocks ADD COLUMN has_spells INTEGER NOT NULL DEFAULT 0 CHECK (has_spells IN (0, 1));
ALTER TABLE stat_blocks ADD COLUMN has_stealth INTEGER NOT NULL DEFAULT 0 CHECK (has_stealth IN (0, 1));

-- Classification inputs are taken from the normalized tables above:
-- category names, stat_blocks, and monster_speeds.
CREATE VIEW IF NOT EXISTS monster_auto_tags AS
SELECT
    m.id AS monster_id,
    CASE
        WHEN sb.has_legendary = 1 OR m.challenge_rating >= 10 THEN 'Solo'
        WHEN sb.has_spells = 1
             AND COALESCE(sb.intelligence, 10) >= 14 THEN 'Controller'
        WHEN sb.has_ranged = 1
             AND COALESCE(sb.dexterity, 10) > COALESCE(sb.strength, 10) THEN 'Artillery'
        WHEN (COALESCE((
                 SELECT MAX(speed.feet)
                 FROM monster_speeds AS speed
                 WHERE speed.monster_id = m.id AND LOWER(speed.movement_type) = 'walk'
             ), 30) >= 40
             OR COALESCE((
                 SELECT MAX(speed.feet)
                 FROM monster_speeds AS speed
                 WHERE speed.monster_id = m.id AND LOWER(speed.movement_type) IN ('climb', 'fly')
             ), 0) > 0)
             AND COALESCE(sb.dexterity, 10) >= 14 THEN 'Skirmisher'
        WHEN COALESCE(sb.strength, 10) >= 16 THEN 'Brute'
        ELSE 'Skirmisher'
    END AS tpk_role,
    CASE
        WHEN category.name IN ('Undead', 'Construct') THEN 'Zealot / Relentless Automaton'
        WHEN COALESCE(sb.intelligence, 10) <= 5 THEN 'Mindless / Instinctive Brute'
        WHEN COALESCE(sb.intelligence, 10) >= 14
             AND COALESCE(sb.wisdom, 10) >= 12 THEN 'Master Strategist'
        WHEN (COALESCE((
                 SELECT MAX(speed.feet)
                 FROM monster_speeds AS speed
                 WHERE speed.monster_id = m.id AND LOWER(speed.movement_type) IN ('climb', 'burrow')
             ), 0) > 0
             OR COALESCE(sb.has_stealth, 0) = 1)
             AND COALESCE(sb.wisdom, 10) >= 12 THEN 'Cunning Ambush Predator'
        WHEN COALESCE(sb.intelligence, 10) BETWEEN 10 AND 13 THEN 'Tactical Disciplinarian'
        WHEN COALESCE(sb.strength, 10) > COALESCE(sb.dexterity, 10) THEN 'Shock Trooper'
        ELSE 'Cowardly Sniper / Kiter'
    END AS tmkwtd_archetype,
    CASE
        WHEN m.challenge_rating >= 8 THEN 'Apex Predator'
        WHEN m.challenge_rating BETWEEN 3 AND 7.9 THEN 'Territorial Predator'
        WHEN category.name IN ('Beast', 'Monstrosity', 'Ooze', 'Undead')
             AND m.challenge_rating < 3 THEN 'Scavenger'
        ELSE 'Troop / Minion'
    END AS eco_role,
    CASE category.name
        WHEN 'Aberration' THEN 'Arcana (Assess) / Medicine (Carve)'
        WHEN 'Beast' THEN 'Nature (Assess) / Survival (Carve)'
        WHEN 'Celestial' THEN 'Religion (Assess) / Medicine (Carve)'
        WHEN 'Construct' THEN 'Investigation (Assess) / Tinkers Tools (Carve)'
        WHEN 'Dragon' THEN 'Nature (Assess) / Survival (Carve)'
        WHEN 'Elemental' THEN 'Arcana (Assess) / Survival (Carve)'
        WHEN 'Fey' THEN 'Arcana (Assess) / Nature (Carve)'
        WHEN 'Fiend' THEN 'Religion (Assess) / Medicine (Carve)'
        WHEN 'Giant' THEN 'Medicine (Assess) / Survival (Carve)'
        WHEN 'Humanoid' THEN 'Medicine (Assess) / Survival (Carve)'
        WHEN 'Monstrosity' THEN 'Nature (Assess) / Survival (Carve)'
        WHEN 'Ooze' THEN 'Nature (Assess) / Alchemists Supplies (Carve)'
        WHEN 'Plant' THEN 'Nature (Assess) / Herbalism Kit (Carve)'
        WHEN 'Undead' THEN 'Religion (Assess) / Medicine (Carve)'
        ELSE 'Nature / Survival'
    END AS harvest_skill
FROM monsters AS m
JOIN categories AS category ON category.id = m.category_id
LEFT JOIN stat_blocks AS sb ON sb.monster_id = m.id;

-- Keep explicit values supplied when the monster is first inserted.
CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster
AFTER INSERT ON monsters
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN NEW.eco_role IS NOT NULL THEN NEW.eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        tpk_role = CASE WHEN NEW.tpk_role IS NOT NULL THEN NEW.tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        tmkwtd_archetype = CASE WHEN NEW.tmkwtd_archetype IS NOT NULL THEN NEW.tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        harvest_skill = CASE WHEN NEW.harvest_skill IS NOT NULL THEN NEW.harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        eco_role_manual = (NEW.eco_role IS NOT NULL),
        tpk_role_manual = (NEW.tpk_role IS NOT NULL),
        tmkwtd_archetype_manual = (NEW.tmkwtd_archetype IS NOT NULL),
        harvest_skill_manual = (NEW.harvest_skill IS NOT NULL)
    WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_update
AFTER UPDATE OF category_id, challenge_rating ON monsters
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = NEW.id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = NEW.id) END
    WHERE id = NEW.id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_stat_block
AFTER INSERT ON stat_blocks
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END
    WHERE id = NEW.monster_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_stat_block_update
AFTER UPDATE ON stat_blocks
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END
    WHERE id = NEW.monster_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_stat_block_delete
AFTER DELETE ON stat_blocks
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END
    WHERE id = OLD.monster_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_speed
AFTER INSERT ON monster_speeds
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END
    WHERE id = NEW.monster_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_speed_update
AFTER UPDATE ON monster_speeds
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = NEW.monster_id) END
    WHERE id = NEW.monster_id;
END;

CREATE TRIGGER IF NOT EXISTS trg_auto_tag_monster_speed_delete
AFTER DELETE ON monster_speeds
FOR EACH ROW
BEGIN
    UPDATE monsters
    SET
        eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                        ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END,
        tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                        ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END,
        tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                                ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END,
        harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                             ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = OLD.monster_id) END
    WHERE id = OLD.monster_id;
END;

-- Run this backfill after correcting stat-block flags on existing monsters.
UPDATE monsters
SET
    eco_role = CASE WHEN eco_role_manual = 1 THEN eco_role
                    ELSE (SELECT eco_role FROM monster_auto_tags WHERE monster_id = monsters.id) END,
    tpk_role = CASE WHEN tpk_role_manual = 1 THEN tpk_role
                    ELSE (SELECT tpk_role FROM monster_auto_tags WHERE monster_id = monsters.id) END,
    tmkwtd_archetype = CASE WHEN tmkwtd_archetype_manual = 1 THEN tmkwtd_archetype
                            ELSE (SELECT tmkwtd_archetype FROM monster_auto_tags WHERE monster_id = monsters.id) END,
    harvest_skill = CASE WHEN harvest_skill_manual = 1 THEN harvest_skill
                         ELSE (SELECT harvest_skill FROM monster_auto_tags WHERE monster_id = monsters.id) END
WHERE id IN (SELECT monster_id FROM monster_auto_tags);

--Add Monster
INSERT INTO monsters (name, category_id, challenge_rating) VALUES (
    'Fire Elemental',
    (SELECT id FROM categories WHERE name = 'Elemental'),
    5
);

--Link Monster to nation
INSERT INTO nations (name) VALUES ('Human Union')
ON CONFLICT(name) DO NOTHING;

INSERT INTO monster_nations (monster_id, nation_id)
VALUES (
    (SELECT id FROM monsters
    WHERE name = 'Faerie Dragon Youth'
    ORDER BY id DESC LIMIT 1),
    (SELECT id FROM nations WHERE name = 'Gilded Scales')
)
ON CONFLICT(monster_id, nation_id) DO NOTHING;

--Multiple nation additions
INSERT INTO monster_nations (monster_id, nation_id)
SELECT m.id, n.id   
FROM monsters AS m
JOIN nations AS n ON n.name IN (
    'Aberrant Empire', 'Beast Commune', 'Elder Branch',
    'Human Union', 'Gilded Scales', 'Insectoid Horde'
)
WHERE m.id = (
    SELECT id FROM monsters
    WHERE name = 'Druid'
    ORDER BY id DESC
    LIMIT 1
)
ON CONFLICT(monster_id, nation_id) DO NOTHING;

--Add sources
INSERT INTO sources (title) VALUES ('Monster Manual')
ON CONFLICT(title) DO NOTHING;

--Link Monster to source
INSERT INTO monster_sources (monster_id, source_id)
VALUES (
    (SELECT id FROM monsters
    WHERE name = 'Fire Elemental'
    ORDER BY id DESC LIMIT 1),
    (SELECT id FROM sources WHERE title = 'Monster Manual')
)
ON CONFLICT(monster_id, source_id) DO NOTHING;

--Add biomes
INSERT INTO biomes (name) VALUES ('Underwater')
ON CONFLICT(name) DO NOTHING;

--Link Monster to biomeINSERT INTO monster_biomes (monster_id, biome_id)
INSERT INTO monster_biomes (monster_id, biome_id)
VALUES (
    (SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1), 
    (SELECT id FROM biomes WHERE name = 'Desert')
)
ON CONFLICT(monster_id, biome_id) DO NOTHING;

--Active Biome linker
INSERT INTO monster_biomes (monster_id, biome_id)
SELECT m.id, b.id
FROM monsters AS m
CROSS JOIN biomes AS b
WHERE m.name = 'Empyrean'
  AND b.name = 'Any'
ON CONFLICT(monster_id, biome_id) DO NOTHING;

CREATE TRIGGER IF NOT EXISTS link_any_biome_monsters
AFTER INSERT ON biomes
WHEN NEW.name <> 'Any'
BEGIN
    INSERT OR IGNORE INTO monster_biomes (monster_id, biome_id)
    SELECT mb.monster_id, NEW.id
    FROM monster_biomes AS mb
    JOIN biomes AS marker ON marker.id = mb.biome_id
    WHERE marker.name = 'Any';
END;

--Add Tags
INSERT INTO tags (name) VALUES ('Shapechanger')
ON CONFLICT(name) DO NOTHING;

--Link Monster to tag
INSERT INTO monster_tags (monster_id, tag_id)
SELECT
    (SELECT id FROM monsters
    WHERE name = 'Faerie Dragon Youth'
    ORDER BY id DESC LIMIT 1),
    id
FROM tags
WHERE name IN ('Flyer', 'Spellcaster', 'Stealthy')
ON CONFLICT(monster_id, tag_id) DO NOTHING;

-- Set each flag from the source stat block; omitted flags default to 0.
-- Replace the example flag values below with values from that monster's stat block.
INSERT INTO stat_blocks (
    monster_id, size, armor_class, hit_points,
    strength, dexterity, constitution,
    intelligence, wisdom, charisma,
    has_legendary, has_ranged, has_spells, has_stealth
)
VALUES (
    (SELECT id FROM monsters
    WHERE name = 'Fire Elemental'
    ORDER BY id DESC LIMIT 1),
    'large', 13, 93, 10, 17, 16, 6, 10, 7,
    0, 0, 0, 0
)
ON CONFLICT(monster_id) DO NOTHING;

--Add Movement speeds
INSERT INTO monster_speeds (monster_id, movement_type, feet)
VALUES
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1), 'Walk', 50)
ON CONFLICT(monster_id, movement_type) DO NOTHING;

--Add Traits and Actions
INSERT INTO stat_block_entries (monster_id, entry_type, name, details)
VALUES
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'damage_resistance', 'Bludgeoning', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'damage_resistance', 'Piercing', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'damage_resistance', 'Slashing', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'damage_immunity', 'Fire', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'damage_immunity', 'Poison', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Exhaustion', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Grappled', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Paralyzed', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Petrified', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Poisoned', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Prone', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Restrained', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'condition_immunity', 'Unconscious', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'sense', 'Darkvision', '60 ft.'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'sense', 'Passive Perception', '10'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'language', 'Ignan', NULL),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'trait', 'Fire Aura', 'At the end of each of the elemental''s turns, each creature in a 10-foot Emination originating from the elemental takes 5 (1d10) Fire damage. Creatures and flammable objects in the Emanation start burning.'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'trait', 'Fire Form', 'The elemental can move through a space as narrow as 1 inch without expending extra movement to do so, and it can enter a creature''s space and stop there. The first time it enters a creature''s space on a turn, that creature takes 5 (1d10), Fire damage.'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'trait', 'Illumination', 'The elemental sheds Bright Light in a 30-foot radius and Dim Light for an additional 30 feet.'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'trait', 'Water Susceptibility', 'The elemental takes 3 (1d6) Cold damage for every 5 feet the elemental moves in water or for every gallon of water splashed on it.'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'action', 'Multiattack', 'The elemental makes two Burn attacks.'),
    ((SELECT id FROM monsters WHERE name = 'Fire Elemental' ORDER BY id DESC LIMIT 1),
    'action', 'Burn', 'Melee Attack Roll: +6, reach 5 ft. Hit: 10 (2d6 + 3) Fire damage. If the target is a creature or a flammable object, it starts burning.');

--Add Images and References
INSERT INTO monster_images (monster_id, file_path, caption, attribution, license)
VALUES (
    (SELECT id FROM monsters WHERE name = '' ORDER BY id DESC LIMIT 1),
    'images\aarakocra-aeromancer.png',
    'Example caption',
    'Add creator attribution',
    'Add license or permission details'
)
ON CONFLICT(monster_id, file_path) DO NOTHING

--Stat Block updates
SELECT e.id, m.name AS creature, e.name AS ACTION, e.details
FROM stat_block_entries AS e
JOIN monsters AS m ON m.id = e.monster_id
WHERE m.name = 'Aarakocra Aeromancer'
    AND e.entry_type = 'action'
    AND e.name = 'Multiattack';

UPDATE stat_block_entries
SET details = 'Melee Attack Roll: +14, reach 30 ft. Hit: 18 (3d6 + 8) Force damage plus 17 (5d6) Fire damage. If the target is a Huge or smaller creature, the balor pulls the target up to 25 feet straight toward itself, and the target has the Prone condition.'
WHERE id = 310
    AND entry_type = 'action';

UPDATE stat_blocks
SET size = 'huge'
WHERE monster_id = (
    SELECT id
    FROM monsters
    WHERE name = 'Behir'
    ORDER BY id DESC
    LIMIT 1
);

BEGIN;

DELETE FROM monster_speeds
WHERE monster_id = (
    SELECT id FROM monsters
    WHERE name = 'Young Black Dragon'
    ORDER BY id DESC
    LIMIT 1
)
AND movement_type IN ('walk', 'fly', 'swim', 'Walk', 'Fly', 'Swim');

INSERT INTO monster_speeds (monster_id, movement_type, feet)
VALUES
    ((SELECT id FROM monsters WHERE name = 'Young Black Dragon' ORDER BY id DESC LIMIT 1), 'Walk', 40),
    ((SELECT id FROM monsters WHERE name = 'Young Black Dragon' ORDER BY id DESC LIMIT 1), 'Fly', 80),
    ((SELECT id FROM monsters WHERE name = 'Young Black Dragon' ORDER BY id DESC LIMIT 1), 'Swim', 40);

COMMIT;

--Link Table updates
UPDATE monster_nations
SET nation_id = (SELECT id FROM nations WHERE name = 'Gilded Scales')
WHERE monster_id = (SELECT id FROM monsters WHERE name = 'Animated Armor')
    AND nation_id = (SELECT id FROM nations WHERE name = 'Human Union');

--CR update
UPDATE monsters
SET challenge_Rating = 2
WHERE name = 'Ankheg';

--Delete Monster
BEGIN;

DELETE FROM stat_block_entries
WHERE monster_id = (SELECT MAX(id) FROM monsters WHERE name = 'Arch-Hag');

DELETE FROM monsters
WHERE id = (SELECT MAX(id) FROM monsters WHERE name = 'Arch-Hag');

COMMIT;

--Delete Orphaned Entries
BEGIN;

DELETE FROM stat_block_entries WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = stat_block_entries.monster_id);
DELETE FROM stat_blocks        WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = stat_blocks.monster_id);
DELETE FROM monster_speeds     WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = monster_speeds.monster_id);
DELETE FROM monster_images     WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = monster_images.monster_id);
DELETE FROM monster_sources    WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = monster_sources.monster_id);
DELETE FROM monster_nations    WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = monster_nations.monster_id);
DELETE FROM monster_biomes     WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = monster_biomes.monster_id);
DELETE FROM monster_tags       WHERE NOT EXISTS (SELECT 1 FROM monsters WHERE monsters.id = monster_tags.monster_id);

COMMIT;

--Tag Update
BEGIN;

INSERT INTO monster_tags (monster_id, tag_id)
SELECT mt.monster_id, target.id
FROM monster_tags AS mt
JOIN tags AS old ON old.id = mt.tag_id
JOIN tags AS target ON target.name = 'Spellcaster'
WHERE old.name = 'spellcaster'
ON CONFLICT(monster_id, tag_id) DO NOTHING;

DELETE FROM monster_tags
WHERE tag_id = (SELECT id FROM tags WHERE name = 'spellcaster');

DELETE FROM tags
WHERE name = 'spellcaster';

COMMIT;