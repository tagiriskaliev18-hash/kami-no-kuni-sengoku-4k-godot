using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public sealed class AgeInfo
    {
        public int Age;
        public string Name = "";
        public string NameEn = "";
        public string Kanji = "";
        public string Roman = "";
        public string Subtitle = "";
    }

    public sealed class TeamColorInfo
    {
        public int Team;
        public string Label = "";
        public string Primary = "";
        public string Secondary = "";
        public uint Hex;
        public uint EmissiveHex;
    }

    public sealed class BrushPowerDef
    {
        public BrushPowerId Id;
        public string Name = "";
        public string NameEn = "";
        public string Kanji = "";
        public string Description = "";
        public string DescriptionEn = "";
        public float SpiritCost;
        public float Cooldown;
        public float Radius;
        public string Hotkey = "";
        public string IconPath = "";
        public string Color = "";
    }

    public sealed class CivModifiers
    {
        public float ArcherRangeKamakuraBonus;
        public float ArcherRangeSengokuBonus;
        public float TcWoodCostMultiplier = 1f;
        public float GatherWood = 1f;
        public float GatherFood = 1f;
        public float GatherGold = 1f;
        public float GatherStone = 1f;
        public float AshigaruCostMultiplier = 1f;
        public float GunpowderAttackMultiplier = 1f;
        public float CavalryHpMultiplier = 1f;
        public float CavalrySpeedMultiplier = 1f;
        public float FarmCostMultiplier = 1f;
        public float ForageGatherMultiplier = 1f;
        public float[] BuildingHpByAge = { 1f, 1f, 1f, 1f };
        public float SpiritGenMultiplier = 1f;
        public float InfantrySpeedMultiplier = 1f;
        public float ShinobiCostMultiplier = 1f;
        public float KillGoldBounty;
        public float KillSpiritBonus;
        public float SamuraiMonkHpMultiplier = 1f;
        public float SamuraiMonkRegen;
        public float ShrineDojoCostMultiplier = 1f;
        public float BrushCostMultiplier = 1f;

        public float GetGatherRate(ResourceKind k) => k switch
        {
            ResourceKind.Wood => GatherWood,
            ResourceKind.Food => GatherFood,
            ResourceKind.Gold => GatherGold,
            ResourceKind.Stone => GatherStone,
            _ => 1f,
        };
    }

    public sealed class CivDef
    {
        public CivId Id;
        public string Name = "";
        public string NameEn = "";
        public string Kanji = "";
        public string Subtitle = "";
        public string Description = "";
        public string DescriptionEn = "";
        public string AccentColor = "";
        public string BannerIcon = "";
        public UnitKind UniqueUnit;
        public string[] Bonuses = Array.Empty<string>();
        public string UniqueStrength = "";
        public CivModifiers Modifiers = new CivModifiers();
    }

    public sealed class UnitStats
    {
        public UnitKind Kind;
        public string Name = "";
        public string NameEn = "";
        public string Description = "";
        public string DescriptionEn = "";
        public CivId? CivOnly;
        public bool IsAltarHero;
        public int MaxCount; // 0 = unlimited
        public HeroPrimaryAttr HeroPrimaryAttr = HeroPrimaryAttr.None;
        public float Hp;
        public float Attack;
        public DamageType DamageType;
        public readonly float[] BonusVs = new float[11]; // indexed by (int)BonusTarget
        public ArmorClass ArmorClasses;
        public float MeleeArmor;
        public float PierceArmor;
        public float Range;
        public float MinRange;
        public float AttackRate;
        public float HitTiming = 0.42f;
        public int BurstCount = 1;
        public float MoveSpeed;
        public float Los;
        public Resources Cost;
        public float TrainTime;
        public int AgeReq = 1;
        public BuildingKind TrainedAt;
        public BuildingKind[] AlsoTrainedAt = Array.Empty<BuildingKind>();
        public int PopCost;
        public string ModelName = "";
        public string IconPath = "";
        public float Scale = 1f;
        public float Radius = 0.5f;
        public ProjectileKind ProjectileKind = ProjectileKind.None;
        public float ProjectileSpeed;
        public float SplashRadius;
        public float RegenPerSec;
        public float HealRadius;
        public float HealRate;
        public float AuraRadius;
        public bool CanGather;
        public bool CanBuild;
        public float CarryCapacity;

        public bool HasClass(ArmorClass cls) => (ArmorClasses & cls) != 0;
        public UnitStats WithBonus(BonusTarget t, float val)
        {
            BonusVs[(int)t] = val;
            return this;
        }
    }

    public sealed class BuildingStats
    {
        public BuildingKind Kind;
        public string Name = "";
        public string NameEn = "";
        public string Description = "";
        public string DescriptionEn = "";
        public float Hp;
        public float MeleeArmor;
        public float PierceArmor;
        public float FootprintRadius;
        public int GridW;
        public int GridH;
        public Resources Cost;
        public float BuildTime;
        public int AgeReq = 1;
        public float RequiredOniKarma;
        public int PopProvide;
        public float Attack;
        public float Range;
        public float MinRange;
        public float AttackRate;
        public int ArrowCount;
        public int GarrisonCap;
        public ResourceKind[] DropoffKinds = Array.Empty<ResourceKind>();
        public UnitKind[] TrainableUnits = Array.Empty<UnitKind>();
        public TechId[] ResearchableTechs = Array.Empty<TechId>();
        public string ModelKey = "";
        public string ModelName = "";
        public string IconPath = "";
        public float DecalRadius;
        public float Los;
        public bool IsWall;
        public bool IsFarm;
        public float FarmFoodAmount;
        public float SpiritRate;
        public float HealRadius;
        public float HealRate;

        public bool AcceptsDropoff(ResourceKind kind)
        {
            for (int i = 0; i < DropoffKinds.Length; i++)
                if (DropoffKinds[i] == kind) return true;
            return false;
        }
    }

    public sealed class AgeTechDef
    {
        public AgeTechId Id;
        public int TargetAge;
        public int ReqAge;
        public int MinPopulation;
        public string Name = "";
        public string NameEn = "";
        public string Kanji = "";
        public string Description = "";
        public string DescriptionEn = "";
        public Resources Cost;
        public float ResearchTime;
        public BuildingKind ResearchedAt = BuildingKind.TownCenter;
        public string IconPath = "";
    }

    public sealed class TechEffects
    {
        public float VillagerHpBonus;
        public float VillagerMeleeArmorBonus;
        public float VillagerPierceArmorBonus;
        public float VillagerMoveMultiplier = 1f;
        public float VillagerCarryBonus;
        public float AllGatherMultiplier = 1f;
        public float WoodGatherMultiplier = 1f;
        public float FoodGatherMultiplier = 1f;
        public float FarmGatherMultiplier = 1f;
        public float FarmFoodBonus;
        public float GoldGatherMultiplier = 1f;
        public float StoneGatherMultiplier = 1f;
        public float WoodBuildingDiscount;
        public int HousePopBonus;
        public float HouseHpMultiplier = 1f;
        public float HouseMeleeArmorBonus;
        public float HousePierceArmorBonus;
        public float TrainSpeedMultiplier = 1f;
        public int TcExtraArrows;
        public float BuildingLosBonus;
        public float MeleeAttackBonus;
        public float InfantryHpBonus;
        public float AshigaruHpBonus;
        public float AshigaruAttackBonus;
        public float SamuraiHpBonus;
        public float SoheiHpBonus;
        public float SoheiAttackBonus;
        public float DaimyoHpBonus;
        public float InfCavMeleeArmorBonus;
        public float InfCavPierceArmorBonus;
        public float AllCombatMeleeArmorBonus;
        public float AllCombatPierceArmorBonus;
        public float AllCombatMoveMultiplier = 1f;
        public float RangedAttackBonus;
        public float RangedRangeBonus;
        public float RangedBuildingBonus;
        public float BuildingHpMultiplier = 1f;
        public float BuildingMeleeArmorBonus;
        public float BuildingPierceArmorBonus;
        public float WallHpMultiplier = 1f;
        public float WallMeleeArmorBonus;
        public float WallPierceArmorBonus;
        public float TowerHpMultiplier = 1f;
        public float TowerRangeBonus;
        public float TowerAttackBonus;
        public int TowerExtraArrows;
        public float MarketRateBonus;
        public float MarketCommissionReduction;
        public float MarketGoldPerSec;
        public float BushidoAttackBonus;
        public float BushidoMoveMultiplier = 1f;
        public float CavalryHpBonus;
        public float CavalryAttackBonus;
        public float CavalryMeleeArmorBonus;
        public float CavalryPierceArmorBonus;
        public float CavalryMoveMultiplier = 1f;
        public float GunpowderAttackBonus;
        public float GunpowderRangeBonus;
        public float SiegeAttackBonus;
        public float SiegeRangeBonus;
        public float SiegeMoveMultiplier = 1f;
        public float SpiritGenMultiplier = 1f;
        public float ShrineHealMultiplier = 1f;
        public float ShinobiAttackBonus;
        public float ShinobiRangeBonus;
        public float ShinobiMoveMultiplier = 1f;
        public bool RemoveBuildingMinRange;
        public int CastleExtraArrows;
        public float HeroHpBonus;
        public float HeroMeleeArmorBonus;
        public float HeroPierceArmorBonus;
        public float HeroAttackMultiplier = 1f;
        public float HeroCooldownMultiplier = 1f;
        public float HeroMoveMultiplier = 1f;
        public float HeroRegenBonus;
    }

    public sealed class TechDef
    {
        public TechId Id;
        public string Name = "";
        public string NameEn = "";
        public string Description = "";
        public string DescriptionEn = "";
        public Resources Cost;
        public float ResearchTime;
        public int AgeReq = 1;
        public BuildingKind ResearchedAt;
        public TechId? Prereq;
        public string IconPath = "";
        public TechEffects Effects = new TechEffects();
    }

    public sealed class HeroSkillMeta
    {
        public int Slot;
        public string Hotkey = "";
        public string Name = "";
        public string NameEn = "";
        public string Kanji = "";
        public string ShortLabel = "";
        public string IconPath = "";
        public float ManaCost;
        public float Cooldown;
        public bool IsUltimate;
        public string Desc = "";
        public string DescEn = "";
    }

    public static class GameData
    {
        public static readonly AgeInfo[] Ages = new AgeInfo[5]; // 1..4
        public static readonly TeamColorInfo[] TeamColors = new TeamColorInfo[TeamConstants.TotalTeams];
        public static readonly BrushPowerDef[] BrushPowers = new BrushPowerDef[4];
        public static readonly CivDef[] Civs = new CivDef[5];
        public static readonly UnitStats[] Units = new UnitStats[33];
        public static readonly BuildingStats[] Buildings = new BuildingStats[19];
        public static readonly AgeTechDef[] AgeTechs = new AgeTechDef[3];
        public static readonly TechDef[] Techs = new TechDef[58];

        public static readonly HeroSkillMeta[] HeroOnijutsuSkills;
        public static readonly HeroSkillMeta[] HeroDzumamotoSkills;
        public static readonly HeroSkillMeta[] HeroShiroSkills;
        public static readonly HeroSkillMeta[] HeroTanzenSkills;
        public static readonly HeroSkillMeta[] HeroYukihimeSkills;

        static GameData()
        {
            InitAges();
            InitTeamColors();
            InitBrushPowers();
            InitCivs();
            InitUnits();
            InitBuildings();
            InitAgeTechs();
            InitTechs();

            HeroOnijutsuSkills = new[]
            {
                new HeroSkillMeta
                {
                    Slot = 0, Hotkey = "1", Name = "Огненный Разлом", NameEn = "Lava Fissure", Kanji = "裂焔",
                    ShortLabel = "Разлом", IconPath = "icons/skill_lava_fissure.png", ManaCost = 55f, Cooldown = 15f,
                    Desc = "Ударяет булавой по земле и раскалывает почву пылающей трещиной с лавой (12.5м, 5.5с). Лава стремительно сжигает вражеские отряды и поджигает их.",
                    DescEn = "Slams the earth with his kanabo club, splitting the ground with a searing lava fissure (12.5m, 5.5s) that scorches and ignites enemy squads."
                },
                new HeroSkillMeta
                {
                    Slot = 1, Hotkey = "2", Name = "Орда Терракоты", NameEn = "Terracotta Horde", Kanji = "陶軍",
                    ShortLabel = "Терракота", IconPath = "icons/skill_terracotta_horde.png", ManaCost = 80f, Cooldown = 120f,
                    Desc = "Ударяет по земле — из трещин восстают 10 терракотовых статуй. У статуй по очереди вспыхивают золотые глаза, и они оживают в бою (32с, КД 120с, макс. 1 армия на всю карту).",
                    DescEn = "Strikes the ground to raise 10 ancient terracotta statues whose golden eyes awaken in sequence to fight alongside you (32s, CD 120s, max 1 army)."
                },
                new HeroSkillMeta
                {
                    Slot = 2, Hotkey = "3", Name = "Пожирание", NameEn = "Devour", Kanji = "喰魂",
                    ShortLabel = "Пожирание", IconPath = "icons/skill_devour.png", ManaCost = 0f, Cooldown = 22f,
                    Desc = "Без затрат маны (КД 22с): хватает любого вражеского воина (кроме командиров Даймё и Героев) и отправляет его прямо в пасть, восстанавливая здоровье.",
                    DescEn = "No mana cost (CD 22s): grabs any non-Hero, non-Commander enemy warrior and devours them whole, restoring health."
                },
                new HeroSkillMeta
                {
                    Slot = 3, Hotkey = "4", Name = "УЛЬТ: Демонический Легион", NameEn = "Demonic Legion", Kanji = "魔軍",
                    ShortLabel = "Легион", IconPath = "icons/skill_demon_legion.png", ManaCost = 110f, Cooldown = 100f, IsUltimate = true,
                    Desc = "Воскрешает 10 случайных павших юнитов (как вражеских, так и союзных) в виде красных рогатых демонических копий с аурой огня и полным иммунитетом к огню (32с, КД 100с).",
                    DescEn = "Resurrects 10 random fallen warriors (friend or foe) as horned crimson demonic copies with a fiery aura and full fire immunity (32s, CD 100s)."
                },
            };

            HeroDzumamotoSkills = new[]
            {
                new HeroSkillMeta
                {
                    Slot = 0, Hotkey = "1", Name = "Сферы Гармонии", NameEn = "Orbs of Harmony", Kanji = "光球",
                    ShortLabel = "Сферы", IconPath = "icons/skill_solar_orbs.png", ManaCost = 45f, Cooldown = 13f,
                    Desc = "Массово навешивает сияющие золотые сферы регенерации на всех союзников вокруг (14.5м, 10с): мгновенно лечит +22 HP и непрерывно восстанавливает +11 HP/сек.",
                    DescEn = "Bestows radiant golden Harmony Orbs upon all nearby allies (14.5m, 10s): instantly heals +22 HP and regenerates +11 HP/s."
                },
                new HeroSkillMeta
                {
                    Slot = 1, Hotkey = "2", Name = "Солнечная Неуязвимость", NameEn = "Solar Transcendence", Kanji = "天盾",
                    ShortLabel = "Щит 5с", IconPath = "icons/skill_solar_aegis.png", ManaCost = 75f, Cooldown = 26f,
                    Desc = "Окружает Дзумамото сияющим полем Солнца (11.5м), даруя герою и всем союзникам в радиусе ПОЛНУЮ неуязвимость ко всему урону на 5 секунд.",
                    DescEn = "Surrounds Dzumamoto with a radiant solar barrier (11.5m), granting the hero and all nearby allies FULL invulnerability for 5s."
                },
                new HeroSkillMeta
                {
                    Slot = 2, Hotkey = "3", Name = "Проклятие Затмения", NameEn = "Eclipse Curse", Kanji = "日蝕",
                    ShortLabel = "Затмение", IconPath = "icons/skill_eclipse_curse.png", ManaCost = 50f, Cooldown = 15f,
                    Desc = "Проклинает отряды противников в области (9.5м, 8с): враги под мраком затмения наносят на 38% меньше урона и замедляются на 45%.",
                    DescEn = "Curses enemy squads in a 9.5m area for 8s: afflicted foes deal 38% less damage and move 45% slower."
                },
                new HeroSkillMeta
                {
                    Slot = 3, Hotkey = "4", Name = "УЛЬТ: Призыв Солнца", NameEn = "Summon the Sun", Kanji = "天照",
                    ShortLabel = "Солнце", IconPath = "icons/skill_solar_zenith.png", ManaCost = 105f, Cooldown = 120f, IsUltimate = true,
                    Desc = "Над головой Дзумамото рождается Солнце (КД 120с): испепеляет 10 случайных врагов (кроме командиров и героев) и даёт союзникам +40% скорости атаки и +40% урона на 8с!",
                    DescEn = "Conjures a blazing Sun above Dzumamoto (CD 120s): incinerates 10 non-Hero, non-Commander enemies and grants allies +40% attack speed and damage for 8s."
                },
            };

            HeroShiroSkills = new[]
            {
                new HeroSkillMeta
                {
                    Slot = 0, Hotkey = "1", Name = "Небесный Взлёт", NameEn = "Celestial Flight", Kanji = "昇龍",
                    ShortLabel = "Взлёт", IconPath = "icons/skill_dragon_flight.png", ManaCost = 40f, Cooldown = 16f,
                    Desc = "Дракон Кансай взмывает в небо на 6.5с: +42% скорости передвижения и свободный полёт над любыми преградами (реками, скалами, лесами, стенами и зданиями).",
                    DescEn = "Dragon Kansai soars skyward for 6.5s: +42% move speed and unobstructed flight over rivers, cliffs, forests, walls, and buildings."
                },
                new HeroSkillMeta
                {
                    Slot = 1, Hotkey = "2", Name = "Пламя Кансая", NameEn = "Kansai Fireball", Kanji = "龍炎球",
                    ShortLabel = "Файрбол", IconPath = "icons/skill_dragon_fireball.png", ManaCost = 55f, Cooldown = 14f,
                    Desc = "Кансай выпускает мощный огненный шар (дальность 17м, 135+18/ур. урона, +48 по зданиям), который взрывается по области 4.6м с отбрасыванием и сильным горением на 6.5с (16 урона/с).",
                    DescEn = "Kansai hurls a heavy fireball (17m range, 135+18/lvl dmg, +48 vs buildings) exploding in a 4.6m radius with knockback and 6.5s burn."
                },
                new HeroSkillMeta
                {
                    Slot = 2, Hotkey = "3", Name = "Град Стрел", NameEn = "Hail of Arrows", Kanji = "矢雨",
                    ShortLabel = "Град стрел", IconPath = "icons/skill_arrow_hail.png", ManaCost = 50f, Cooldown = 15f,
                    Desc = "Дальнобойный залп (до 38м, область 5.35м): Широ и все союзные лучники в радиусе 24м выпускают в небо до 36 стрел, накрывающих врагов сплеш-уроном!",
                    DescEn = "Long-range volley (38m range, 5.35m AoE): Shiro and allied archers within 24m loose up to 36 arrows raining splash damage onto enemies."
                },
                new HeroSkillMeta
                {
                    Slot = 3, Hotkey = "4", Name = "УЛЬТ: Разъединение с Драконом", NameEn = "Dragon Separation", Kanji = "龍分離",
                    ShortLabel = "Кансай 12с", IconPath = "icons/skill_dragon_split.png", ManaCost = 100f, Cooldown = 45f, IsUltimate = true,
                    Desc = "Дракон Кансай вылетает из-под ног Широ на 12с как самостоятельный летающий юнит: устремляется к врагам и жжёт их сплеш-огнём. Если Широ погибнет, Кансай погибнет вместе с ним.",
                    DescEn = "Dragon Kansai separates from Shiro for 12s as an independent flying unit, scorching foes with splash fireballs. Linked to Shiro's life."
                },
            };

            HeroTanzenSkills = new[]
            {
                new HeroSkillMeta
                {
                    Slot = 0, Hotkey = "1", Name = "Рассекающий Прыжок", NameEn = "Waterfall Decapitation Leap", Kanji = "滝斬",
                    ShortLabel = "Прыжок", IconPath = "icons/skill_tanzen_leap.png", ManaCost = 45f, Cooldown = 14f,
                    Desc = "Тандзен 0.5с заряжает водяной клинок и совершает стремительный рывок-прыжок строго по ОДНОЙ цели (без сплеша), нанося двойной урон и отбрасывая её, либо мгновенно отрубая голову демону.",
                    DescEn = "Tanzen charges his water blade for 0.5s then performs a plunging single-target dash-leap (no splash) dealing double damage with knockback, or 100% decapitating a targeted Demon!"
                },
                new HeroSkillMeta
                {
                    Slot = 1, Hotkey = "2", Name = "Водоворот Клинка", NameEn = "Whirlpool Blade Fury", Kanji = "水車",
                    ShortLabel = "Водоворот", IconPath = "icons/skill_tanzen_spin.png", ManaCost = 55f, Cooldown = 50f,
                    Desc = "4.2с кружится в вихре цунами вокруг себя (КД 50с), рассекая всех врагов рядом и отражая 100% летящих в него снарядов обратно во врагов!",
                    DescEn = "Spins in a 4.2s water-blade vortex (50s CD) slicing all nearby foes and deflecting 100% of incoming projectiles back at attackers!"
                },
                new HeroSkillMeta
                {
                    Slot = 2, Hotkey = "3", Name = "Зов Цунами", NameEn = "Great Wave Tsunami", Kanji = "大津波",
                    ShortLabel = "Цунами", IconPath = "icons/skill_tanzen_tsunami.png", ManaCost = 75f, Cooldown = 24f,
                    Desc = "Взмахом катаны призывает сокрушительное речное цунами (17м), смывающее врагов, нанося урон, оглушая на 2 секунды и отбрасывая назад.",
                    DescEn = "Sweeps his blade to unleash a massive river tsunami (17m) washing enemies away, dealing light damage, stunning for 2.0s, and knocking them back."
                },
                new HeroSkillMeta
                {
                    Slot = 3, Hotkey = "4", Name = "УЛЬТ: Кровь Муджина", NameEn = "Blood of Mujin", Kanji = "無惨血",
                    ShortLabel = "Муджин", IconPath = "icons/skill_tanzen_blood.png", ManaCost = 100f, Cooldown = 110f, IsUltimate = true,
                    Desc = "На 15с пропитывается кровью убитых демонов (КД 110с): тело покрывается наростами и алыми символами, резко растут HP, урон и регенерация; раз в 3.5с случайно пожирает вражеского человека (кроме героев и командиров), исцеляясь.",
                    DescEn = "Becomes a Half-Demon for 15s (CD 110s) with crimson glyphs & growths: surging HP, attack, speed, and regen; every 3.5s randomly devours a nearby enemy human (non-Hero, non-Commander) to heal."
                },
            };

            HeroYukihimeSkills = new[]
            {
                new HeroSkillMeta
                {
                    Slot = 0, Hotkey = "1", Name = "Ледяное Копьё", NameEn = "Glacial Lance", Kanji = "氷槍",
                    ShortLabel = "Копьё", IconPath = "icons/skill_yukihime_lance.png", ManaCost = 28f, Cooldown = 11f,
                    Desc = "Бросает пронзающее ледяное копьё по линии (15м): наносит 105 урона Духом, замораживает всех врагов на 2.0с и замедляет на 4.0с.",
                    DescEn = "Hurls a piercing glacial spear along a 15m line: deals 105 Spirit damage, freezes enemies for 2.0s, and slows for 4.0s."
                },
                new HeroSkillMeta
                {
                    Slot = 1, Hotkey = "2", Name = "Покров Метели", NameEn = "Blizzard Ward", Kanji = "吹雪盾",
                    ShortLabel = "Метель", IconPath = "icons/skill_yukihime_ward.png", ManaCost = 35f, Cooldown = 16f,
                    Desc = "Окутывает себя и союзников (7.5м) ледяной броней на 6.5с (-35% входящего урона, +25% скорости Юкихимэ), нанося 65 урона и замораживая врагов вокруг на 1.2с.",
                    DescEn = "Shrouds Yukihime and nearby allies (7.5m) in a 6.5s frost ward (-35% damage taken, +25% speed to Yukihime), dealing 65 damage and freezing nearby foes for 1.2s."
                },
                new HeroSkillMeta
                {
                    Slot = 2, Hotkey = "3", Name = "Ледяной Шквал", NameEn = "Glacier Spire Storm", Kanji = "氷嵐",
                    ShortLabel = "Шквал", IconPath = "icons/skill_yukihime_blizzard.png", ManaCost = 45f, Cooldown = 22f,
                    Desc = "Вызывает буран ледяных пиков (радиус 5.5м, 6с): каждые 0.5с пронзает врагов на 14 урона Духом и сковывает их замедлением.",
                    DescEn = "Summons a 6s storm of erupting glacier spires (5.5m radius): deals 28 Spirit DPS every 0.5s and chills enemies inside."
                },
                new HeroSkillMeta
                {
                    Slot = 3, Hotkey = "4", Name = "УЛЬТ: Абсолютный Ноль", NameEn = "Absolute Zero", Kanji = "絶対零",
                    ShortLabel = "Абс.Ноль", IconPath = "icons/skill_yukihime_zero.png", ManaCost = 65f, Cooldown = 95f, IsUltimate = true,
                    Desc = "Высвобождает кристалл вечной мерзлоты (10.5м, КД 95с): наносит 185 урона врагам и 90 по зданиям, замораживает на 3.0с и накладывает Хрупкость (+35% урона по целям на 6.5с).",
                    DescEn = "Shatters an Absolute Zero frost monolith (10.5m, CD 95s): deals 185 damage to units and 90 to buildings, freezes foes for 3.0s, and applies Frost Brittle (+35% damage taken for 6.5s)."
                },
            };
        }

        public static CivDef GetCiv(CivId id) => Civs[(int)id];
        public static UnitStats GetUnit(UnitKind kind) => Units[(int)kind];
        public static BuildingStats GetBuilding(BuildingKind kind) => Buildings[(int)kind];
        public static TechDef GetTech(TechId id) => Techs[(int)id];
        public static BrushPowerDef GetBrush(BrushPowerId id) => BrushPowers[(int)id];
        public static int GetTownCenterCap(int age) => age >= 4 ? 3 : (age >= 2 ? 2 : 1);

        public static AgeTechDef? GetNextAgeTech(int currentAge) => currentAge switch
        {
            1 => AgeTechs[(int)AgeTechId.AgeHeian],
            2 => AgeTechs[(int)AgeTechId.AgeKamakura],
            3 => AgeTechs[(int)AgeTechId.AgeSengoku],
            _ => null,
        };

        public static float GetBuildingHpMultiplier(CivId civ, int age)
        {
            int idx = Math.Clamp(age - 1, 0, 3);
            return Civs[(int)civ].Modifiers.BuildingHpByAge[idx];
        }

        public static HeroSkillMeta[] GetHeroSkills(UnitKind kind) => kind switch
        {
            UnitKind.HeroDzumamoto => HeroDzumamotoSkills,
            UnitKind.HeroShiro => HeroShiroSkills,
            UnitKind.HeroTanzen => HeroTanzenSkills,
            UnitKind.HeroYukihime => HeroYukihimeSkills,
            _ => HeroOnijutsuSkills,
        };

        /// <summary>
        /// Case-insensitive parser supporting snake_case keys (EnumCodec), PascalCase enum names,
        /// model names, and compact keys across all UnitKinds.
        /// </summary>
        public static bool TryParseUnitKind(string? unitKey, out UnitKind kind)
        {
            kind = UnitKind.Villager;
            if (string.IsNullOrWhiteSpace(unitKey)) return false;
            string trimmed = unitKey.Trim();

            if (EnumCodec.TryParseUnit(trimmed, out kind)) return true;
            if (Enum.TryParse<UnitKind>(trimmed, ignoreCase: true, out kind)) return true;

            string compact = trimmed.Replace("_", "", StringComparison.Ordinal).Replace("-", "", StringComparison.Ordinal).Replace(" ", "", StringComparison.Ordinal);
            if (Enum.TryParse<UnitKind>(compact, ignoreCase: true, out kind)) return true;

            for (int i = 0; i < Units.Length; i++)
            {
                var u = Units[i];
                if (u == null) continue;
                if (string.Equals(u.ModelName, trimmed, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(u.NameEn, trimmed, StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(u.Name, trimmed, StringComparison.OrdinalIgnoreCase))
                {
                    kind = u.Kind;
                    return true;
                }
            }
            return false;
        }

        private static void InitAges()
        {
            Ages[1] = new AgeInfo { Age = 1, Name = "Эпоха Яёй", NameEn = "Yayoi Era", Kanji = "弥生", Roman = "I", Subtitle = "Первые рисовые поля, общины и священные рощи" };
            Ages[2] = new AgeInfo { Age = 2, Name = "Эпоха Хэйан", NameEn = "Heian Era", Kanji = "平安", Roman = "II", Subtitle = "Расцвет самурайских кланов, кузниц и искусства лука" };
            Ages[3] = new AgeInfo { Age = 3, Name = "Эпоха Камакура", NameEn = "Kamakura Era", Kanji = "鎌倉", Roman = "III", Subtitle = "Сёгунат, каменные замки, синоби и воины-монахи сохэи" };
            Ages[4] = new AgeInfo { Age = 4, Name = "Эпоха Сэнгоку", NameEn = "Sengoku Era", Kanji = "戦国", Roman = "IV", Subtitle = "Век враждующих провинций, порох тэппо и осадные орудия одзуцу" };
        }

        private static void InitTeamColors()
        {
            TeamColors[0] = new TeamColorInfo { Team = 0, Label = "Индиго Айзоме (Клан 1)", Primary = "#2f6fd0", Secondary = "#7cb4ff", Hex = 0x2f6fd0, EmissiveHex = 0x1d4a91 };
            TeamColors[1] = new TeamColorInfo { Team = 1, Label = "Алый Вермильон (Клан 2)", Primary = "#e83b36", Secondary = "#ff7d73", Hex = 0xe83b36, EmissiveHex = 0x9c221d };
            TeamColors[2] = new TeamColorInfo { Team = 2, Label = "Нефритовый Изумруд (Клан 3)", Primary = "#24b56c", Secondary = "#6cf2ad", Hex = 0x24b56c, EmissiveHex = 0x157343 };
            TeamColors[3] = new TeamColorInfo { Team = 3, Label = "Императорское Золото (Клан 4)", Primary = "#ebb024", Secondary = "#ffe07a", Hex = 0xebb024, EmissiveHex = 0x996d0f };
            TeamColors[4] = new TeamColorInfo { Team = 4, Label = "Королевский Аметист (Клан 5)", Primary = "#9b52e8", Secondary = "#d4a6ff", Hex = 0x9b52e8, EmissiveHex = 0x5d2a99 };
            TeamColors[5] = new TeamColorInfo { Team = 5, Label = "Бирюзовый Сапфир (Клан 6)", Primary = "#14b8d4", Secondary = "#7ef0ff", Hex = 0x14b8d4, EmissiveHex = 0x0c6e80 };
            TeamColors[TeamConstants.NeutralEdoia] = new TeamColorInfo { Team = TeamConstants.NeutralEdoia, Label = "Племя Эдуя · Пацифисты Суньмо", Primary = "#22ccb8", Secondary = "#8ffaf0", Hex = 0x22ccb8, EmissiveHex = 0x137d72 };
            TeamColors[TeamConstants.NeutralShumon] = new TeamColorInfo { Team = TeamConstants.NeutralShumon, Label = "Кочевники Шумоны и Бандиты", Primary = "#b86c2c", Secondary = "#f0a960", Hex = 0xb86c2c, EmissiveHex = 0x733f14 };
            TeamColors[TeamConstants.NeutralQuest] = new TeamColorInfo { Team = TeamConstants.NeutralQuest, Label = "Усадьба Самурая (Квест)", Primary = "#e0c072", Secondary = "#fff2c9", Hex = 0xe0c072, EmissiveHex = 0x876c34 };
            TeamColors[TeamConstants.NeutralPeasants] = new TeamColorInfo { Team = TeamConstants.NeutralPeasants, Label = "Мирные жители", Primary = "#e0c088", Secondary = "#f7e0b2", Hex = 0xe0c088, EmissiveHex = 0x826b3f };
        }

        private static void InitBrushPowers()
        {
            BrushPowers[(int)BrushPowerId.Bloom] = new BrushPowerDef
            {
                Id = BrushPowerId.Bloom, Name = "Цветение Сакуры", NameEn = "Bloom", Kanji = "桜花",
                Description = "Кисть Жизни пробуждает лепестки сакуры (откат 40с): мгновенно восстанавливает +150 HP союзным отрядам и снимает усталость в области.",
                DescriptionEn = "Brush of Life awakens sakura blossoms (CD 40s): instantly heals +150 HP to allied units in the area.",
                SpiritCost = 40f, Cooldown = 40f, Radius = 12f, Hotkey = "5", IconPath = "icons/brush_bloom.png", Color = "#f2799b"
            };
            BrushPowers[(int)BrushPowerId.Thunder] = new BrushPowerDef
            {
                Id = BrushPowerId.Thunder, Name = "Небесная Молния", NameEn = "Thunderstorm", Kanji = "迅雷",
                Description = "Кисть Грозы обрушивает разряд с небес (откат 2 мин), нанося умеренный духовный урон вражеским отрядам и укреплениям в области.",
                DescriptionEn = "Brush of Storm calls down lightning from the heavens (CD 2m), dealing spiritual damage to enemies and structures.",
                SpiritCost = 65f, Cooldown = 120f, Radius = 6.0f, Hotkey = "6", IconPath = "icons/brush_thunder.png", Color = "#e5b83b"
            };
            BrushPowers[(int)BrushPowerId.Gale] = new BrushPowerDef
            {
                Id = BrushPowerId.Gale, Name = "Вихрь Ками", NameEn = "Galestorm", Kanji = "疾風",
                Description = "Кисть Ветра окружает союзников священным потоком: ускоряет передвижение и темп атаки на 10 секунд.",
                DescriptionEn = "Brush of Wind surrounds allies in a sacred current, boosting movement and attack speed for 10s.",
                SpiritCost = 50f, Cooldown = 22f, Radius = 11f, Hotkey = "7", IconPath = "icons/brush_gale.png", Color = "#46b5a7"
            };
            BrushPowers[(int)BrushPowerId.Sunrise] = new BrushPowerDef
            {
                Id = BrushPowerId.Sunrise, Name = "Рассвет Аматэрасу", NameEn = "Sunrise", Kanji = "日輪",
                Description = "Кисть Солнца разгоняет туман войны (20м, 14с), исцеляет (+35 HP) и усиливает союзников сиянием солнца на 10с, снимает невидимость синоби и обжигает демонов (45 урона).",
                DescriptionEn = "Brush of Sun parts the fog of war (20m, 14s), heals (+35 HP) and buffs allies for 10s, reveals stealth, and burns demons (45 dmg).",
                SpiritCost = 75f, Cooldown = 40f, Radius = 16f, Hotkey = "V", IconPath = "icons/brush_bloom.png", Color = "#ffb838"
            };
        }

        private static void InitCivs()
        {
            Civs[(int)CivId.Oda] = new CivDef
            {
                Id = CivId.Oda, Name = "Клан Ода", NameEn = "Clan Oda", Kanji = "織田",
                Subtitle = "Пять лепестков · сталь, строй асигару и залпы тэппо",
                Description = "Смелые новаторы провинции Овари. Полагаются на дешёвые фаланги асигару, огненные стрелы лучников юми и залповых аркебузиров Ода.",
                DescriptionEn = "Bold innovators of Owari province. Rely on low-cost ashigaru phalanxes, fire arrows, and Oda three-rank tanegashima volleys.",
                AccentColor = "#c93126", BannerIcon = "icons/civ_oda.png", UniqueUnit = UnitKind.OdaTanegashima,
                UniqueStrength = "Залповый стрелок Ода · Огненные стрелы и порох",
                Bonuses = new[]
                {
                    "Уникальный юнит: Залповый стрелок Ода (двойной бронебойный залп тэппо с III эпохи)",
                    "Асигару стоят на 20% дешевле и обучаются на 15% быстрее",
                    "Пороховые отряды (Тэппо, Одзуцу, Залповые стрелки) наносят +15% урона",
                    "Кузницы и додзё работают на 15% быстрее; лучники юми стреляют огненными стрелами (эксклюзив Ода) и получают +1 к дальности",
                },
                Modifiers = new CivModifiers
                {
                    ArcherRangeKamakuraBonus = 1f, GatherGold = 1.05f, AshigaruCostMultiplier = 0.8f, GunpowderAttackMultiplier = 1.15f,
                },
            };

            Civs[(int)CivId.Takeda] = new CivDef
            {
                Id = CivId.Takeda, Name = "Клан Такэда", NameEn = "Clan Takeda", Kanji = "武田",
                Subtitle = "Фуринкадзан · красная конница горного ветра",
                Description = "Повелители горной провинции Каи. Сметают вражеские армии сокрушительной огненной конницей Акадзонаэ и процветают на рисовых террасах.",
                DescriptionEn = "Lords of Kai province. Sweep enemy armies with devastating Akazonae fire cavalry and prosper on rice terraces.",
                AccentColor = "#d97724", BannerIcon = "icons/civ_takeda.png", UniqueUnit = UnitKind.TakedaAkazonae,
                UniqueStrength = "Акадзонаэ · Огненная конница",
                Bonuses = new[]
                {
                    "Уникальный юнит: Алый Всадник Акадзонаэ (огненный разгон со взрывом и оглушением)",
                    "Вся конница имеет +20% к здоровью и +10% к скорости",
                    "Рисовые поля стоят на 25% меньше дерева; охота и ягоды +20% быстрее",
                    "Клан накапливает Дух Ками на 15% быстрее",
                },
                Modifiers = new CivModifiers
                {
                    GatherFood = 1.05f, CavalryHpMultiplier = 1.2f, CavalrySpeedMultiplier = 1.1f,
                    FarmCostMultiplier = 0.75f, ForageGatherMultiplier = 1.2f, SpiritGenMultiplier = 1.15f,
                },
            };

            Civs[(int)CivId.Tokugawa] = new CivDef
            {
                Id = CivId.Tokugawa, Name = "Клан Токугава", NameEn = "Clan Tokugawa", Kanji = "徳川",
                Subtitle = "Три листа мальвы · несокрушимые замки и стражи сёгуна",
                Description = "Терпеливые стратеги и хранители сёгуната. Их каменные цитадели исигаки неприступны, а золотые стражи Хатамото прикрывают союзников броневой аурой.",
                DescriptionEn = "Patient strategists and guardians of the Shogunate. Their stone citadels endure sieges while golden Hatamoto protect allies.",
                AccentColor = "#2458a8", BannerIcon = "icons/civ_tokugawa.png", UniqueUnit = UnitKind.TokugawaHatamoto,
                UniqueStrength = "Страж Хатамото · Крепости и аура защиты",
                Bonuses = new[]
                {
                    "Уникальный юнит: Страж Хатамото (элитная тяжёлая броня + аура защиты союзников -20% урона)",
                    "Прочность всех зданий растёт с эпохами: +10% / +20% / +30% / +40%",
                    "Новые усадьбы стоят на 30% меньше дерева; камень +20%, дерево +10%",
                    "Святилища и усадьбы накапливают Дух Ками на 25% быстрее",
                },
                Modifiers = new CivModifiers
                {
                    ArcherRangeSengokuBonus = 1f, TcWoodCostMultiplier = 0.7f, GatherWood = 1.1f, GatherStone = 1.2f,
                    BuildingHpByAge = new[] { 1.1f, 1.2f, 1.3f, 1.4f }, SpiritGenMultiplier = 1.25f,
                },
            };

            Civs[(int)CivId.Iga] = new CivDef
            {
                Id = CivId.Iga, Name = "Клан Ига", NameEn = "Clan Iga", Kanji = "伊賀",
                Subtitle = "Тени туманных гор · ниндзюцу, яды и молниеносные засады",
                Description = "Тайная конфедерация синоби из гор Ига. Их воины стремительно обходят фланги, осыпают врагов отравленными кунаями и богатеют с каждого трофея.",
                DescriptionEn = "Secret shinobi confederation of the Iga mountains. Swift flankers who shower foes with poisoned kunai and claim gold bounties.",
                AccentColor = "#5d348f", BannerIcon = "icons/civ_iga.png", UniqueUnit = UnitKind.IgaJonin,
                UniqueStrength = "Дзёнин Ига · Ядовитые засады и скорость",
                Bonuses = new[]
                {
                    "Уникальный юнит: Дзёнин Ига (тройной веер ядовитых кунаев: замедление + яд DoT)",
                    "Вся пехота и синоби двигаются на 12% быстрее; синоби стоят на 15% меньше золота",
                    "Добыча золота быстрее на 15%; каждое убийство врага приносит +8 Золота",
                    "Дымовой рывок синоби и дзёнинов перезаряжается на 35% быстрее",
                },
                Modifiers = new CivModifiers
                {
                    GatherGold = 1.15f, SpiritGenMultiplier = 1.05f, InfantrySpeedMultiplier = 1.12f,
                    ShinobiCostMultiplier = 0.85f, KillGoldBounty = 8f,
                },
            };

            Civs[(int)CivId.Uesugi] = new CivDef
            {
                Id = CivId.Uesugi, Name = "Клан Уэсуги", NameEn = "Clan Uesugi", Kanji = "上杉",
                Subtitle = "Дракон Этиго · воины Бисямонтэна и мистики ямабуси",
                Description = "Благородные защитники веры из снежного Этиго. Их самураи и монахи регенерируют в бою, а оммёдзи Ямабуси сокрушают врагов духовными взрывами и лечат войско.",
                DescriptionEn = "Noble defenders of faith from snowy Echigo. Their samurai and monks regenerate in battle while Yamabushi cast healing and spirit blasts.",
                AccentColor = "#1f7a73", BannerIcon = "icons/civ_uesugi.png", UniqueUnit = UnitKind.UesugiYamabushi,
                UniqueStrength = "Ямабуси · Магия духов, регенерация и Кисть",
                Bonuses = new[]
                {
                    "Уникальный юнит: Оммёдзи Ямабуси (дальнобойные духовные взрывы по площади + мощное исцеление)",
                    "Самураи, монахи и ямабуси получают +15% к здоровью и регенерацию +1.5 HP/с",
                    "Святилища и додзё стоят на 20% меньше; силы Небесной Кисти дешевле на 15%",
                    "Убийство вражеского воина восстанавливает +4 Духа Ками",
                },
                Modifiers = new CivModifiers
                {
                    GatherWood = 1.05f, GatherFood = 1.05f, SpiritGenMultiplier = 1.15f, KillSpiritBonus = 4f,
                    SamuraiMonkHpMultiplier = 1.15f, SamuraiMonkRegen = 1.5f, ShrineDojoCostMultiplier = 0.8f, BrushCostMultiplier = 0.85f,
                },
            };
        }

        private static void SetU(UnitStats u) => Units[(int)u.Kind] = u;

        private static void InitUnits()
        {
            SetU(new UnitStats
            {
                Kind = UnitKind.Villager, Name = "Крестьянин", NameEn = "Villager (Nomin)",
                Description = "Труженик деревни. Добывает лес, бамбук, рис, золото и камень, возводит и чинит постройки клана. Население: 1 слот.",
                DescriptionEn = "Village worker. Gathers wood, bamboo, rice, gold, and stone, and constructs or repairs clan buildings. Population: 1 slot.",
                Hp = 35f, Attack = 4f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Villager,
                Range = 0.9f, AttackRate = 2.0f, HitTiming = 0.45f, MoveSpeed = 3.3f, Los = 12f,
                Cost = new Resources(0, 50, 0, 0), TrainTime = 18f, AgeReq = 1, TrainedAt = BuildingKind.TownCenter, PopCost = 1,
                ModelName = "unit_villager", IconPath = "icons/unit_villager.png", Scale = 1.0f, Radius = 0.45f,
                CanGather = true, CanBuild = true, CarryCapacity = 10f
            });

            SetU(new UnitStats
            {
                Kind = UnitKind.Ashigaru, Name = "Асигару", NameEn = "Yari Ashigaru",
                Description = "Копейщик с длинным яри и шляпой дзингаса. «Стена копий» останавливает конный натиск с разгона. Население: 1 слот.",
                DescriptionEn = "Spearman armed with a long yari and jingasa hat. Spear Wall halts cavalry charges. Population: 1 slot.",
                Hp = 75f, Attack = 7f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 0f, PierceArmor = 1f, Range = 1.4f, AttackRate = 1.85f, HitTiming = 0.4f, MoveSpeed = 3.9f, Los = 14f,
                Cost = new Resources(25, 35, 0, 0), TrainTime = 16f, AgeReq = 1, TrainedAt = BuildingKind.Dojo, PopCost = 1,
                ModelName = "unit_ashigaru", IconPath = "icons/unit_ashigaru.png", Scale = 1.05f, Radius = 0.5f
            }.WithBonus(BonusTarget.Cavalry, 16f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Samurai, Name = "Самурай", NameEn = "Katana Samurai",
                Description = "Элитный мастер катаны в доспехе о-ёрой. Каждый 3-й удар — Иайдзюцу-крит с рассечением. Население: 2 слота.",
                DescriptionEn = "Elite katana master in o-yoroi armor. Every 3rd strike deals an Iaijutsu critical cleave. Population: 2 slots.",
                Hp = 115f, Attack = 13f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 1.15f, AttackRate = 1.48f, HitTiming = 0.38f, MoveSpeed = 3.85f, Los = 15f,
                Cost = new Resources(0, 65, 35, 0), TrainTime = 21f, AgeReq = 2, TrainedAt = BuildingKind.Dojo, PopCost = 2,
                ModelName = "unit_samurai", IconPath = "icons/unit_samurai.png", Scale = 1.08f, Radius = 0.52f
            }.WithBonus(BonusTarget.Building, 4f).WithBonus(BonusTarget.Infantry, 4f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Yumi, Name = "Лучник Юми", NameEn = "Yumi Archer",
                Description = "Меткий стрелок с асимметричным луком юми. Огненные стрелы — только у клана Ода. Население: 1 слот.",
                DescriptionEn = "Marksman wielding an asymmetric yumi bow. Fire arrows are exclusive to Clan Oda. Population: 1 slot.",
                Hp = 50f, Attack = 7f, DamageType = DamageType.Pierce, ArmorClasses = ArmorClass.Archer,
                Range = 12.5f, AttackRate = 1.65f, HitTiming = 0.45f, MoveSpeed = 3.65f, Los = 17f,
                Cost = new Resources(35, 0, 30, 0), TrainTime = 20f, AgeReq = 2, TrainedAt = BuildingKind.Archery, PopCost = 1,
                ModelName = "unit_yumi", IconPath = "icons/unit_yumi.png", Scale = 1.0f, Radius = 0.45f,
                ProjectileKind = ProjectileKind.Arrow, ProjectileSpeed = 29f
            }.WithBonus(BonusTarget.Ashigaru, 4f).WithBonus(BonusTarget.Monk, 4f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Cavalry, Name = "Конный самурай", NameEn = "Kiba Samurai Cavalry",
                Description = "Стремительный всадник в рогатом кабуто. Набирает разгон для сокрушительного натиска. Население: 2 слота.",
                DescriptionEn = "Swift mounted warrior in horned kabuto. Builds momentum for a crushing charge. Population: 2 slots.",
                Hp = 150f, Attack = 14f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Cavalry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 1.35f, AttackRate = 1.60f, HitTiming = 0.42f, MoveSpeed = 5.65f, Los = 16f,
                Cost = new Resources(0, 70, 65, 0), TrainTime = 25f, AgeReq = 2, TrainedAt = BuildingKind.Stable, PopCost = 2,
                ModelName = "unit_cavalry", IconPath = "icons/unit_cavalry.png", Scale = 1.25f, Radius = 0.75f
            }.WithBonus(BonusTarget.Archer, 6f).WithBonus(BonusTarget.Siege, 8f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Shinobi, Name = "Синоби", NameEn = "Shinobi Ninja",
                Description = "Мастер тени с широким обзором. Невидимость (+65% удар из тени), дымовой рывок и двойной залп сюрикэнов. Население: 2 слота.",
                DescriptionEn = "Shadow master with wide vision. Uses stealth (+65% ambush strike), smoke dash, and twin shuriken throws. Population: 2 slots.",
                Hp = 82f, Attack = 10f, DamageType = DamageType.Pierce, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 1f, PierceArmor = 1f, Range = 6.5f, AttackRate = 1.25f, HitTiming = 0.36f, BurstCount = 2, MoveSpeed = 5.2f, Los = 21f,
                Cost = new Resources(0, 45, 65, 0), TrainTime = 23f, AgeReq = 3, TrainedAt = BuildingKind.Dojo, PopCost = 2,
                ModelName = "unit_shinobi", IconPath = "icons/unit_shinobi.png", Scale = 1.02f, Radius = 0.46f,
                ProjectileKind = ProjectileKind.Shuriken, ProjectileSpeed = 34f
            }.WithBonus(BonusTarget.Villager, 8f).WithBonus(BonusTarget.Archer, 6f).WithBonus(BonusTarget.Monk, 8f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Sohei, Name = "Монах Сохэй", NameEn = "Sohei Warrior Monk",
                Description = "Храмовый воин с нагинатой. Исцеляет союзников и наносит сокрушительный урон Духом демонам (+18). Население: 4 слота.",
                DescriptionEn = "Temple warrior with a naginata. Heals nearby allies and deals devastating Spirit damage to demons (+18). Population: 4 slots.",
                Hp = 120f, Attack = 12f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Monk | ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 1.45f, AttackRate = 1.65f, HitTiming = 0.42f, MoveSpeed = 4.0f, Los = 16f,
                Cost = new Resources(0, 95, 135, 0), TrainTime = 28f, AgeReq = 3, TrainedAt = BuildingKind.Shrine, PopCost = 4,
                ModelName = "unit_sohei", IconPath = "icons/unit_sohei.png", Scale = 1.06f, Radius = 0.5f,
                RegenPerSec = 1.8f, HealRadius = 6.8f, HealRate = 4.2f
            }.WithBonus(BonusTarget.Cavalry, 6f).WithBonus(BonusTarget.Demon, 18f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Teppo, Name = "Стрелок Тэппо", NameEn = "Teppo Arquebusier",
                Description = "Пехотинец с фитильной аркебузой тэппо. Бронебойный пороховой залп прошивает броню. Население: 2 слота.",
                DescriptionEn = "Infantryman armed with a matchlock teppo arquebus. Armor-piercing gunpowder volleys. Population: 2 slots.",
                Hp = 76f, Attack = 18f, DamageType = DamageType.Gunpowder, ArmorClasses = ArmorClass.Gunpowder | ArmorClass.Infantry,
                MeleeArmor = 1f, PierceArmor = 1f, Range = 13.5f, AttackRate = 2.15f, HitTiming = 0.35f, MoveSpeed = 3.6f, Los = 18f,
                Cost = new Resources(30, 35, 60, 0), TrainTime = 23f, AgeReq = 4, TrainedAt = BuildingKind.Archery,
                AlsoTrainedAt = new[] { BuildingKind.Dojo }, PopCost = 2,
                ModelName = "unit_teppo", IconPath = "icons/unit_teppo.png", Scale = 1.04f, Radius = 0.48f,
                ProjectileKind = ProjectileKind.MusketBall, ProjectileSpeed = 48f
            }.WithBonus(BonusTarget.Infantry, 6f).WithBonus(BonusTarget.Cavalry, 5f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Daimyo, Name = "Даймё", NameEn = "Daimyo Warlord",
                Description = "Могущественный полководец клана (макс. 3). Тяжёлый доспех, огромный меч одати и самовосстановление здоровья. Население: 5 слотов.",
                DescriptionEn = "Mighty clan warlord (max 3). Heavy armor, massive odachi greatsword, and passive health regeneration. Population: 5 slots.",
                MaxCount = 3, Hp = 380f, Attack = 30f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Hero | ArmorClass.Infantry,
                MeleeArmor = 6f, PierceArmor = 5f, Range = 1.6f, AttackRate = 1.25f, HitTiming = 0.36f, MoveSpeed = 4.9f, Los = 22f,
                Cost = new Resources(0, 240, 340, 90), TrainTime = 40f, AgeReq = 3, TrainedAt = BuildingKind.Castle, PopCost = 5,
                ModelName = "unit_daimyo", IconPath = "icons/unit_daimyo.png", Scale = 1.42f, Radius = 0.76f,
                RegenPerSec = 3.5f, AuraRadius = 0f
            }.WithBonus(BonusTarget.Infantry, 8f).WithBonus(BonusTarget.Cavalry, 8f).WithBonus(BonusTarget.Archer, 6f).WithBonus(BonusTarget.Building, 12f));

            SetU(new UnitStats
            {
                Kind = UnitKind.Ozutsu, Name = "Драконья пушка Одзуцу", NameEn = "Imperial Dragon Cannon",
                Description = "Императорская тяжёлая пушка с драконьей пастью в стиле эпохи Сэнгоку. Стреляет разрывными чугунными ядрами, сносящими укрепления и отбрасывающими врагов. Население: 8 слотов.",
                DescriptionEn = "Imperial dragon-maw heavy siege cannon. Fires explosive cast-iron shells that shatter fortifications and knock back foes. Population: 8 slots.",
                Hp = 210f, Attack = 72f, DamageType = DamageType.Siege, ArmorClasses = ArmorClass.Siege | ArmorClass.Gunpowder,
                MeleeArmor = 2f, PierceArmor = 8f, Range = 24f, MinRange = 5f, AttackRate = 5.2f, HitTiming = 0.5f, MoveSpeed = 2.25f, Los = 26f,
                Cost = new Resources(150, 0, 180, 0), TrainTime = 38f, AgeReq = 4, TrainedAt = BuildingKind.SiegeWorkshop, PopCost = 8,
                ModelName = "unit_ozutsu", IconPath = "icons/unit_ozutsu.png", Scale = 1.38f, Radius = 1.15f,
                ProjectileKind = ProjectileKind.Boulder, ProjectileSpeed = 24f, SplashRadius = 3.6f
            }.WithBonus(BonusTarget.Building, 155f).WithBonus(BonusTarget.Infantry, 18f));

            SetU(new UnitStats
            {
                Kind = UnitKind.RamBombCart, MaxCount = 5, Name = "Баранья повозка", NameEn = "Trojan Ram Cart",
                Description = "Троянская повозка с баранами и скрытым динамитом (макс. 5, 10 HP). Обычные воины и башни не атакуют её — напрямую её атакует лишь демон Сууиба (он обожает скот), а также поражают сплеш и магия. Взрывается [B], при таране И при уничтожении: 265 урона юнитам (радиус 6.0 м) и 680 урона зданиям (радиус 6.6 м) — бьёт ВСЕХ, кроме союзников по команде! Население: 2 слота.",
                DescriptionEn = "Trojan siege wagon carrying rams with hidden dynamite (max 5, 10 HP). Ignored by normal troops & towers — only Demon Suuiba (who loves livestock), splash damage & spells can hit it. Explodes on [B], ram contact, OR destruction: 265 dmg to units (6.0m) and 680 dmg to buildings (6.6m)! Population: 2 slots.",
                Hp = 10f, Attack = 0f, DamageType = DamageType.Siege, ArmorClasses = ArmorClass.Siege,
                MeleeArmor = 0f, PierceArmor = 0f, Range = 1.6f, AttackRate = 1.5f, MoveSpeed = 3.65f, Los = 14f,
                Cost = new Resources(70, 55, 55, 0), TrainTime = 18f, AgeReq = 3, TrainedAt = BuildingKind.SiegeWorkshop, PopCost = 2,
                ModelName = "unit_ram_bomb_cart", IconPath = "icons/unit_ram_bomb_cart.png", Scale = 1.00f, Radius = 1.08f
            });

            // ==================== 5 EXCLUSIVE CLAN UNIQUE UNITS (DEDICATED MODELS!) ====================
            SetU(new UnitStats
            {
                Kind = UnitKind.OdaTanegashima, CivOnly = CivId.Oda, Name = "Залповый стрелок Ода", NameEn = "Oda Three-Rank Tanegashima",
                Description = "Уникальный отряд клана Ода. Ведёт двойной бронебойный залп из аркебуз тэппо уже с III эпохи. Население: 2 слота.",
                DescriptionEn = "Unique Clan Oda squad. Fires twin armor-piercing teppo volleys starting in Age III. Population: 2 slots.",
                Hp = 84f, Attack = 14f, DamageType = DamageType.Gunpowder, ArmorClasses = ArmorClass.Gunpowder | ArmorClass.Infantry,
                MeleeArmor = 1f, PierceArmor = 2f, Range = 14.2f, AttackRate = 2.15f, HitTiming = 0.34f, BurstCount = 2, MoveSpeed = 3.7f, Los = 19f,
                Cost = new Resources(30, 40, 75, 0), TrainTime = 24f, AgeReq = 3, TrainedAt = BuildingKind.Archery,
                AlsoTrainedAt = new[] { BuildingKind.Castle }, PopCost = 2,
                ModelName = "unit_oda_tanegashima", IconPath = "icons/unit_oda_tanegashima.png", Scale = 1.1f, Radius = 0.5f,
                ProjectileKind = ProjectileKind.MusketBall, ProjectileSpeed = 50f
            }.WithBonus(BonusTarget.Infantry, 6f).WithBonus(BonusTarget.Cavalry, 6f));

            SetU(new UnitStats
            {
                Kind = UnitKind.TakedaAkazonae, CivOnly = CivId.Takeda, Name = "Алый всадник Акадзонаэ", NameEn = "Takeda Akazonae Fire Cavalry",
                Description = "Уникальная гвардия клана Такэда в багряных латах. Огненный разгон со взрывом, поджогом и оглушением. Население: 3 слота.",
                DescriptionEn = "Unique Clan Takeda crimson cavalry. Fiery shock charge explodes on impact, burning and stunning enemies. Population: 3 slots.",
                Hp = 175f, Attack = 16f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Cavalry,
                MeleeArmor = 3f, PierceArmor = 3f, Range = 1.45f, AttackRate = 1.5f, HitTiming = 0.4f, MoveSpeed = 6.0f, Los = 18f,
                Cost = new Resources(0, 80, 90, 0), TrainTime = 28f, AgeReq = 3, TrainedAt = BuildingKind.Stable,
                AlsoTrainedAt = new[] { BuildingKind.Castle }, PopCost = 3,
                ModelName = "unit_takeda_akazonae", IconPath = "icons/unit_takeda_akazonae.png", Scale = 1.34f, Radius = 0.8f
            }.WithBonus(BonusTarget.Archer, 7f).WithBonus(BonusTarget.Infantry, 4f).WithBonus(BonusTarget.Siege, 8f));

            SetU(new UnitStats
            {
                Kind = UnitKind.TokugawaHatamoto, CivOnly = CivId.Tokugawa, Name = "Страж Хатамото", NameEn = "Tokugawa Hatamoto Guard",
                Description = "Уникальный золотой телохранитель клана Токугава. Тяжёлая броня, рассечение Иайдзюцу и аура -20% урона. Население: 3 слота.",
                DescriptionEn = "Unique Clan Tokugawa golden bodyguard. Heavy armor, Iaijutsu cleave, and -20% damage protection aura. Population: 3 slots.",
                Hp = 165f, Attack = 15f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 5f, PierceArmor = 5f, Range = 1.3f, AttackRate = 1.45f, HitTiming = 0.38f, MoveSpeed = 3.7f, Los = 16f,
                Cost = new Resources(0, 75, 80, 0), TrainTime = 26f, AgeReq = 3, TrainedAt = BuildingKind.Dojo,
                AlsoTrainedAt = new[] { BuildingKind.Castle }, PopCost = 3,
                ModelName = "unit_tokugawa_hatamoto", IconPath = "icons/unit_tokugawa_hatamoto.png", Scale = 1.22f, Radius = 0.58f,
                AuraRadius = 6.0f
            }.WithBonus(BonusTarget.Infantry, 5f).WithBonus(BonusTarget.Cavalry, 5f).WithBonus(BonusTarget.Building, 5f));

            SetU(new UnitStats
            {
                Kind = UnitKind.IgaJonin, CivOnly = CivId.Iga, Name = "Дзёнин Ига", NameEn = "Iga Jonin Shadow Master",
                Description = "Уникальный мастер ниндзюцу клана Ига. Тройной веер отравленных кунаев, невидимость 12с (+65% удар из тени). Население: 3 слота.",
                DescriptionEn = "Unique Clan Iga ninjutsu master. Throws a triple fan of poisoned kunai and uses 12s stealth (+65% ambush strike). Population: 3 slots.",
                Hp = 96f, Attack = 9f, DamageType = DamageType.Pierce, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 7.5f, AttackRate = 1.2f, HitTiming = 0.34f, BurstCount = 3, MoveSpeed = 5.5f, Los = 23f,
                Cost = new Resources(0, 55, 80, 0), TrainTime = 25f, AgeReq = 3, TrainedAt = BuildingKind.Dojo,
                AlsoTrainedAt = new[] { BuildingKind.Castle }, PopCost = 3,
                ModelName = "unit_iga_jonin", IconPath = "icons/unit_iga_jonin.png", Scale = 1.12f, Radius = 0.5f,
                ProjectileKind = ProjectileKind.Shuriken, ProjectileSpeed = 36f
            }.WithBonus(BonusTarget.Archer, 7f).WithBonus(BonusTarget.Monk, 9f).WithBonus(BonusTarget.Hero, 8f).WithBonus(BonusTarget.Villager, 10f));

            SetU(new UnitStats
            {
                Kind = UnitKind.UesugiYamabushi, CivOnly = CivId.Uesugi, Name = "Оммёдзи Ямабуси", NameEn = "Uesugi Yamabushi Mystic",
                Description = "Уникальный горный мистик клана Уэсуги. Дальнобойные взрывные сферы Духа по площади и мощное исцеление. Население: 3 слота.",
                DescriptionEn = "Unique Clan Uesugi mountain mystic. Hurls ranged AoE Spirit orbs and heals nearby allies. Population: 3 slots.",
                Hp = 125f, Attack = 16f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Monk | ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 3f, Range = 10.5f, AttackRate = 1.75f, HitTiming = 0.4f, MoveSpeed = 4.0f, Los = 19f,
                Cost = new Resources(0, 55, 95, 0), TrainTime = 27f, AgeReq = 3, TrainedAt = BuildingKind.Shrine,
                AlsoTrainedAt = new[] { BuildingKind.Castle }, PopCost = 3,
                ModelName = "unit_uesugi_yamabushi", IconPath = "icons/unit_uesugi_yamabushi.png", Scale = 1.14f, Radius = 0.54f,
                ProjectileKind = ProjectileKind.SpiritBolt, ProjectileSpeed = 24f, SplashRadius = 1.85f,
                RegenPerSec = 2.0f, HealRadius = 7.5f, HealRate = 4.8f
            }.WithBonus(BonusTarget.Cavalry, 5f).WithBonus(BonusTarget.Infantry, 4f).WithBonus(BonusTarget.Demon, 18f));

            // ==================== 5 ALTAR HEROES (MAX 2 DISTINCT PER CLAN; 0 POP COST!) ====================
            // Age II: Shiro | Age III: Dzumamoto, Onijutsu | Age IV: Tanzen, Yukihime
            SetU(new UnitStats
            {
                Kind = UnitKind.HeroOnijutsu, IsAltarHero = true, MaxCount = 1, HeroPrimaryAttr = HeroPrimaryAttr.Fire,
                Name = "Демон Онидзюцу", NameEn = "Demon Onijutsu (Fire Titan)",
                Description = "Повелитель Пламени (Эпоха III, макс. 2 разных Героя на клан). Мощный титан ближнего боя с огненным рассечением и иммунитетом только к огню и горению. Не занимает места в населении.",
                DescriptionEn = "Lord of Flame (Age III, max 2 distinct Heroes per clan). Towering melee titan with fiery cleave strikes, immune strictly to fire and burning. 0 population cost.",
                Hp = 660f, Attack = 38f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Hero | ArmorClass.Infantry | ArmorClass.Demon,
                MeleeArmor = 5f, PierceArmor = 4f, Range = 2.1f, AttackRate = 1.45f, HitTiming = 0.38f, MoveSpeed = 4.10f, Los = 20f,
                Cost = new Resources(0, 320, 420, 80), TrainTime = 28f, AgeReq = 3, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_hero_onijutsu", IconPath = "icons/unit_hero_onijutsu.png", Scale = 1.55f, Radius = 0.92f,
                RegenPerSec = 2.6f, AuraRadius = 6.5f
            }.WithBonus(BonusTarget.Building, 12f).WithBonus(BonusTarget.Infantry, 6f));

            SetU(new UnitStats
            {
                Kind = UnitKind.HeroDzumamoto, IsAltarHero = true, MaxCount = 1, HeroPrimaryAttr = HeroPrimaryAttr.Spirit,
                Name = "Дзумамото · Посланник Солнца", NameEn = "Dzumamoto (Solar Sage)",
                Description = "Небесный Посланник Солнца Аматэрасу (Эпоха III, макс. 2 разных Героя на клан). Парящий мудрец-целитель с сокрушительным уроном Духом против демонов (+24). Не занимает места в населении.",
                DescriptionEn = "Celestial Envoy of Amaterasu (Age III, max 2 distinct Heroes per clan). Levitating sage-healer dealing devastating Spirit damage to demons (+24). 0 population cost.",
                Hp = 580f, Attack = 30f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Hero | ArmorClass.Monk,
                MeleeArmor = 4f, PierceArmor = 5f, Range = 9.5f, AttackRate = 1.25f, HitTiming = 0.32f, MoveSpeed = 4.45f, Los = 22f,
                Cost = new Resources(0, 260, 360, 0), TrainTime = 26f, AgeReq = 3, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_hero_dzumamoto", IconPath = "icons/unit_hero_dzumamoto.png", Scale = 1.38f, Radius = 0.78f,
                ProjectileKind = ProjectileKind.SolarOrb, ProjectileSpeed = 21.0f, RegenPerSec = 3.2f, AuraRadius = 9.0f
            }.WithBonus(BonusTarget.Infantry, 4f).WithBonus(BonusTarget.Cavalry, 4f).WithBonus(BonusTarget.Demon, 24f));

            SetU(new UnitStats
            {
                Kind = UnitKind.HeroShiro, IsAltarHero = true, MaxCount = 1, HeroPrimaryAttr = HeroPrimaryAttr.Steel,
                Name = "Широ · Всадник Дракона", NameEn = "Shiro & Dragon Kansai",
                Description = "Мобильный воин-лучник верхом на драконе Кансае (Эпоха II, макс. 2 разных Героя на клан). Высокая скорость и взрывной дальний урон. Не занимает места в населении.",
                DescriptionEn = "Mobile archer riding Dragon Kansai (Age II, max 2 distinct Heroes per clan). High speed and explosive ranged attacks. 0 population cost.",
                Hp = 500f, Attack = 28f, DamageType = DamageType.Pierce, ArmorClasses = ArmorClass.Hero | ArmorClass.Archer | ArmorClass.Cavalry,
                MeleeArmor = 3f, PierceArmor = 4f, Range = 7.4f, AttackRate = 1.35f, HitTiming = 0.36f, MoveSpeed = 4.75f, Los = 22f,
                Cost = new Resources(0, 210, 280, 0), TrainTime = 22f, AgeReq = 2, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_hero_shiro", IconPath = "icons/unit_hero_shiro.png", Scale = 1.02f, Radius = 1.15f,
                ProjectileKind = ProjectileKind.ShiroArrow, ProjectileSpeed = 28.0f, RegenPerSec = 2.2f, AuraRadius = 8.5f
            }.WithBonus(BonusTarget.Infantry, 6f).WithBonus(BonusTarget.Archer, 6f));

            SetU(new UnitStats
            {
                Kind = UnitKind.HeroTanzen, IsAltarHero = true, MaxCount = 1, HeroPrimaryAttr = HeroPrimaryAttr.Steel,
                Name = "Тандзен · Охотник на Демонов", NameEn = "Tanzen (Demon Hunter)",
                Description = "Легендарный охотник на демонов с дыханием цунами (Эпоха IV, макс. 2 разных Героя на клан). Иммунитет к одержимости Акрё и танцу Ондэко; отрубает голову одному обычному демону при прыжке (без сплеша) и с 30% шансом в ближнем бою (не работает на Онидзюцу). Не занимает места в населении.",
                DescriptionEn = "Legendary Demon Hunter wielding Water-Breathing slashes (Age IV, max 2 distinct Heroes per clan). Immune to Akuryo possession & Ondeko dance; decapitates one regular Demon at a time on leap (no splash) and 30% in melee (cannot decapitate Onijutsu). 0 population cost.",
                Hp = 730f, Attack = 44f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Hero | ArmorClass.Infantry,
                MeleeArmor = 5f, PierceArmor = 5f, Range = 2.2f, AttackRate = 1.20f, HitTiming = 0.34f, MoveSpeed = 4.95f, Los = 22f,
                Cost = new Resources(300, 650, 900, 220), TrainTime = 42f, AgeReq = 4, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_hero_tanzen", IconPath = "icons/unit_hero_tanzen.png", Scale = 1.44f, Radius = 0.80f,
                RegenPerSec = 3.8f, AuraRadius = 7.5f
            }.WithBonus(BonusTarget.Demon, 30f).WithBonus(BonusTarget.Infantry, 8f));

            SetU(new UnitStats
            {
                Kind = UnitKind.HeroYukihime, IsAltarHero = true, MaxCount = 1, HeroPrimaryAttr = HeroPrimaryAttr.Spirit,
                Name = "Юкихимэ · Княжна Мороза", NameEn = "Yukihime (Frost Empress)",
                Description = "Княжна вечной мерзлоты с ледяной нагинатой (Эпоха IV, макс. 2 разных Героя на клан). Замедляет и рассекает врагов вблизи, замораживает отряды навыками и усиливает урон по замороженным целям (+35% в Абсолютном Нуле). Не занимает места в населении.",
                DescriptionEn = "Empress of Permafrost wielding a frost naginata (Age IV, max 2 distinct Heroes per clan). Cleaves and chills nearby foes, freezes armies solid, and shatters brittle enemies (+35% damage taken during Absolute Zero). 0 population cost.",
                Hp = 760f, Attack = 44f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Hero | ArmorClass.Infantry,
                MeleeArmor = 5f, PierceArmor = 6f, Range = 2.0f, AttackRate = 1.15f, HitTiming = 0.34f, MoveSpeed = 5.10f, Los = 23f,
                Cost = new Resources(120, 340, 480, 100), TrainTime = 34f, AgeReq = 4, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_hero_yukihime", IconPath = "icons/unit_hero_yukihime.png", Scale = 1.32f, Radius = 0.68f,
                RegenPerSec = 4.2f, AuraRadius = 7.5f
            }.WithBonus(BonusTarget.Infantry, 10f).WithBonus(BonusTarget.Cavalry, 12f).WithBonus(BonusTarget.Demon, 14f));

            // ==================== 4 PLAYABLE DEMONS (1 POP EACH, CAP 15 -> 20) ====================
            SetU(new UnitStats
            {
                Kind = UnitKind.DemonAkuryo, MaxCount = 5, Name = "Злой Дух Акрё", NameEn = "Possessing Evil Spirit",
                Description = "Злобный дух (лимит: 5; +2 если карма Они выше 500). 1 раз вселяется во врага на 15с и заставляет бить своих; затем выживает сам. Не может вселяться в командиров, героев и демонов. Население: 1 слот.",
                DescriptionEn = "Malevolent spirit (cap: 5; +2 at Oni Karma > 500). Possesses an enemy once for 15s, turning them against allies, then survives. Cannot possess Commanders, Heroes, or Demons. Population: 1 slot.",
                Hp = 145f, Attack = 15f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Demon,
                MeleeArmor = 1f, PierceArmor = 2f, Range = 1.8f, AttackRate = 1.38f, HitTiming = 0.38f, MoveSpeed = 5.4f, Los = 16f,
                Cost = new Resources(0, 45, 145, 0), TrainTime = 24f, AgeReq = 1, TrainedAt = BuildingKind.DemonBarracks, PopCost = 1,
                ModelName = "demon_akuryo", IconPath = "icons/demon_akuryo.png", Scale = 1.15f, Radius = 0.52f
            });

            SetU(new UnitStats
            {
                Kind = UnitKind.DemonJorogumo, MaxCount = 5, Name = "Дзёрогумо", NameEn = "Spider-Demoness Jorogumo",
                Description = "Мутирует в женщину-паука (макс. 5; +2 если карма Они выше 500). Протыкает и отравляет до 5 целей, пожирает павших. Население: 1 слот.",
                DescriptionEn = "Mutates into a spider-demoness (cap: 5; +2 at Oni Karma > 500). Impales and poisons up to 5 targets and devours the fallen. Population: 1 slot.",
                Hp = 225f, Attack = 18f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Demon | ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 3.0f, AttackRate = 1.50f, HitTiming = 0.38f, MoveSpeed = 4.5f, Los = 16f,
                Cost = new Resources(0, 90, 145, 0), TrainTime = 27f, AgeReq = 1, TrainedAt = BuildingKind.DemonBarracks, PopCost = 1,
                ModelName = "demon_jorogumo", IconPath = "icons/demon_jorogumo.png", Scale = 1.0f, Radius = 0.58f
            }.WithBonus(BonusTarget.Infantry, 4f).WithBonus(BonusTarget.Archer, 4f));

            SetU(new UnitStats
            {
                Kind = UnitKind.DemonOndeko, MaxCount = 5, Name = "Ондэко · Танцор", NameEn = "Dancing Soul-Drain Demon Ondeko",
                Description = "Танцующий демон (макс. 5; +2 если карма Они выше 500). Заставляет до 3 врагов танцевать и высасывает души, крутясь с AoE ударами. Население: 1 слот.",
                DescriptionEn = "Dancing demon (cap: 5; +2 at Oni Karma > 500). Forces up to 3 enemies to dance while draining souls with spinning AoE strikes. Population: 1 slot.",
                Hp = 220f, Attack = 8f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Demon | ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 2.7f, AttackRate = 0.95f, HitTiming = 0.36f, MoveSpeed = 4.45f, Los = 16f,
                Cost = new Resources(30, 70, 150, 0), TrainTime = 26f, AgeReq = 1, TrainedAt = BuildingKind.DemonBarracks, PopCost = 1,
                ModelName = "demon_ondeko", IconPath = "icons/demon_ondeko.png", Scale = 1.18f, Radius = 0.58f
            });

            SetU(new UnitStats
            {
                Kind = UnitKind.DemonSuuiba, MaxCount = 5, Name = "Сууиба · Демон Крови", NameEn = "Blood-Magic Predator Suuiba",
                Description = "Кровожадный демон (макс. 5; +2 если карма Они выше 500). Прыгает в тыл на лучников и артиллерию, AoE удар кровью + 35% вампиризм. Обожает скот: ЕДИНСТВЕННЫЙ юнит, способный напрямую атаковать Бараньи повозки, а также может внезапно наброситься на ближайшего оленя и сожрать его (+45 HP). Население: 1 слот.",
                DescriptionEn = "Bloodthirsty demon (cap: 5; +2 at Oni Karma > 500). Leaps onto enemy archers and artillery with AoE blood cleave and 35% lifesteal. Loves livestock: the ONLY unit able to directly attack Trojan Ram Carts, and can spontaneously pounce on and devour nearby deer (+45 HP). Population: 1 slot.",
                Hp = 215f, Attack = 20f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Demon | ArmorClass.Cavalry,
                MeleeArmor = 2f, PierceArmor = 3f, Range = 2.0f, AttackRate = 1.25f, HitTiming = 0.36f, MoveSpeed = 6.9f, Los = 18f,
                Cost = new Resources(35, 85, 165, 0), TrainTime = 28f, AgeReq = 1, TrainedAt = BuildingKind.DemonBarracks, PopCost = 1,
                ModelName = "demon_suuiba", IconPath = "icons/demon_suuiba.png", Scale = 1.22f, Radius = 0.56f
            }.WithBonus(BonusTarget.Archer, 10f).WithBonus(BonusTarget.Siege, 12f));

            // ==================== SUMMONS & NEUTRAL/QUEST UNITS ====================
            SetU(new UnitStats
            {
                Kind = UnitKind.KansaiDragon, Name = "Дракон Кансай", NameEn = "Dragon Kansai (Unleashed)",
                Description = "Освобождённый на 12 секунд японский дракон Широ. Парит над преградами и жжёт врагов сплеш-огнём.",
                DescriptionEn = "Shiro's Japanese dragon unleashed for 12s. Soars over terrain and scorches foes with splash fire.",
                Hp = 340f, Attack = 44f, DamageType = DamageType.Spirit, ArmorClasses = ArmorClass.Hero,
                MeleeArmor = 3f, PierceArmor = 3f, Range = 4.8f, AttackRate = 1.25f, HitTiming = 0.35f, MoveSpeed = 6.4f, Los = 22f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_hero_shiro", IconPath = "icons/skill_dragon_split.png", Scale = 1.02f, Radius = 1.05f,
                ProjectileKind = ProjectileKind.DragonFireball, ProjectileSpeed = 19.5f, SplashRadius = 2.5f
            }.WithBonus(BonusTarget.Infantry, 8f).WithBonus(BonusTarget.Building, 12f));

            SetU(new UnitStats
            {
                Kind = UnitKind.TerracottaWarrior, Name = "Терракотовый воин", NameEn = "Terracotta Warrior",
                Description = "Древний глиняный воин, призванный из недр земли ордой Демона Онидзюцу.",
                DescriptionEn = "Ancient clay warrior raised from the earth by Demon Onijutsu's Terracotta Horde.",
                Hp = 76f, Attack = 10f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 1.15f, AttackRate = 1.35f, HitTiming = 0.35f, MoveSpeed = 4.85f, Los = 14f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.HeroAltar, PopCost = 0,
                ModelName = "unit_terracotta_warrior", IconPath = "icons/unit_terracotta_warrior.png", Scale = 1.08f, Radius = 0.44f
            }.WithBonus(BonusTarget.Infantry, 2f).WithBonus(BonusTarget.Archer, 3f));

            SetU(new UnitStats
            {
                Kind = UnitKind.QuestSamurai, Name = "Самурай-хозяин усадьбы", NameEn = "Homestead Samurai (Quest)",
                Description = "Благородный самурай у своего дома. Помогите спасти его жену из лап разбойников.",
                DescriptionEn = "Noble samurai defending his homestead. Help rescue his captive wife from bandits.",
                Hp = 420f, Attack = 28f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Hero | ArmorClass.Infantry,
                MeleeArmor = 5f, PierceArmor = 4f, Range = 1.5f, AttackRate = 1.25f, HitTiming = 0.35f, MoveSpeed = 4.9f, Los = 16f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.Dojo, PopCost = 0,
                ModelName = "unit_samurai", IconPath = "icons/unit_samurai.png", Scale = 1.24f, Radius = 0.62f
            }.WithBonus(BonusTarget.Infantry, 6f).WithBonus(BonusTarget.Cavalry, 6f));

            SetU(new UnitStats
            {
                Kind = UnitKind.QuestWife, Name = "Жена самурая (Пленница)", NameEn = "Captive Wife (Quest)",
                Description = "Похищенная бандитами жена самурая.",
                DescriptionEn = "Samurai's wife abducted by bandits.",
                Hp = 155f, Attack = 0f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Villager,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 1.0f, AttackRate = 2.0f, HitTiming = 0.4f, MoveSpeed = 4.35f, Los = 12f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.TownCenter, PopCost = 0,
                ModelName = "unit_villager", IconPath = "icons/unit_villager.png", Scale = 1.05f, Radius = 0.44f
            });

            SetU(new UnitStats
            {
                Kind = UnitKind.BanditRaider, Name = "Разбойник-ронин", NameEn = "Bandit Ronin",
                Description = "Разбойник из шайки похитителей.",
                DescriptionEn = "Outlaw ronin from the bandit gang.",
                Hp = 105f, Attack = 12f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Infantry,
                MeleeArmor = 2f, PierceArmor = 1f, Range = 1.2f, AttackRate = 1.45f, HitTiming = 0.36f, MoveSpeed = 4.3f, Los = 14f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.Dojo, PopCost = 0,
                ModelName = "unit_ashigaru", IconPath = "icons/unit_ashigaru.png", Scale = 1.08f, Radius = 0.46f
            });

            SetU(new UnitStats
            {
                Kind = UnitKind.EdoiaVillager, Name = "Житель племени Эдуя", NameEn = "Edoia Pacifist (Sunmo Shield)",
                Description = "Убеждённый пацифист племени Эдуя. Богиня Суньмо даровала им нерушимый щит от любых атак, но кочевники Шумоны постоянно нападают на их земли.",
                DescriptionEn = "Pacifist of the Edoia tribe. Protected by Goddess Sunmo's unbreakable shield, yet constantly raided by Shumon steppe riders.",
                Hp = 9999f, Attack = 0f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Villager,
                MeleeArmor = 99f, PierceArmor = 99f, Range = 1.0f, AttackRate = 2.0f, HitTiming = 0.4f, MoveSpeed = 3.4f, Los = 12f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.TownCenter, PopCost = 0,
                ModelName = "unit_sohei", IconPath = "icons/unit_sohei.png", Scale = 1.06f, Radius = 0.46f
            });

            SetU(new UnitStats
            {
                Kind = UnitKind.ShumonRider, Name = "Всадник-кочевник Шумонов", NameEn = "Shumon Steppe Raider",
                Description = "Конный кочевник Шумонов (+12 против кавалерии).",
                DescriptionEn = "Mounted Shumon steppe raider (+12 vs Cavalry).",
                Hp = 150f, Attack = 15f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Cavalry,
                MeleeArmor = 2f, PierceArmor = 2f, Range = 1.4f, AttackRate = 1.38f, HitTiming = 0.36f, MoveSpeed = 5.95f, Los = 17f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.Stable, PopCost = 0,
                ModelName = "unit_cavalry", IconPath = "icons/unit_cavalry.png", Scale = 1.24f, Radius = 0.72f
            }.WithBonus(BonusTarget.Cavalry, 12f).WithBonus(BonusTarget.Villager, 6f));

            SetU(new UnitStats
            {
                Kind = UnitKind.PeacefulPeasant, Name = "Мирный житель · 農民", NameEn = "Peaceful Valley Peasant",
                Description = "Миролюбивый крестьянин долины.",
                DescriptionEn = "Peaceful valley villager.",
                Hp = 45f, Attack = 0f, DamageType = DamageType.Melee, ArmorClasses = ArmorClass.Infantry | ArmorClass.Villager,
                Range = 0f, AttackRate = 99f, HitTiming = 0.45f, MoveSpeed = 3.05f, Los = 10f,
                Cost = default, TrainTime = 1f, AgeReq = 1, TrainedAt = BuildingKind.TownCenter, PopCost = 0,
                ModelName = "unit_villager", IconPath = "icons/unit_villager.png", Scale = 1.0f, Radius = 0.44f
            });
        }

        private static void SetB(BuildingStats b) => Buildings[(int)b.Kind] = b;

        private static void InitBuildings()
        {
            SetB(new BuildingStats
            {
                Kind = BuildingKind.TownCenter, Name = "Главная усадьба", NameEn = "Town Center (Yashiki)",
                Description = "Сердце владения клана. Принимает все ресурсы, обучает крестьян, открывает эпохи и укрывает гарнизон. Лимит: 1 в I эпохе, до 2 со II эпохи, до 3 в IV эпохе.",
                DescriptionEn = "Heart of the clan domain. Drops off all resources, trains villagers, advances Ages, and shelters garrison. Cap: 1 in Age I, 2 in Age II, 3 in Age IV.",
                Hp = 2400f, MeleeArmor = 3f, PierceArmor = 6f, FootprintRadius = 3.45f, GridW = 3, GridH = 3,
                Cost = new Resources(275, 0, 0, 100), BuildTime = 85f, AgeReq = 1, PopProvide = 8,
                Attack = 6f, Range = 18.5f, AttackRate = 2.0f, ArrowCount = 3, GarrisonCap = 15,
                DropoffKinds = new[] { ResourceKind.Wood, ResourceKind.Food, ResourceKind.Gold, ResourceKind.Stone },
                TrainableUnits = new[] { UnitKind.Villager },
                ResearchableTechs = new[] { TechId.StrawSandals, TechId.TcVillageWatch, TechId.TcClanBanner, TechId.TcImperialEdict },
                ModelKey = "tc", ModelName = "bldg_jp_tc", IconPath = "icons/bldg_jp_tc.png", DecalRadius = 4.9f, Los = 20f, SpiritRate = 0.08f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.House, Name = "Дом минка", NameEn = "Minka House",
                Description = "Увеличивает лимит населения на +5.",
                DescriptionEn = "Increases population limit by +5.",
                Hp = 550f, MeleeArmor = 0f, PierceArmor = 7f, FootprintRadius = 2.1f, GridW = 2, GridH = 2,
                Cost = new Resources(25, 0, 0, 0), BuildTime = 18f, AgeReq = 1, PopProvide = 5,
                ResearchableTechs = new[] { TechId.HouseHearth, TechId.HouseTatami, TechId.HouseTileRoof, TechId.HouseClanQuarter },
                ModelKey = "house", ModelName = "bldg_jp_house", IconPath = "icons/bldg_jp_house.png", DecalRadius = 3.0f, Los = 10f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Mill, Name = "Рисовый амбар", NameEn = "Granary (Kura)",
                Description = "Пункт приёма пищи.",
                DescriptionEn = "Food drop-off point.",
                Hp = 600f, MeleeArmor = 0f, PierceArmor = 7f, FootprintRadius = 2.2f, GridW = 2, GridH = 2,
                Cost = new Resources(100, 0, 0, 0), BuildTime = 26f, AgeReq = 1,
                DropoffKinds = new[] { ResourceKind.Food },
                ResearchableTechs = new[] { TechId.MillIrrigation, TechId.MillTerracePaddy, TechId.MillWaterwheel, TechId.MillImperialGranary },
                ModelKey = "mill", ModelName = "bldg_jp_mill", IconPath = "icons/bldg_jp_mill.png", DecalRadius = 3.2f, Los = 12f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.LumberCamp, Name = "Лесопилка", NameEn = "Lumber Camp",
                Description = "Пункт приёма древесины и бамбука.",
                DescriptionEn = "Wood and bamboo drop-off point.",
                Hp = 600f, MeleeArmor = 0f, PierceArmor = 7f, FootprintRadius = 2.2f, GridW = 2, GridH = 2,
                Cost = new Resources(100, 0, 0, 0), BuildTime = 26f, AgeReq = 1,
                DropoffKinds = new[] { ResourceKind.Wood },
                ResearchableTechs = new[] { TechId.LumberIronHatchet, TechId.BambooForestry, TechId.LumberSawmill, TechId.LumberCedarGuild },
                ModelKey = "lumber", ModelName = "bldg_jp_lumber", IconPath = "icons/bldg_jp_lumber.png", DecalRadius = 3.2f, Los = 12f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.MiningCamp, Name = "Лагерь рудокопов", NameEn = "Mining Camp",
                Description = "Пункт приёма золота и камня.",
                DescriptionEn = "Gold and stone drop-off point.",
                Hp = 600f, MeleeArmor = 0f, PierceArmor = 7f, FootprintRadius = 2.2f, GridW = 2, GridH = 2,
                Cost = new Resources(100, 0, 0, 0), BuildTime = 26f, AgeReq = 1,
                DropoffKinds = new[] { ResourceKind.Gold, ResourceKind.Stone },
                ResearchableTechs = new[] { TechId.MiningIronPicks, TechId.MiningGoldSluice, TechId.MiningQuarryChisels, TechId.MiningDeepShafts },
                ModelKey = "mining", ModelName = "bldg_jp_mining", IconPath = "icons/bldg_jp_mining.png", DecalRadius = 3.2f, Los = 12f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Farm, Name = "Рисовое поле", NameEn = "Rice Paddy",
                Description = "Плодородная рисовая чека. Обрабатывается одним крестьянином.",
                DescriptionEn = "Fertile rice paddy. Worked by one villager.",
                Hp = 400f, FootprintRadius = 2.3f, GridW = 3, GridH = 3,
                Cost = new Resources(60, 0, 0, 0), BuildTime = 14f, AgeReq = 1,
                ResearchableTechs = new[] { TechId.FarmSeedSelection, TechId.FarmFertilizer, TechId.FarmDoubleCrop, TechId.FarmGoldenHarvest },
                ModelKey = "farm", ModelName = "bldg_jp_farm", IconPath = "icons/bldg_jp_farm.png", DecalRadius = 2.8f, Los = 6f,
                IsFarm = true, FarmFoodAmount = 300f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Dojo, Name = "Додзё", NameEn = "Dojo",
                Description = "Школа воинского мастерства. Обучает асигару, самураев, синоби и тэппо.",
                DescriptionEn = "Martial training hall. Trains Ashigaru, Samurai, Shinobi, and Teppo.",
                Hp = 1250f, MeleeArmor = 1f, PierceArmor = 8f, FootprintRadius = 3.1f, GridW = 3, GridH = 3,
                Cost = new Resources(175, 0, 0, 0), BuildTime = 38f, AgeReq = 1, GarrisonCap = 10,
                TrainableUnits = new[] { UnitKind.Ashigaru, UnitKind.Samurai, UnitKind.Shinobi, UnitKind.Teppo, UnitKind.TokugawaHatamoto, UnitKind.IgaJonin },
                ResearchableTechs = new[] { TechId.DojoYariDrills, TechId.DojoKendoStance, TechId.Bushido, TechId.NinjaArts, TechId.DojoMasterSwordsmen },
                ModelKey = "dojo", ModelName = "bldg_jp_dojo", IconPath = "icons/bldg_jp_dojo.png", DecalRadius = 4.3f, Los = 14f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Archery, Name = "Стрельбище Кюдзё", NameEn = "Archery Dojo",
                Description = "Тренирует лучников юми и аркебузиров тэппо.",
                DescriptionEn = "Trains Yumi Archers and Teppo Arquebusiers.",
                Hp = 1200f, MeleeArmor = 1f, PierceArmor = 8f, FootprintRadius = 3.1f, GridW = 3, GridH = 3,
                Cost = new Resources(175, 0, 0, 0), BuildTime = 40f, AgeReq = 2, GarrisonCap = 10,
                TrainableUnits = new[] { UnitKind.Yumi, UnitKind.Teppo, UnitKind.OdaTanegashima },
                ResearchableTechs = new[] { TechId.ArcheryBambooFletching, TechId.ArcheryFireArrows, TechId.TeppoDrills },
                ModelKey = "archery", ModelName = "bldg_jp_archery", IconPath = "icons/bldg_jp_archery.png", DecalRadius = 4.3f, Los = 14f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Stable, Name = "Конюшня Умая", NameEn = "Stable (Umaya)",
                Description = "Готовит конных самураев и Акадзонаэ.",
                DescriptionEn = "Trains Kiba Samurai Cavalry and Akazonae.",
                Hp = 1250f, MeleeArmor = 1f, PierceArmor = 8f, FootprintRadius = 3.2f, GridW = 3, GridH = 3,
                Cost = new Resources(175, 0, 0, 0), BuildTime = 42f, AgeReq = 2, GarrisonCap = 10,
                TrainableUnits = new[] { UnitKind.Cavalry, UnitKind.TakedaAkazonae },
                ResearchableTechs = new[] { TechId.TakedaSteeds, TechId.StableBarding, TechId.StableShockCharge },
                ModelKey = "stable", ModelName = "bldg_jp_stable", IconPath = "icons/bldg_jp_stable.png", DecalRadius = 4.4f, Los = 14f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Forge, Name = "Кузница Кадзия", NameEn = "Swordsmith Forge",
                Description = "Ковка клинков из стали тамахаганэ и доспехов о-ёрой.",
                DescriptionEn = "Forges tamahagane steel blades and o-yoroi armor.",
                Hp = 1100f, MeleeArmor = 1f, PierceArmor = 8f, FootprintRadius = 2.9f, GridW = 3, GridH = 3,
                Cost = new Resources(150, 0, 0, 0), BuildTime = 34f, AgeReq = 2,
                ResearchableTechs = new[] { TechId.Tamahagane, TechId.OyoroiArmor, TechId.YumiArchery, TechId.ForgeFoldedSteel, TechId.ForgeToseiGusoku },
                ModelKey = "forge", ModelName = "bldg_jp_forge", IconPath = "icons/bldg_jp_forge.png", DecalRadius = 4.0f, Los = 12f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Shrine, Name = "Святилище Дзиндзя", NameEn = "Shinto Shrine",
                Description = "Накапливает Дух, исцеляет союзников и обучает монахов сохэев.",
                DescriptionEn = "Generates Spirit, heals nearby allies, and trains Sohei Warrior Monks.",
                Hp = 1350f, MeleeArmor = 2f, PierceArmor = 8f, FootprintRadius = 3.3f, GridW = 3, GridH = 3,
                Cost = new Resources(160, 0, 90, 0), BuildTime = 42f, AgeReq = 2, GarrisonCap = 8,
                TrainableUnits = new[] { UnitKind.Sohei, UnitKind.UesugiYamabushi },
                ResearchableTechs = new[] { TechId.ShrinePurification, TechId.ShintoBlessing, TechId.ShrineCelestialGrace },
                ModelKey = "shrine", ModelName = "bldg_jp_shrine", IconPath = "icons/bldg_jp_shrine.png", DecalRadius = 4.6f, Los = 16f,
                SpiritRate = 0.55f, HealRadius = 11f, HealRate = 2.8f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Market, Name = "Рынок Итиба", NameEn = "Market (Ichiba)",
                Description = "Торговая площадь для обмена ресурсов на золото и отправки дани союзникам (Рынок должен быть построен у обоих союзников).",
                DescriptionEn = "Trading square to exchange resources for gold and send resource tributes to allies (both allies must have a Market).",
                Hp = 1100f, MeleeArmor = 1f, PierceArmor = 8f, FootprintRadius = 3.4f, GridW = 4, GridH = 4,
                Cost = new Resources(175, 0, 0, 0), BuildTime = 42f, AgeReq = 2,
                ResearchableTechs = new[] { TechId.MarketCaravans, TechId.MarketZaGuilds, TechId.MarketShogunMint },
                ModelKey = "market", ModelName = "bldg_jp_market", IconPath = "icons/bldg_jp_market.png", DecalRadius = 4.8f, Los = 14f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.WatchTower, Name = "Дозорная ягура", NameEn = "Yagura Watch Tower",
                Description = "Дозорная башня, обстреливающая врагов на подступах.",
                DescriptionEn = "Watchtower firing arrows at approaching enemies.",
                Hp = 1100f, MeleeArmor = 2f, PierceArmor = 8f, FootprintRadius = 1.8f, GridW = 2, GridH = 2,
                Cost = new Resources(25, 0, 0, 125), BuildTime = 42f, AgeReq = 2,
                Attack = 8f, Range = 19f, MinRange = 2.5f, AttackRate = 1.75f, ArrowCount = 1, GarrisonCap = 5,
                ResearchableTechs = new[] { TechId.TowerWatchfire, TechId.TowerStoneBase, TechId.TowerMatchlockPosts },
                ModelKey = "tower", ModelName = "bldg_jp_tower", IconPath = "icons/bldg_jp_tower.png", DecalRadius = 2.6f, Los = 24f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Wall, Name = "Стена Исигаки", NameEn = "Ishigaki Wall",
                Description = "Каменная кладка исигаки, сдерживающая набеги.",
                DescriptionEn = "Stonework rampart holding back enemy raids.",
                Hp = 1900f, MeleeArmor = 4f, PierceArmor = 10f, FootprintRadius = 1.4f, GridW = 1, GridH = 1,
                Cost = new Resources(0, 0, 0, 10), BuildTime = 10f, AgeReq = 1,
                ResearchableTechs = new[] { TechId.WallPlasterCoat, TechId.WallFortifiedIshigaki, TechId.WallShogunBastion },
                ModelKey = "wall", ModelName = "bldg_jp_wall", IconPath = "icons/bldg_jp_wall.png", DecalRadius = 1.8f, Los = 8f, IsWall = true
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Gate, Name = "Крепостные ворота", NameEn = "Castle Gate (Yagura-mon)",
                Description = "Автоматически открываются перед своими войсками и блокируют врагов; можно запереть вручную.",
                DescriptionEn = "Opens automatically for allied troops and blocks foes; can be locked manually.",
                Hp = 1650f, MeleeArmor = 4f, PierceArmor = 9f, FootprintRadius = 1.95f, GridW = 2, GridH = 2,
                Cost = new Resources(30, 0, 0, 45), BuildTime = 18f, AgeReq = 1,
                ModelKey = "gate", ModelName = "bldg_jp_gate", IconPath = "icons/bldg_jp_gate.png", DecalRadius = 2.8f, Los = 10f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.Castle, Name = "Замок Сёгуна", NameEn = "Shogunate Castle (Shiro)",
                Description = "Многоярусный замок тэнсюкаку. Обстреливает врагов, обучает Даймё и элиту клана.",
                DescriptionEn = "Multi-tiered tenshukaku fortress. Fires on enemies and trains Daimyo and clan elites.",
                Hp = 5000f, MeleeArmor = 8f, PierceArmor = 11f, FootprintRadius = 4.8f, GridW = 4, GridH = 4,
                Cost = new Resources(0, 0, 0, 650), BuildTime = 115f, AgeReq = 3, PopProvide = 20,
                Attack = 13f, Range = 22f, MinRange = 3.0f, AttackRate = 1.45f, ArrowCount = 4, GarrisonCap = 20,
                TrainableUnits = new[]
                {
                    UnitKind.Daimyo, UnitKind.OdaTanegashima, UnitKind.TakedaAkazonae,
                    UnitKind.TokugawaHatamoto, UnitKind.IgaJonin, UnitKind.UesugiYamabushi
                },
                ResearchableTechs = new[] { TechId.StoneBase, TechId.CastleArchers },
                ModelKey = "castle", ModelName = "bldg_jp_castle", IconPath = "icons/bldg_jp_castle.png", DecalRadius = 6.5f, Los = 26f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.SiegeWorkshop, Name = "Осадная Мастерская", NameEn = "Siege Workshop",
                Description = "Осадный арсенал (攻城工房). Строит только осадные орудия: Бараньи повозки и Драконьи пушки Одзуцу.",
                DescriptionEn = "Siege arsenal (攻城工房). Trains siege units exclusively: Trojan Ram Carts and Imperial Dragon Cannons.",
                Hp = 1500f, MeleeArmor = 2f, PierceArmor = 8f, FootprintRadius = 3.5f, GridW = 3, GridH = 3,
                Cost = new Resources(220, 0, 80, 40), BuildTime = 46f, AgeReq = 3, GarrisonCap = 6,
                TrainableUnits = new[] { UnitKind.RamBombCart, UnitKind.Ozutsu },
                ResearchableTechs = new[] { TechId.CastleSiegeEngineers },
                ModelKey = "siege_workshop", ModelName = "bldg_jp_siege_workshop", IconPath = "icons/bldg_jp_siege_workshop.png", DecalRadius = 4.6f, Los = 14f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.HeroAltar, Name = "Алтарь Героев", NameEn = "Altar of Heroes (Eiyu-den)",
                Description = "Священное капище призыва легендарных Героев клана (макс. 2 Героя на клан; эпохи II–IV).",
                DescriptionEn = "Sacred sanctuary to summon legendary Clan Heroes (max 2 Heroes per clan; Ages II–IV).",
                Hp = 1850f, MeleeArmor = 4f, PierceArmor = 9f, FootprintRadius = 3.4f, GridW = 3, GridH = 3,
                Cost = new Resources(180, 0, 80, 120), BuildTime = 48f, AgeReq = 2,
                TrainableUnits = new[] { UnitKind.HeroShiro, UnitKind.HeroDzumamoto, UnitKind.HeroOnijutsu, UnitKind.HeroTanzen, UnitKind.HeroYukihime },
                ResearchableTechs = new[] { TechId.HeroVitality1, TechId.HeroMastery1, TechId.HeroAscension2 },
                ModelKey = "hero_altar", ModelName = "bldg_jp_hero_altar", IconPath = "icons/bldg_jp_hero_altar.png", DecalRadius = 4.8f, Los = 18f,
                SpiritRate = 0.28f, HealRadius = 9.0f, HealRate = 2.5f
            });

            SetB(new BuildingStats
            {
                Kind = BuildingKind.DemonBarracks, Name = "Казармы Демонов", NameEn = "Demon Barracks (Oni-Heisha)",
                Description = "Проклятая обитель ёкаев. Открывается при карме Демона Они >= 200. Обучает 4 уникальных демонов.",
                DescriptionEn = "Cursed yokai sanctum unlocked at Oni Karma >= 200. Trains 4 unique demons.",
                Hp = 1550f, MeleeArmor = 3f, PierceArmor = 7f, FootprintRadius = 3.1f, GridW = 3, GridH = 3,
                Cost = new Resources(175, 0, 90, 85), BuildTime = 36f, AgeReq = 1, RequiredOniKarma = 200f, GarrisonCap = 10,
                TrainableUnits = new[] { UnitKind.DemonAkuryo, UnitKind.DemonJorogumo, UnitKind.DemonOndeko, UnitKind.DemonSuuiba },
                ModelKey = "demon_barracks", ModelName = "bldg_jp_demon_barracks", IconPath = "icons/bldg_jp_demon_barracks.png", DecalRadius = 4.5f, Los = 16f
            });
        }

        private static void InitAgeTechs()
        {
            AgeTechs[(int)AgeTechId.AgeHeian] = new AgeTechDef
            {
                Id = AgeTechId.AgeHeian, TargetAge = 2, ReqAge = 1, MinPopulation = 10,
                Name = "Эпоха Хэйан", NameEn = "Heian Era", Kanji = "平安",
                Description = "Переход во II эпоху. Открывает стрельбище, конюшню, кузницу, святилище, рынок, башни, стены и самураев.",
                DescriptionEn = "Advance to Age II. Unlocks Archery Range, Stable, Forge, Shrine, Market, Towers, Walls, and Samurai.",
                Cost = new Resources(300, 800, 150, 0), ResearchTime = 55f, IconPath = "icons/age_heian.png"
            };
            AgeTechs[(int)AgeTechId.AgeKamakura] = new AgeTechDef
            {
                Id = AgeTechId.AgeKamakura, TargetAge = 3, ReqAge = 2, MinPopulation = 16,
                Name = "Эпоха Камакура", NameEn = "Kamakura Era", Kanji = "鎌倉",
                Description = "Переход в III эпоху. Открывает Замок Сёгуна, Даймё, синоби, сохэев и элитные отряды кланов.",
                DescriptionEn = "Advance to Age III. Unlocks Shogunate Castle, Daimyo, Shinobi, Sohei, and unique clan elites.",
                Cost = new Resources(500, 1400, 700, 200), ResearchTime = 75f, IconPath = "icons/age_kamakura.png"
            };
            AgeTechs[(int)AgeTechId.AgeSengoku] = new AgeTechDef
            {
                Id = AgeTechId.AgeSengoku, TargetAge = 4, ReqAge = 3, MinPopulation = 24,
                Name = "Эпоха Сэнгоку", NameEn = "Sengoku Era", Kanji = "戦国",
                Description = "Переход в IV эпоху. Открывает аркебузиров Тэппо и осадные орудия Одзуцу.",
                DescriptionEn = "Advance to Age IV. Unlocks Teppo Arquebusiers and Imperial Dragon Cannons.",
                Cost = new Resources(800, 2200, 1500, 600), ResearchTime = 95f, IconPath = "icons/age_sengoku.png"
            };
        }

        private static void SetT(TechDef t) => Techs[(int)t.Id] = t;

        private static void InitTechs()
        {
            SetT(new TechDef { Id = TechId.StrawSandals, Name = "Плетёные варадзи", NameEn = "Straw Sandals", Description = "+15 HP, +1/+2 броня, +12% скорость крестьян.", DescriptionEn = "+15 HP, +1/+2 armor, +12% villager speed.", Cost = new Resources(0, 50, 40, 0), ResearchTime = 20f, AgeReq = 1, ResearchedAt = BuildingKind.TownCenter, IconPath = "icons/tech_straw_sandals.png", Effects = new TechEffects { VillagerHpBonus = 15f, VillagerMeleeArmorBonus = 1f, VillagerPierceArmorBonus = 2f, VillagerMoveMultiplier = 1.12f } });
            SetT(new TechDef { Id = TechId.TcVillageWatch, Name = "Дозорные колокола", NameEn = "Village Watch Bells", Description = "+4 обзор зданий, +4 ноша крестьян.", DescriptionEn = "+4 building LOS, +4 villager carry.", Cost = new Resources(80, 90, 0, 0), ResearchTime = 22f, AgeReq = 2, ResearchedAt = BuildingKind.TownCenter, IconPath = "icons/tech_house_lantern.png", Effects = new TechEffects { BuildingLosBonus = 4f, VillagerCarryBonus = 4f } });
            SetT(new TechDef { Id = TechId.TcClanBanner, Name = "Знамя клана", NameEn = "Clan Mobilization Banner", Description = "+18% скорость обучения, +1 стрела усадьбе.", DescriptionEn = "+18% training speed, +1 TC arrow.", Cost = new Resources(100, 140, 100, 0), ResearchTime = 28f, AgeReq = 3, ResearchedAt = BuildingKind.TownCenter, IconPath = "icons/tech_bushido.png", Effects = new TechEffects { TrainSpeedMultiplier = 1.18f, TcExtraArrows = 1 } });
            SetT(new TechDef { Id = TechId.TcImperialEdict, Name = "Эдикт Сёгуната", NameEn = "Shogunate Imperial Edict", Description = "+30% Дух, +15% скорость обучения, +15% HP зданий.", DescriptionEn = "+30% Spirit gen, +15% train speed, +15% building HP.", Cost = new Resources(150, 220, 200, 100), ResearchTime = 34f, AgeReq = 4, ResearchedAt = BuildingKind.TownCenter, IconPath = "icons/age_sengoku.png", Effects = new TechEffects { SpiritGenMultiplier = 1.3f, TrainSpeedMultiplier = 1.15f, BuildingHpMultiplier = 1.15f } });

            SetT(new TechDef { Id = TechId.HouseHearth, Name = "Очаг Ирори", NameEn = "Irori Warm Hearth", Description = "+20% HP домов, +8% сбор ресурсов.", DescriptionEn = "+20% house HP, +8% all gather rates.", Cost = new Resources(45, 45, 0, 0), ResearchTime = 18f, AgeReq = 1, ResearchedAt = BuildingKind.House, IconPath = "icons/tech_house_lantern.png", Effects = new TechEffects { HouseHpMultiplier = 1.2f, AllGatherMultiplier = 1.08f } });
            SetT(new TechDef { Id = TechId.HouseTatami, Name = "Покои с татами", NameEn = "Tatami Chambers", Description = "+2 лимит населения с каждого дома.", DescriptionEn = "+2 pop cap per house.", Cost = new Resources(90, 80, 40, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.House, IconPath = "icons/age_heian.png", Effects = new TechEffects { HousePopBonus = 2 } });
            SetT(new TechDef { Id = TechId.HouseTileRoof, Name = "Черепица Кавара", NameEn = "Kawara Tile Roofs", Description = "+25% HP и +1/+3 броня домов.", DescriptionEn = "+25% house HP and +1/+3 armor.", Cost = new Resources(80, 0, 60, 70), ResearchTime = 26f, AgeReq = 3, ResearchedAt = BuildingKind.House, IconPath = "icons/tech_stone_base.png", Effects = new TechEffects { HouseHpMultiplier = 1.25f, HouseMeleeArmorBonus = 1f, HousePierceArmorBonus = 3f } });
            SetT(new TechDef { Id = TechId.HouseClanQuarter, Name = "Квартал вассалов", NameEn = "Vassal Samurai Quarters", Description = "+2 лимит с дома, +6% скорость армии.", DescriptionEn = "+2 pop cap per house, +6% army speed.", Cost = new Resources(140, 120, 120, 60), ResearchTime = 30f, AgeReq = 4, ResearchedAt = BuildingKind.House, IconPath = "icons/age_sengoku.png", Effects = new TechEffects { HousePopBonus = 2, AllCombatMoveMultiplier = 1.06f } });

            SetT(new TechDef { Id = TechId.MillIrrigation, Name = "Оросительные каналы", NameEn = "Irrigation Channels", Description = "+14% сбор пищи.", DescriptionEn = "+14% food gathering.", Cost = new Resources(55, 40, 0, 0), ResearchTime = 18f, AgeReq = 1, ResearchedAt = BuildingKind.Mill, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FoodGatherMultiplier = 1.14f } });
            SetT(new TechDef { Id = TechId.MillTerracePaddy, Name = "Террасные чеки", NameEn = "Terraced Paddies", Description = "+80 рис на полях, +12% сбор пищи.", DescriptionEn = "+80 rice per paddy, +12% food gathering.", Cost = new Resources(90, 80, 30, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.Mill, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FarmFoodBonus = 80f, FoodGatherMultiplier = 1.12f } });
            SetT(new TechDef { Id = TechId.MillWaterwheel, Name = "Водяная мельница", NameEn = "River Waterwheel", Description = "+16% сбор пищи, +4 ноша крестьян.", DescriptionEn = "+16% food gathering, +4 villager carry.", Cost = new Resources(130, 110, 70, 0), ResearchTime = 28f, AgeReq = 3, ResearchedAt = BuildingKind.Mill, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FoodGatherMultiplier = 1.16f, VillagerCarryBonus = 4f } });
            SetT(new TechDef { Id = TechId.MillImperialGranary, Name = "Амбары Сёгуна", NameEn = "Imperial Rice Granaries", Description = "+20% сбор пищи, +120 рис на полях.", DescriptionEn = "+20% food gathering, +120 rice per paddy.", Cost = new Resources(160, 150, 120, 40), ResearchTime = 32f, AgeReq = 4, ResearchedAt = BuildingKind.Mill, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FoodGatherMultiplier = 1.2f, FarmFoodBonus = 120f } });

            SetT(new TechDef { Id = TechId.LumberIronHatchet, Name = "Кованые топоры", NameEn = "Forged Woodcutter Axes", Description = "+14% вырубка леса.", DescriptionEn = "+14% wood chopping.", Cost = new Resources(40, 60, 0, 0), ResearchTime = 18f, AgeReq = 1, ResearchedAt = BuildingKind.LumberCamp, IconPath = "icons/tech_bamboo_forestry.png", Effects = new TechEffects { WoodGatherMultiplier = 1.14f } });
            SetT(new TechDef { Id = TechId.BambooForestry, Name = "Заготовка бамбука", NameEn = "Bamboo Forestry", Description = "+20% вырубка леса.", DescriptionEn = "+20% wood chopping.", Cost = new Resources(50, 100, 0, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.LumberCamp, IconPath = "icons/tech_bamboo_forestry.png", Effects = new TechEffects { WoodGatherMultiplier = 1.2f } });
            SetT(new TechDef { Id = TechId.LumberSawmill, Name = "Пилы Нокогири", NameEn = "Nokogiri Pull-Saws", Description = "+18% вырубка, +3 ноша крестьян.", DescriptionEn = "+18% wood chopping, +3 villager carry.", Cost = new Resources(90, 120, 60, 0), ResearchTime = 28f, AgeReq = 3, ResearchedAt = BuildingKind.LumberCamp, IconPath = "icons/tech_bamboo_forestry.png", Effects = new TechEffects { WoodGatherMultiplier = 1.18f, VillagerCarryBonus = 3f } });
            SetT(new TechDef { Id = TechId.LumberCedarGuild, Name = "Гильдия кедра Суги", NameEn = "Sugi Cedar Timber Guild", Description = "+22% вырубка, -12% стоимость дерева на здания.", DescriptionEn = "+22% wood chopping, -12% building wood cost.", Cost = new Resources(120, 160, 120, 0), ResearchTime = 32f, AgeReq = 4, ResearchedAt = BuildingKind.LumberCamp, IconPath = "icons/tech_bamboo_forestry.png", Effects = new TechEffects { WoodGatherMultiplier = 1.22f, WoodBuildingDiscount = 0.12f } });

            SetT(new TechDef { Id = TechId.MiningIronPicks, Name = "Железные кирки", NameEn = "Iron Mining Picks", Description = "+15% добыча золота и камня.", DescriptionEn = "+15% gold and stone mining.", Cost = new Resources(55, 55, 0, 0), ResearchTime = 20f, AgeReq = 1, ResearchedAt = BuildingKind.MiningCamp, IconPath = "icons/tech_mining_pick.png", Effects = new TechEffects { GoldGatherMultiplier = 1.15f, StoneGatherMultiplier = 1.15f } });
            SetT(new TechDef { Id = TechId.MiningGoldSluice, Name = "Промывка золота", NameEn = "Sado Gold Sluicing", Description = "+20% добыча золота.", DescriptionEn = "+20% gold mining.", Cost = new Resources(85, 95, 40, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.MiningCamp, IconPath = "icons/tech_market_koban.png", Effects = new TechEffects { GoldGatherMultiplier = 1.2f } });
            SetT(new TechDef { Id = TechId.MiningQuarryChisels, Name = "Каменотёсы Исигаки", NameEn = "Ishigaki Stone Chisels", Description = "+24% добыча камня.", DescriptionEn = "+24% stone quarrying.", Cost = new Resources(100, 110, 70, 0), ResearchTime = 26f, AgeReq = 3, ResearchedAt = BuildingKind.MiningCamp, IconPath = "icons/tech_stone_base.png", Effects = new TechEffects { StoneGatherMultiplier = 1.24f } });
            SetT(new TechDef { Id = TechId.MiningDeepShafts, Name = "Глубокие рудники Садо", NameEn = "Deep Sado Shafts", Description = "+22% золото/камень, +3 ноша.", DescriptionEn = "+22% gold/stone mining, +3 carry.", Cost = new Resources(140, 140, 120, 50), ResearchTime = 32f, AgeReq = 4, ResearchedAt = BuildingKind.MiningCamp, IconPath = "icons/tech_mining_pick.png", Effects = new TechEffects { GoldGatherMultiplier = 1.22f, StoneGatherMultiplier = 1.22f, VillagerCarryBonus = 3f } });

            SetT(new TechDef { Id = TechId.FarmSeedSelection, Name = "Отборные зёрна", NameEn = "Selected Rice Seed", Description = "+8% скорость жатвы, +75 риса на рисовых полях.", DescriptionEn = "+8% harvest rate, +75 rice per paddy.", Cost = new Resources(45, 45, 0, 0), ResearchTime = 18f, AgeReq = 1, ResearchedAt = BuildingKind.Farm, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FarmGatherMultiplier = 1.08f, FarmFoodBonus = 75f } });
            SetT(new TechDef { Id = TechId.FarmFertilizer, Name = "Плодородный ил", NameEn = "River Silt Fertilizer", Description = "+16% скорость жатвы, +125 риса на рисовых полях.", DescriptionEn = "+16% harvest rate, +125 rice per paddy.", Cost = new Resources(75, 75, 25, 0), ResearchTime = 22f, AgeReq = 2, ResearchedAt = BuildingKind.Farm, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FarmGatherMultiplier = 1.16f, FarmFoodBonus = 125f } });
            SetT(new TechDef { Id = TechId.FarmDoubleCrop, Name = "Двойной урожай", NameEn = "Double Rice Cropping", Description = "+15% скорость жатвы, +175 риса на рисовых полях.", DescriptionEn = "+15% harvest rate, +175 rice per paddy.", Cost = new Resources(110, 100, 60, 0), ResearchTime = 26f, AgeReq = 3, ResearchedAt = BuildingKind.Farm, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FarmGatherMultiplier = 1.15f, FarmFoodBonus = 175f } });
            SetT(new TechDef { Id = TechId.FarmGoldenHarvest, Name = "Золотая жатва", NameEn = "Golden Harvest", Description = "+25% скорость жатвы, +250 риса на рисовых полях.", DescriptionEn = "+25% harvest rate, +250 rice per paddy.", Cost = new Resources(140, 120, 100, 0), ResearchTime = 30f, AgeReq = 4, ResearchedAt = BuildingKind.Farm, IconPath = "icons/tech_rice_harvest.png", Effects = new TechEffects { FarmGatherMultiplier = 1.25f, FarmFoodBonus = 250f } });

            SetT(new TechDef { Id = TechId.DojoYariDrills, Name = "Строй копий Яри", NameEn = "Yari Wall Drills", Description = "+15 HP и +1 атака асигару.", DescriptionEn = "+15 HP and +1 attack for Ashigaru.", Cost = new Resources(45, 75, 25, 0), ResearchTime = 20f, AgeReq = 1, ResearchedAt = BuildingKind.Dojo, IconPath = "icons/age_kamakura.png", Effects = new TechEffects { AshigaruHpBonus = 15f, AshigaruAttackBonus = 1f } });
            SetT(new TechDef { Id = TechId.DojoKendoStance, Name = "Стойка Кэндо", NameEn = "Kendo Sword Stance", Description = "+20 HP самураям, +1 атака ближнего боя.", DescriptionEn = "+20 HP for Samurai, +1 melee attack.", Cost = new Resources(0, 120, 80, 0), ResearchTime = 26f, AgeReq = 2, ResearchedAt = BuildingKind.Dojo, IconPath = "icons/tech_tamahagane.png", Effects = new TechEffects { SamuraiHpBonus = 20f, MeleeAttackBonus = 1f } });
            SetT(new TechDef { Id = TechId.Bushido, Name = "Кодекс Бусидо", NameEn = "Way of Bushido", Description = "+2 атака и +10% скорость самураям, коннице и Даймё.", DescriptionEn = "+2 attack and +10% speed for Samurai, Cavalry, and Daimyo.", Cost = new Resources(0, 200, 150, 0), ResearchTime = 36f, AgeReq = 3, ResearchedAt = BuildingKind.Dojo, IconPath = "icons/tech_bushido.png", Effects = new TechEffects { BushidoAttackBonus = 2f, BushidoMoveMultiplier = 1.1f } });
            SetT(new TechDef { Id = TechId.NinjaArts, Name = "Тайные искусства Ига", NameEn = "Iga Ninjutsu", Description = "Синоби: +4 атака, +1.5 дальность, +15% скорость.", DescriptionEn = "Shinobi: +4 attack, +1.5 range, +15% speed.", Cost = new Resources(0, 120, 180, 0), ResearchTime = 32f, AgeReq = 3, ResearchedAt = BuildingKind.Dojo, IconPath = "icons/tech_ninja_arts.png", Effects = new TechEffects { ShinobiAttackBonus = 4f, ShinobiRangeBonus = 1.5f, ShinobiMoveMultiplier = 1.15f } });
            SetT(new TechDef { Id = TechId.DojoMasterSwordsmen, Name = "Мастера Кэнсэй", NameEn = "Kensei Sword Masters", Description = "+25 HP пехоте, +2 атака ближнего боя.", DescriptionEn = "+25 infantry HP, +2 melee attack.", Cost = new Resources(0, 220, 200, 0), ResearchTime = 34f, AgeReq = 4, ResearchedAt = BuildingKind.Dojo, IconPath = "icons/tech_bushido.png", Effects = new TechEffects { InfantryHpBonus = 25f, MeleeAttackBonus = 2f } });

            SetT(new TechDef { Id = TechId.ArcheryBambooFletching, Name = "Оперение ястреба", NameEn = "Hawk-Feather Fletching", Description = "+1 атака и +1 дальность юми.", DescriptionEn = "+1 attack and +1 range for Yumi Archers.", Cost = new Resources(80, 80, 50, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.Archery, IconPath = "icons/tech_yumi_archery.png", Effects = new TechEffects { RangedAttackBonus = 1f, RangedRangeBonus = 1f } });
            SetT(new TechDef { Id = TechId.ArcheryFireArrows, Name = "Огненные стрелы Хия", NameEn = "Hiya Fire Arrows", Description = "+2 атака юми, +5 урон зданиям.", DescriptionEn = "+2 Yumi attack, +5 damage vs buildings.", Cost = new Resources(110, 120, 130, 0), ResearchTime = 30f, AgeReq = 3, ResearchedAt = BuildingKind.Archery, IconPath = "icons/tech_castle_archers.png", Effects = new TechEffects { RangedAttackBonus = 2f, RangedBuildingBonus = 5f } });
            SetT(new TechDef { Id = TechId.TeppoDrills, Name = "Залповая стрельба Тэппо", NameEn = "Teppo Volley Drills", Description = "+3 урон и +2 дальность пороховым войскам.", DescriptionEn = "+3 attack and +2 range for gunpowder troops.", Cost = new Resources(100, 150, 220, 0), ResearchTime = 38f, AgeReq = 4, ResearchedAt = BuildingKind.Archery, IconPath = "icons/tech_teppo_drills.png", Effects = new TechEffects { GunpowderAttackBonus = 3f, GunpowderRangeBonus = 2f } });

            SetT(new TechDef { Id = TechId.TakedaSteeds, Name = "Скакуны Каи", NameEn = "Kai Warhorse Breeding", Description = "+25 HP и +10% скорость коннице.", DescriptionEn = "+25 HP and +10% speed for Cavalry.", Cost = new Resources(0, 150, 100, 0), ResearchTime = 32f, AgeReq = 2, ResearchedAt = BuildingKind.Stable, IconPath = "icons/tech_takeda_steeds.png", Effects = new TechEffects { CavalryHpBonus = 25f, CavalryMoveMultiplier = 1.1f } });
            SetT(new TechDef { Id = TechId.StableBarding, Name = "Доспехи Баёрой", NameEn = "Bayoroi Horse Barding", Description = "+25 HP и +2/+2 броня коннице.", DescriptionEn = "+25 HP and +2/+2 armor for Cavalry.", Cost = new Resources(0, 160, 140, 0), ResearchTime = 30f, AgeReq = 3, ResearchedAt = BuildingKind.Stable, IconPath = "icons/tech_oyoroi_armor.png", Effects = new TechEffects { CavalryHpBonus = 25f, CavalryMeleeArmorBonus = 2f, CavalryPierceArmorBonus = 2f } });
            SetT(new TechDef { Id = TechId.StableShockCharge, Name = "Ураганный натиск", NameEn = "Takeda Shock Charge", Description = "+3 атака и +12% скорость коннице.", DescriptionEn = "+3 attack and +12% speed for Cavalry.", Cost = new Resources(0, 220, 210, 0), ResearchTime = 34f, AgeReq = 4, ResearchedAt = BuildingKind.Stable, IconPath = "icons/tech_takeda_steeds.png", Effects = new TechEffects { CavalryAttackBonus = 3f, CavalryMoveMultiplier = 1.12f } });

            SetT(new TechDef { Id = TechId.Tamahagane, Name = "Сталь Тамахаганэ", NameEn = "Tamahagane Steel", Description = "+2 атака ближнего боя.", DescriptionEn = "+2 melee attack.", Cost = new Resources(0, 150, 60, 0), ResearchTime = 28f, AgeReq = 2, ResearchedAt = BuildingKind.Forge, IconPath = "icons/tech_tamahagane.png", Effects = new TechEffects { MeleeAttackBonus = 2f } });
            SetT(new TechDef { Id = TechId.OyoroiArmor, Name = "Доспехи О-ёрой", NameEn = "O-Yoroi Armor", Description = "+1/+2 броня пехоте и коннице.", DescriptionEn = "+1/+2 armor for Infantry and Cavalry.", Cost = new Resources(0, 120, 60, 0), ResearchTime = 28f, AgeReq = 2, ResearchedAt = BuildingKind.Forge, IconPath = "icons/tech_oyoroi_armor.png", Effects = new TechEffects { InfCavMeleeArmorBonus = 1f, InfCavPierceArmorBonus = 2f } });
            SetT(new TechDef { Id = TechId.YumiArchery, Name = "Мастерство Кюдо", NameEn = "Kyudo Yumi Mastery", Description = "+1 урон и +1 дальность стрелкам и башням.", DescriptionEn = "+1 attack and +1 range for archers and towers.", Cost = new Resources(50, 100, 50, 0), ResearchTime = 28f, AgeReq = 2, ResearchedAt = BuildingKind.Forge, IconPath = "icons/tech_yumi_archery.png", Effects = new TechEffects { RangedAttackBonus = 1f, RangedRangeBonus = 1f } });
            SetT(new TechDef { Id = TechId.ForgeFoldedSteel, Name = "Ковка в сто слоёв", NameEn = "Folded Damascus Steel", Description = "+2 ближний бой, +1 стрелкам.", DescriptionEn = "+2 melee attack, +1 ranged attack.", Cost = new Resources(60, 180, 140, 0), ResearchTime = 32f, AgeReq = 3, ResearchedAt = BuildingKind.Forge, IconPath = "icons/tech_tamahagane.png", Effects = new TechEffects { MeleeAttackBonus = 2f, RangedAttackBonus = 1f } });
            SetT(new TechDef { Id = TechId.ForgeToseiGusoku, Name = "Доспехи Тосэй-гусоку", NameEn = "Tosei-Gusoku Plate Armor", Description = "+2/+2 броня всем боевым отрядам.", DescriptionEn = "+2/+2 armor for all combat units.", Cost = new Resources(0, 220, 220, 0), ResearchTime = 36f, AgeReq = 4, ResearchedAt = BuildingKind.Forge, IconPath = "icons/tech_oyoroi_armor.png", Effects = new TechEffects { AllCombatMeleeArmorBonus = 2f, AllCombatPierceArmorBonus = 2f } });

            SetT(new TechDef { Id = TechId.ShrinePurification, Name = "Обряд Мисоги", NameEn = "Misogi Purification Rite", Description = "+45% приток Духа и +25% исцеление святилищ.", DescriptionEn = "+45% Spirit gen and +25% Shrine healing.", Cost = new Resources(60, 80, 90, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.Shrine, IconPath = "icons/tech_shinto_blessing.png", Effects = new TechEffects { SpiritGenMultiplier = 1.45f, ShrineHealMultiplier = 1.25f } });
            SetT(new TechDef { Id = TechId.ShintoBlessing, Name = "Благословение Ками", NameEn = "Kami Shrine Blessing", Description = "+65% приток Духа и +50% исцеление святилищ.", DescriptionEn = "+65% Spirit gen and +50% Shrine healing.", Cost = new Resources(0, 140, 160, 0), ResearchTime = 35f, AgeReq = 3, ResearchedAt = BuildingKind.Shrine, IconPath = "icons/tech_shinto_blessing.png", Effects = new TechEffects { SpiritGenMultiplier = 1.65f, ShrineHealMultiplier = 1.5f } });
            SetT(new TechDef { Id = TechId.ShrineCelestialGrace, Name = "Милость Аматэрасу", NameEn = "Amaterasu Celestial Grace", Description = "+75% приток Духа, +30 HP и +4 атака сохэям.", DescriptionEn = "+75% Spirit gen, +30 HP and +4 attack for Sohei.", Cost = new Resources(0, 160, 220, 0), ResearchTime = 34f, AgeReq = 4, ResearchedAt = BuildingKind.Shrine, IconPath = "icons/age_heian.png", Effects = new TechEffects { SpiritGenMultiplier = 1.75f, SoheiHpBonus = 30f, SoheiAttackBonus = 4f } });

            SetT(new TechDef { Id = TechId.MarketCaravans, Name = "Торговые тракты", NameEn = "Tokaido Trade Roads", Description = "−5% комиссия рынка, +10% скорость крестьян.", DescriptionEn = "-5% market fee, +10% villager speed.", Cost = new Resources(80, 80, 60, 0), ResearchTime = 24f, AgeReq = 2, ResearchedAt = BuildingKind.Market, IconPath = "icons/tech_straw_sandals.png", Effects = new TechEffects { MarketCommissionReduction = 0.05f, VillagerMoveMultiplier = 1.1f } });
            SetT(new TechDef { Id = TechId.MarketZaGuilds, Name = "Гильдии купцов Дза", NameEn = "Za Merchant Guilds", Description = "Снижает комиссию рынка вдвое (30% → 15%), +1.8 золота/сек за каждый Рынок.", DescriptionEn = "Halves market fee (30% -> 15%), +1.8 gold/s per Market.", Cost = new Resources(110, 120, 120, 0), ResearchTime = 28f, AgeReq = 3, ResearchedAt = BuildingKind.Market, IconPath = "icons/tech_market_koban.png", Effects = new TechEffects { MarketCommissionReduction = 0.15f, MarketGoldPerSec = 1.8f } });
            SetT(new TechDef { Id = TechId.MarketShogunMint, Name = "Монетный двор Кобан", NameEn = "Koban Imperial Mint", Description = "+3.5 золота/сек за каждый Рынок. В Эпохе Сэнгоку комиссия рынка равна 0%.", DescriptionEn = "+3.5 gold/s per Market. 0% market fee in Age IV Sengoku.", Cost = new Resources(140, 150, 180, 60), ResearchTime = 32f, AgeReq = 4, ResearchedAt = BuildingKind.Market, IconPath = "icons/tech_market_koban.png", Effects = new TechEffects { MarketGoldPerSec = 3.5f } });

            SetT(new TechDef { Id = TechId.TowerWatchfire, Name = "Сигнальные огни", NameEn = "Signal Watchfires", Description = "+2 дальность башен, +3 обзор зданий.", DescriptionEn = "+2 tower range, +3 building LOS.", Cost = new Resources(70, 0, 45, 60), ResearchTime = 22f, AgeReq = 2, ResearchedAt = BuildingKind.WatchTower, IconPath = "icons/tech_castle_archers.png", Effects = new TechEffects { TowerRangeBonus = 2f, BuildingLosBonus = 3f } });
            SetT(new TechDef { Id = TechId.TowerStoneBase, Name = "Каменный цоколь башни", NameEn = "Stone Tower Masonry", Description = "+35% HP башен, +1 стрела в залп.", DescriptionEn = "+35% tower HP, +1 extra arrow.", Cost = new Resources(80, 0, 80, 120), ResearchTime = 28f, AgeReq = 3, ResearchedAt = BuildingKind.WatchTower, IconPath = "icons/tech_stone_base.png", Effects = new TechEffects { TowerHpMultiplier = 1.35f, TowerExtraArrows = 1 } });
            SetT(new TechDef { Id = TechId.TowerMatchlockPosts, Name = "Бойницы аркебузиров", NameEn = "Teppo Tower Embrasures", Description = "+4 урон и +2 дальность башням.", DescriptionEn = "+4 tower attack and +2 range.", Cost = new Resources(100, 0, 150, 130), ResearchTime = 32f, AgeReq = 4, ResearchedAt = BuildingKind.WatchTower, IconPath = "icons/tech_teppo_drills.png", Effects = new TechEffects { TowerAttackBonus = 4f, TowerRangeBonus = 2f } });

            SetT(new TechDef { Id = TechId.WallPlasterCoat, Name = "Штукатурка Сиккуй", NameEn = "Shikkui Fireproof Plaster", Description = "+25% HP и +1/+2 броня стенам.", DescriptionEn = "+25% wall HP and +1/+2 armor.", Cost = new Resources(60, 0, 30, 80), ResearchTime = 22f, AgeReq = 2, ResearchedAt = BuildingKind.Wall, IconPath = "icons/tech_stone_base.png", Effects = new TechEffects { WallHpMultiplier = 1.25f, WallMeleeArmorBonus = 1f, WallPierceArmorBonus = 2f } });
            SetT(new TechDef { Id = TechId.WallFortifiedIshigaki, Name = "Высокий Исигаки", NameEn = "Fortified Ishigaki Ramparts", Description = "+40% HP и +2/+3 броня стенам.", DescriptionEn = "+40% wall HP and +2/+3 armor.", Cost = new Resources(80, 0, 80, 160), ResearchTime = 28f, AgeReq = 3, ResearchedAt = BuildingKind.Wall, IconPath = "icons/tech_stone_base.png", Effects = new TechEffects { WallHpMultiplier = 1.4f, WallMeleeArmorBonus = 2f, WallPierceArmorBonus = 3f } });
            SetT(new TechDef { Id = TechId.WallShogunBastion, Name = "Бастион Сёгуна", NameEn = "Shogunate Citadel Ramparts", Description = "+50% HP и +3/+4 броня стенам.", DescriptionEn = "+50% wall HP and +3/+4 armor.", Cost = new Resources(100, 0, 140, 240), ResearchTime = 34f, AgeReq = 4, ResearchedAt = BuildingKind.Wall, IconPath = "icons/age_sengoku.png", Effects = new TechEffects { WallHpMultiplier = 1.5f, WallMeleeArmorBonus = 3f, WallPierceArmorBonus = 4f } });

            SetT(new TechDef { Id = TechId.StoneBase, Name = "Фундамент Исигаки", NameEn = "Ishigaki Stonework", Description = "+20% HP и +1/+1 броня всем зданиям.", DescriptionEn = "+20% HP and +1/+1 armor for all buildings.", Cost = new Resources(150, 0, 0, 150), ResearchTime = 35f, AgeReq = 3, ResearchedAt = BuildingKind.Castle, IconPath = "icons/tech_stone_base.png", Effects = new TechEffects { BuildingHpMultiplier = 1.2f, BuildingMeleeArmorBonus = 1f, BuildingPierceArmorBonus = 1f } });
            SetT(new TechDef { Id = TechId.CastleArchers, Name = "Бойницы тэнсю", NameEn = "Tenshu Arrow Slits", Description = "Убирает мёртвую зону башен/замков, +2 стрелы замку.", DescriptionEn = "Removes tower/castle min range, +2 castle arrows.", Cost = new Resources(100, 0, 120, 150), ResearchTime = 35f, AgeReq = 3, ResearchedAt = BuildingKind.Castle, IconPath = "icons/tech_castle_archers.png", Effects = new TechEffects { RemoveBuildingMinRange = true, CastleExtraArrows = 2 } });
            SetT(new TechDef { Id = TechId.CastleSiegeEngineers, Name = "Инженеры Одзуцу", NameEn = "Siege Master Engineers", Description = "+4 урон, +2 дальность, +15% скорость одзуцу; +45 HP Даймё.", DescriptionEn = "+4 dmg, +2 range, +15% speed for Ozutsu; +45 Daimyo HP.", Cost = new Resources(150, 120, 220, 140), ResearchTime = 36f, AgeReq = 4, ResearchedAt = BuildingKind.SiegeWorkshop, IconPath = "icons/tech_siege_gunpowder.png", Effects = new TechEffects { SiegeAttackBonus = 4f, SiegeRangeBonus = 2f, SiegeMoveMultiplier = 1.15f, DaimyoHpBonus = 45f } });

            SetT(new TechDef { Id = TechId.HeroVitality1, Name = "Закалка Духа Героя", NameEn = "Hero Spirit Tempering", Description = "+160 HP и +2/+2 броня Герою Алтаря.", DescriptionEn = "+160 HP and +2/+2 armor for Altar Hero.", Cost = new Resources(0, 140, 160, 0), ResearchTime = 26f, AgeReq = 2, ResearchedAt = BuildingKind.HeroAltar, IconPath = "icons/tech_bushido.png", Effects = new TechEffects { HeroHpBonus = 160f, HeroMeleeArmorBonus = 2f, HeroPierceArmorBonus = 2f } });
            SetT(new TechDef { Id = TechId.HeroMastery1, Name = "Мастерство Легенды", NameEn = "Legend Mastery", Description = "+25% урон атак и -20% КД умений Героя.", DescriptionEn = "+25% attack damage and -20% skill cooldowns for Hero.", Cost = new Resources(0, 160, 220, 0), ResearchTime = 30f, AgeReq = 3, ResearchedAt = BuildingKind.HeroAltar, IconPath = "icons/tech_tamahagane.png", Effects = new TechEffects { HeroAttackMultiplier = 1.25f, HeroCooldownMultiplier = 0.8f } });
            SetT(new TechDef { Id = TechId.HeroAscension2, Name = "Вознесение Ками", NameEn = "Kami Ascension", Description = "+240 HP, +15% скорость и +4 HP/с реген Героя.", DescriptionEn = "+240 HP, +15% speed, and +4 HP/s regen for Hero.", Cost = new Resources(0, 240, 320, 100), ResearchTime = 36f, AgeReq = 4, ResearchedAt = BuildingKind.HeroAltar, Prereq = TechId.HeroVitality1, IconPath = "icons/tech_shinto_blessing.png", Effects = new TechEffects { HeroHpBonus = 240f, HeroMoveMultiplier = 1.15f, HeroRegenBonus = 4.0f } });
        }
    }
}
