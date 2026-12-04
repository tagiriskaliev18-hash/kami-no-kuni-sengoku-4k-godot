using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace KamisOfSengoku.Sim
{
    public static class TeamConstants
    {
        public const int MaxPlayableTeams = 6;
        public const int NeutralEdoia = 6;
        public const int NeutralShumon = 7;
        public const int NeutralQuest = 8;
        public const int NeutralPeasants = 9;
        public const int TotalTeams = 10;

        public static bool IsPlayableTeam(int team) => team >= 0 && team < MaxPlayableTeams;
    }

    public enum CivId : byte
    {
        Oda = 0,
        Takeda = 1,
        Tokugawa = 2,
        Iga = 3,
        Uesugi = 4,
    }

    public enum GameMode : byte
    {
        Skirmish = 0,
        Training = 1,
        StressTest400 = 2,
        Tutorial = 3,
    }

    public enum DifficultyLevel : byte
    {
        Easy = 0,
        Normal = 1,
        Hard = 2,
    }

    public enum ResourceKind : byte
    {
        Wood = 0,
        Food = 1,
        Gold = 2,
        Stone = 3,
    }

    public enum VillagerTool : byte
    {
        None = 0,
        Axe = 1,
        Pick = 2,
        Hoe = 3,
        Hammer = 4,
        Knife = 5,
        Basket = 6,
        Spear = 7,
    }

    public enum BrushPowerId : byte
    {
        Bloom = 0,
        Thunder = 1,
        Gale = 2,
        Sunrise = 3,
    }

    public enum UnitKind : byte
    {
        Villager = 0,
        Ashigaru = 1,
        Samurai = 2,
        Yumi = 3,
        Cavalry = 4,
        Shinobi = 5,
        Sohei = 6,
        Teppo = 7,
        Daimyo = 8,
        Ozutsu = 9,
        OdaTanegashima = 10,
        TakedaAkazonae = 11,
        TokugawaHatamoto = 12,
        IgaJonin = 13,
        UesugiYamabushi = 14,
        HeroOnijutsu = 15,
        HeroDzumamoto = 16,
        HeroShiro = 17,
        DemonAkuryo = 18,
        DemonJorogumo = 19,
        DemonOndeko = 20,
        DemonSuuiba = 21,
        KansaiDragon = 22,
        TerracottaWarrior = 23,
        QuestSamurai = 24,
        QuestWife = 25,
        BanditRaider = 26,
        EdoiaVillager = 27,
        ShumonRider = 28,
        PeacefulPeasant = 29,
        HeroTanzen = 30,
        HeroYukihime = 31,
        RamBombCart = 32,
    }

    public enum BuildingKind : byte
    {
        TownCenter = 0,
        House = 1,
        Mill = 2,
        LumberCamp = 3,
        MiningCamp = 4,
        Farm = 5,
        Dojo = 6,
        Archery = 7,
        Stable = 8,
        Forge = 9,
        Shrine = 10,
        Market = 11,
        WatchTower = 12,
        Wall = 13,
        Gate = 14,
        Castle = 15,
        HeroAltar = 16,
        DemonBarracks = 17,
        SiegeWorkshop = 18,
    }

    public enum NatureKind : byte
    {
        TreeSakura = 0,
        TreeBamboo = 1,
        TreeMaple = 2,
        TreePine = 3,
        GoldMine = 4,
        StoneMine = 5,
        BerryBush = 6,
        Deer = 7,
        Fox = 8,
        AmaterasuWolf = 9,
        Oni = 10,
        Tengu = 11,
        Kitsune = 12,
        Kappa = 13,
        Wolf = 14,
    }

    public enum EnterpriseKind : byte
    {
        Sawmill = 0,
        GoldMine = 1,
        Pasture = 2,
    }

    public enum TreasureKind : byte
    {
        ChestKoban = 0,
        SacredSakuraReliquary = 1,
        ShogunArmory = 2,
        KamiTalisman = 3,
        JadePagoda = 4,
    }

    public enum UnitAnimState : byte
    {
        Idle = 0,
        Walk = 1,
        Run = 2,
        Fly = 3,
        Attack = 4,
        Attack2 = 5,
        Chop = 6,
        Mine = 7,
        Farm = 8,
        Forage = 9,
        Butcher = 10,
        Build = 11,
        Carry = 12,
        CastSlam = 13,
        CastSummon = 14,
        CastDevour = 15,
        Emerge = 16,
        Statue = 17,
        Awaken = 18,
        Transform = 19,
        Eat = 20,
        DanceSpin = 21,
        Leap = 22,
        Death = 23,
        ThrowBomb = 24,
    }

    public enum Stance : byte
    {
        Aggressive = 0,
        Defensive = 1,
        StandGround = 2,
    }

    public enum FormationKind : byte
    {
        Line = 0,
        Box = 1,
        Staggered = 2,
    }

    [Flags]
    public enum ArmorClass : ushort
    {
        None = 0,
        Infantry = 1 << 0,
        Cavalry = 1 << 1,
        Archer = 1 << 2,
        Siege = 1 << 3,
        Villager = 1 << 4,
        Hero = 1 << 5,
        Monk = 1 << 6,
        Gunpowder = 1 << 7,
        Demon = 1 << 8,
    }

    public enum BonusTarget : byte
    {
        Infantry = 0,
        Cavalry = 1,
        Archer = 2,
        Siege = 3,
        Villager = 4,
        Hero = 5,
        Monk = 6,
        Gunpowder = 7,
        Demon = 8,
        Building = 9,
        Ashigaru = 10,
    }

    public enum DamageType : byte
    {
        Melee = 0,
        Pierce = 1,
        Siege = 2,
        Gunpowder = 3,
        Spirit = 4,
    }

    public enum ProjectileKind : byte
    {
        None = 0,
        Arrow = 1,
        Shuriken = 2,
        Boulder = 3,
        MusketBall = 4,
        SpiritBolt = 5,
        OniMagmaRock = 6,
        TenguWindBlade = 7,
        TenguCyclone = 8,
        KitsuneFoxfire = 9,
        KitsuneCurseOrb = 10,
        KappaWaterOrb = 11,
        SolarOrb = 12,
        DragonFireball = 13,
        ShiroArrow = 14,
        HuntingSpear = 15,
        FireBomb = 16,
    }

    public enum HeroPrimaryAttr : byte
    {
        None = 0,
        Fire = 1,
        Steel = 2,
        Spirit = 3,
    }

    public enum TechId : byte
    {
        StrawSandals = 0,
        TcVillageWatch = 1,
        TcClanBanner = 2,
        TcImperialEdict = 3,
        HouseHearth = 4,
        HouseTatami = 5,
        HouseTileRoof = 6,
        HouseClanQuarter = 7,
        MillIrrigation = 8,
        MillTerracePaddy = 9,
        MillWaterwheel = 10,
        MillImperialGranary = 11,
        LumberIronHatchet = 12,
        BambooForestry = 13,
        LumberSawmill = 14,
        LumberCedarGuild = 15,
        MiningIronPicks = 16,
        MiningGoldSluice = 17,
        MiningQuarryChisels = 18,
        MiningDeepShafts = 19,
        FarmSeedSelection = 20,
        FarmFertilizer = 21,
        FarmDoubleCrop = 22,
        FarmGoldenHarvest = 23,
        DojoYariDrills = 24,
        DojoKendoStance = 25,
        Bushido = 26,
        NinjaArts = 27,
        DojoMasterSwordsmen = 28,
        ArcheryBambooFletching = 29,
        ArcheryFireArrows = 30,
        TeppoDrills = 31,
        TakedaSteeds = 32,
        StableBarding = 33,
        StableShockCharge = 34,
        Tamahagane = 35,
        OyoroiArmor = 36,
        YumiArchery = 37,
        ForgeFoldedSteel = 38,
        ForgeToseiGusoku = 39,
        ShrinePurification = 40,
        ShintoBlessing = 41,
        ShrineCelestialGrace = 42,
        MarketCaravans = 43,
        MarketZaGuilds = 44,
        MarketShogunMint = 45,
        TowerWatchfire = 46,
        TowerStoneBase = 47,
        TowerMatchlockPosts = 48,
        WallPlasterCoat = 49,
        WallFortifiedIshigaki = 50,
        WallShogunBastion = 51,
        StoneBase = 52,
        CastleArchers = 53,
        CastleSiegeEngineers = 54,
        HeroVitality1 = 55,
        HeroMastery1 = 56,
        HeroAscension2 = 57,
    }

    public enum AgeTechId : byte
    {
        AgeHeian = 0,
        AgeKamakura = 1,
        AgeSengoku = 2,
    }

    public enum OrderKind : byte
    {
        Idle = 0,
        Move = 1,
        AttackMove = 2,
        Gather = 3,
        ReturnResource = 4,
        Build = 5,
        Repair = 6,
        AttackUnit = 7,
        AttackBuilding = 8,
        AttackAnimal = 9,
        Garrison = 10,
        Patrol = 11,
    }

    public enum PendingTargetType : byte
    {
        None = 0,
        Unit = 1,
        Building = 2,
        Animal = 3,
        Ground = 4,
    }

    public enum ProductionKind : byte
    {
        Unit = 0,
        Tech = 1,
        Age = 2,
    }

    public enum RallyTargetKind : byte
    {
        Ground = 0,
        Resource = 1,
        Building = 2,
        Animal = 3,
        Unit = 4,
    }

    public enum SamuraiQuestPhase : byte
    {
        Inactive = 0,
        Active = 1,
        Rescued = 2,
        Completed = 3,
        WifeDead = 4,
        Hostile = 5,
        Failed = 6,
    }

    public enum EdoiaQuestPhase : byte
    {
        Inactive = 0,
        Active = 1,
        ReadyTurnIn = 2,
        Completed = 3,
    }

    public enum SimEventType : byte
    {
        ArrowFired = 0,
        FireArrowFired = 1,
        MusketFired = 2,
        ShurikenFired = 3,
        OzutsuFired = 4,
        MeleeHit = 5,
        ProjectileHit = 6,
        IaidoCrit = 7,
        ChargeImpact = 8,
        ParryClash = 9,
        SmokeDash = 10,
        WarCry = 11,
        HealPulse = 12,
        WoodChop = 13,
        TreeFell = 14,
        MineHit = 15,
        FarmGather = 16,
        ForageGather = 17,
        ButcherGather = 18,
        BuildHammer = 19,
        BuildingComplete = 20,
        BuildingDestroyed = 21,
        UnitTrained = 22,
        UnitDied = 23,
        AgeUp = 24,
        TechResearched = 25,
        UnderAttack = 26,
        ResourceDropoff = 27,
        BrushBloom = 28,
        BrushThunder = 29,
        BrushGale = 30,
        AmaterasuBlessing = 31,
        TreasureClaimed = 32,
        YokaiOniSlam = 33,
        YokaiTenguGale = 34,
        YokaiKitsuneFire = 35,
        YokaiKappaGrab = 36,
        YokaiKappaBite = 37,
        HeroSummoned = 38,
        HeroLevelUp = 39,
        HeroLavaFissure = 40,
        HeroTerracottaHorde = 41,
        TerracottaEyeIgnite = 42,
        HeroDevourGrab = 43,
        HeroDevour = 44,
        HeroDemonLegion = 45,
        HeroSolarOrbs = 46,
        HeroSolarAegis = 47,
        HeroEclipseCurse = 48,
        HeroSolarZenithStart = 49,
        HeroSolarZenithStrike = 50,
        HeroDragonFlight = 51,
        HeroDragonFireball = 52,
        HeroArrowHail = 53,
        HeroDragonSplit = 54,
        HeroDragonReunite = 55,
        QuestAccepted = 56,
        QuestUpdated = 57,
        QuestCompleted = 58,
        QuestFailed = 59,
        QuestSamuraiDepart = 60,
        ShumonRaid = 61,
        SunmoGift = 62,
        ShinobiStealth = 63,
        FarmOccupied = 64,
        KarmaShift = 65,
        PeasantPlunder = 66,
        DemonPossessStart = 67,
        DemonPossess = 68,
        DemonPossessEmerge = 69,
        DemonJorogumoMorph = 70,
        DemonJorogumoImpale = 71,
        DemonJorogumoEat = 72,
        DemonPoisonTick = 73,
        DemonOndekoDance = 74,
        DemonOndekoSpin = 75,
        DemonSuuibaLeap = 76,
        DemonSuuibaBloodNova = 77,
        DemonFeastKill = 78,
        ToastNotice = 79,
        BrushSunrise = 80,
        SacredSiteCaptured = 81,
        SacredVictoryStarted = 82,
        SacredVictoryBroken = 83,
        CorpseBlastLaunch = 84,
        HeroTanzenWindup = 85,
        HeroTanzenLeap = 86,
        HeroTanzenWaterSlash = 87,
        HeroTanzenDecapitate = 88,
        HeroTanzenSpin = 89,
        HeroTanzenDeflect = 90,
        HeroTanzenTsunami = 91,
        HeroTanzenBloodUlt = 92,
        HeroTanzenBloodEat = 93,
        HeroYukihimeSlash = 94,
        HeroYukihimeLance = 95,
        HeroYukihimeWard = 96,
        HeroYukihimeBlizzard = 97,
        HeroYukihimeZero = 98,
        RamCartExplode = 99,
        RamCartDefused = 100,
        DiplomacyProposalReceived = 101,
        DiplomacyAllianceFormed = 102,
        DiplomacyAllianceBroken = 103,
        DiplomacyBetrayalWarning = 104,
    }

    public struct Vec2
    {
        public float X;
        public float Z;

        public Vec2(float x, float z)
        {
            X = x;
            Z = z;
        }
    }

    public struct Vec3
    {
        public float X;
        public float Y;
        public float Z;

        public Vec3(float x, float y, float z)
        {
            X = x;
            Y = y;
            Z = z;
        }
    }

    public struct Resources
    {
        public float Wood;
        public float Food;
        public float Gold;
        public float Stone;

        public Resources(float wood, float food, float gold, float stone)
        {
            Wood = wood;
            Food = food;
            Gold = gold;
            Stone = stone;
        }

        public float Get(ResourceKind kind) => kind switch
        {
            ResourceKind.Wood => Wood,
            ResourceKind.Food => Food,
            ResourceKind.Gold => Gold,
            ResourceKind.Stone => Stone,
            _ => 0f,
        };

        public void Add(ResourceKind kind, float amount)
        {
            switch (kind)
            {
                case ResourceKind.Wood: Wood += amount; break;
                case ResourceKind.Food: Food += amount; break;
                case ResourceKind.Gold: Gold += amount; break;
                case ResourceKind.Stone: Stone += amount; break;
            }
        }

        public bool CanAfford(in Resources cost) =>
            Wood >= cost.Wood && Food >= cost.Food && Gold >= cost.Gold && Stone >= cost.Stone;

        public void Deduct(in Resources cost)
        {
            Wood -= cost.Wood;
            Food -= cost.Food;
            Gold -= cost.Gold;
            Stone -= cost.Stone;
        }

        public void AddAll(in Resources other)
        {
            Wood += other.Wood;
            Food += other.Food;
            Gold += other.Gold;
            Stone += other.Stone;
        }
    }

    public struct UnitOrder
    {
        public OrderKind Kind;
        public bool HasTargetPos;
        public Vec2 TargetPos;
        public int TargetId;
        public bool HasPatrol;
        public Vec2 PatrolStart;
        public Vec2 PatrolEnd;
        public bool PatrolForward;
        public bool HasFinalFacing;
        public float FinalFacing;
        public bool AllowPartnerAttack;
    }

    public struct ProductionQueueItem
    {
        public ProductionKind Kind;
        public int ItemId; // cast to UnitKind, TechId, or AgeTechId
        public float Progress;
        public float TotalTime;
    }

    public sealed class UnitEntity
    {
        public int Id;
        public UnitKind Kind;
        public int Team;
        public int AllianceId;
        public CivId Civ;
        public float X;
        public float Y;
        public float Z;
        public float Vx;
        public float Vz;
        public float Rotation;
        public float Hp;
        public float MaxHp;
        public float Radius;
        public Stance Stance = Stance.Aggressive;
        public FormationKind Formation = FormationKind.Line;
        public UnitAnimState AnimState = UnitAnimState.Idle;
        public float AnimTime;
        public UnitOrder Order;
        public readonly List<UnitOrder> QueuedOrders = new List<UnitOrder>(8);
        public readonly List<Vec2> Waypoints = new List<Vec2>(16);
        public float AttackCooldown;
        public int AttackSeq;
        public float HitFlashTimer;
        public VillagerTool GatherTool = VillagerTool.None;
        public int IdleVariant;

        public float PendingAttackTimer;
        public float PendingAttackDuration;
        public float AttackReleaseTimer;
        public int PendingAttackTargetId = -1;
        public PendingTargetType PendingAttackTargetType = PendingTargetType.None;

        public float BuffTimer;
        public float StunTimer;
        public float SlowTimer;
        public float FreezeTimer;
        public float FrostBrittleTimer;
        public float FrostShieldTimer;
        public float BurnTimer;
        public float BurnTickTimer;
        public int BurnSourceTeam = -1;
        public int BurnSourceUnitId = -1;
        public float BurnDps = 8f;
        public float ProvokedTimer;
        public int GrappledByAnimalId = -1;
        public float KnockVx;
        public float KnockVz;
        public float ChargeTimer;
        public bool IsCharged;
        public int ComboCount;
        public float SmokeDashCooldown;
        public float WarCryCooldown;
        public float StealthTimer;
        public float StealthCooldown;
        public float FireBombCooldown;
        public bool PendingBombThrow;

        public float SummonTimer;
        public float SummonMaxTimer;
        public float EmergeTimer;
        public float EmergeMaxTimer;
        public float AwakenDelay;
        public float AwakenTimer;
        public bool EyesAwakened;
        public float PendingSummonTimer;
        public bool HasPendingSummonTarget;
        public Vec2 PendingSummonTarget;
        public bool IsSquadCommander;
        public float CommanderAuraTimer;

        public float RegenOrbTimer;
        public float RegenOrbTickTimer;
        public float InvulnerableTimer;
        public float TranscendenceTimer;
        public float CurseTimer;
        public float SolarBuffTimer;
        public bool IsDemonCopy;
        public bool FireImmune;
        public float DemonFireAuraTick;
        public float DemonFeastTimer;
        public int FeastVictimId = -1;
        public float FeastProgress;
        public bool FeastHealed;
        public bool CorpseConsumed;

        public bool HasCarryKind;
        public ResourceKind CarryKind;
        public float CarryAmount;
        public float GatherTimer;
        public int LastGatherNodeId = -1;
        public int GarrisonedInId = -1;
        public bool Selected;
        public int ControlGroup = -1;
        public float DeathTimer;

        // Altar Hero progression & skills
        public int HeroLevel;
        public float HeroXp;
        public float HeroXpNext;
        public float HeroMana;
        public float HeroMaxMana;
        public HeroPrimaryAttr HeroPrimaryAttr;
        public int HeroAttrFire;
        public int HeroAttrSteel;
        public int HeroAttrSpirit;
        public readonly float[] HeroSkillCooldowns = new float[4];
        public float HeroCastAnimTimer;
        public UnitAnimState HeroCastAnimState = UnitAnimState.Idle;
        public int DevourTargetUnitId = -1;
        public int DevourVictimId = -1;
        public float DevourProgress;
        public bool DevourChomped;
        public int DevouredByHeroId = -1;
        public bool DevourDismounted;

        // Shiro & Kansai Dragon
        public float FlyingTimer;
        public float ShiroDismountedTimer;
        public int DragonOwnerHeroId = -1;

        // Rural & villager fleeing
        public bool HasHomePos;
        public Vec2 HomePos;
        public int HomeEnterpriseId = -1;
        public int HomePeasantQuestId = -1;
        public int FleeToBuildingId = -1;
        public float HurtTimer;
        public float FleeTimer;
        public int FleeResumeNodeId = -1;
        public bool HasFleeResumeKind;
        public ResourceKind FleeResumeKind;
        public bool HasTargetGatherKind;
        public ResourceKind TargetGatherKind;
        public bool IsTownGuard;

        // Demon Akuryo possession
        public bool PossessionUsed;
        public int PossessedByTeam = -1;
        public int PossessedOriginalTeam = -1;
        public float PossessedSpiritHp;
        public float PossessedTimer;
        public int PossessingTargetId = -1;
        public float PossessProgress;
        public Vec2 PossessStartPos;
        public int BeingPossessedById = -1;

        // Demon Jorogumo
        public bool JorogumoMutated;
        public float JorogumoMorphTimer;
        public float JorogumoEatTimer;
        public float JorogumoCombatCooldown;
        public float JorogumoEatVfxTick;
        public float PoisonTimer;
        public float PoisonDps;
        public int PoisonSourceTeam = -1;
        public float PoisonTickTimer;

        // Demon Ondeko
        public float DanceTranceTimer;
        public int DanceDrainedById = -1;
        public bool OndekoSpinning;
        public float OndekoSpinTick;
        public float OndekoDrainTick;
        public float OndekoDanceVfxTick;

        // Demon Suuiba
        public float SuuibaLeapCooldown;
        public float SuuibaLeapTimer;
        public float SuuibaLeapDuration;
        public float SuuibaLeapStartX;
        public float SuuibaLeapStartZ;
        public float SuuibaLeapEndX;
        public float SuuibaLeapEndZ;
        public float SuuibaLivestockInstinctCooldown;

        // Hero Tanzen (Demon Hunter — Water Breathing & Blood of Mujin)
        public float TanzenAutoLeapCooldown;
        public float TanzenLeapWindupTimer;
        public float TanzenLeapTimer;
        public float TanzenLeapDuration;
        public float TanzenLeapStartX;
        public float TanzenLeapStartZ;
        public float TanzenLeapEndX;
        public float TanzenLeapEndZ;
        public int TanzenLeapTargetId = -1;
        public bool TanzenLeapIsSkill1;
        public float TanzenSpinTimer;
        public float TanzenSpinTickTimer;
        public float TanzenDemonBloodTimer;
        public float TanzenBloodEatTimer;
        public float TanzenBloodBonusHp;

        // Shumon Raider AI
        public int ShumonRaidTeam = -1;
        public float ShumonStuckTimer;
        public float ShumonLastX;
        public float ShumonLastZ;
        public float BridgePassTimer;
        public float ShumonIdleTimer;

        // Guard & Auto-Acquire Leashing
        public Vec2 GuardPos;
        public bool HasGuardPos;
        public bool IsAutoAcquireOrder;
        public bool IsCaptiveTied; // Bound with rope to wooden stake during Bandit Raid quests

        // Smart Villager Self-Preservation & Threat-Flee AI
        public float ManualOrderGraceTimer;
        public int PreFleeGatherNodeId = -1;
        public int PreFleeEnterpriseId = -1;

        // Custom Drawn Formation & Final Facing
        public bool HasFinalFacing;
        public float FinalFacing;
        public bool HasCustomFormation;
        public int CustomFormationId;
        public float CustomOffsetX; // right-axis local offset from drawn shape centroid
        public float CustomOffsetZ; // forward-axis local offset from drawn shape centroid
        public float FormationMoveSpeedCap; // synchronized march speed cap while marching in drawn formation
    }

    public sealed class BuildingEntity
    {
        public int Id;
        public BuildingKind Kind;
        public int Team;
        public int AllianceId;
        public CivId Civ;
        public float X;
        public float Y;
        public float Z;
        public float Rotation;
        public float Hp;
        public float MaxHp;
        public float Radius;
        public bool IsConstructed;
        public float BuildProgress;
        public readonly List<ProductionQueueItem> Queue = new List<ProductionQueueItem>(5);
        public bool HasRallyPoint;
        public Vec2 RallyPoint;
        public RallyTargetKind RallyTargetKind;
        public int RallyTargetId = -1;
        public readonly List<int> GarrisonedUnitIds = new List<int>(16);
        public float AttackCooldown;
        public int TargetEntityId = -1;
        public bool Selected;
        public int ControlGroup = -1;
        public float FoodRemaining;
        public float MaxFood;
        public bool DemonBurning;
        public byte VisualUpgradeMask; // bit 0=FortifiedMasonry(HP/Armor), bit 1=DamageUpgrade(Firepower), bit 2=TowerCannon(Age4/Gunpowder)
        public bool IsStormDamaged; // Weather-cracked neutral village building repairable by player villagers
        public int LastRepairerTeam = -1;
        public bool GateLocked;
        public float GateOpenProgress;
        public int EnterpriseId = -1;
        public int HostileToTeamsMask;
        public float SelfDefenseCooldown;
        public bool TownBellActive;
    }

    public sealed class ResourceNode
    {
        public int Id;
        public NatureKind Kind;
        public ResourceKind ResourceKind;
        public float X;
        public float Y;
        public float Z;
        public float Rotation;
        public float Scale;
        public float Amount;
        public float MaxAmount;
        public float Radius;
        public bool Depleted;
        public float FallProgress;
    }

    public sealed class AnimalEntity
    {
        public int Id;
        public NatureKind Kind;
        public int Team = -1; // -1 = wild/gaia
        public float X;
        public float Y;
        public float Z;
        public float Vx;
        public float Vz;
        public float Rotation;
        public float Hp;
        public float MaxHp;
        public float FoodRemaining;
        public float Radius;
        public bool IsHostile;
        public bool IsSacred;
        public bool IsMythic;
        public int TreasureId = -1;
        public float AttackDamage;
        public float AttackRange;
        public float HitFlashTimer;
        public UnitAnimState AnimState = UnitAnimState.Idle;
        public float AttackCooldown;
        public float SpecialCooldown;
        public int AttackCounter;
        public int GrappleTargetId = -1;
        public float GrappleTimer;
        public float GrappleTickTimer;
        public Vec2 HomePos;
        public bool HasTargetPos;
        public Vec2 TargetPos;
        public int TargetUnitId = -1;
        public bool Dead;
        public float DeathTimer;
        public float FleeTimer;
        public Vec2 FleeDir;
        public int CarcassNodeId = -1;
        public float WanderTimer;
        public float ProvokedTimer;
    }

    public sealed class ProjectileEntity
    {
        public int Id;
        public ProjectileKind Kind;
        public int Team;
        public float Damage;
        public DamageType DamageType;
        public float BonusVsBuilding;
        public float SplashRadius;
        public Vec3 StartPos;
        public Vec3 Pos;
        public Vec3 TargetPos;
        public int TargetId = -1;
        public PendingTargetType TargetType;
        public float Speed;
        public float ArcHeight;
        public float Progress;
        public bool Hit;
        public bool IsFlaming;
        public float CurveOffset;
        public int SourceUnitId = -1;
        public int SourceAnimalId = -1;
        public float EffectSlow;
        public float EffectBurn;
        public float EffectStun;
        public float KnockbackForce;
    }

    public sealed class LavaFissureEntity
    {
        public int Id;
        public int Team;
        public int SourceUnitId;
        public float StartX;
        public float StartZ;
        public float EndX;
        public float EndZ;
        public float Width;
        public float Life;
        public float MaxLife;
        public float Dps;
        public float TickTimer;
    }

    public sealed class SolarSunEntity
    {
        public int Id;
        public int Team;
        public int CasterUnitId;
        public float X;
        public float Y;
        public float Z;
        public float Age;
        public float MaxLife;
        public bool Detonated;
    }

    public sealed class TsunamiWaveEntity
    {
        public int Id;
        public int Team;
        public int CasterUnitId;
        public float X;
        public float Y;
        public float Z;
        public float DirX;
        public float DirZ;
        public float Width;
        public float Age;
        public float MaxLife;
        public float Speed;
        public float Damage;
        public bool IsBlood;
        public readonly HashSet<int> HitUnitIds = new();
    }

    public sealed class BlizzardZoneEntity
    {
        public int Id;
        public int Team;
        public float X;
        public float Z;
        public float Radius;
        public float Duration;
        public float MaxDuration;
        public float Dps;
        public float TickAccum;
    }

    public sealed class TreasureEntity
    {
        public int Id;
        public TreasureKind Kind;
        public string Name = "";
        public string Kanji = "";
        public string Description = "";
        public float X;
        public float Y;
        public float Z;
        public float Rotation;
        public float Radius;
        public readonly List<int> GuardianIds = new List<int>(4);
        public bool Claimed;
        public int ClaimedBy = -1;
        public Resources RewardResources;
        public float RewardSpirit;
        public bool HasRewardUnit;
        public UnitKind RewardUnit;
        public int RewardUnitCount;
        public string RewardSummary = "";
    }

    public sealed class SolarRevealBeacon
    {
        public int Id;
        public int Team;
        public float X;
        public float Z;
        public float Radius;
        public float TimeRemaining;
    }

    public sealed class SacredSiteEntity
    {
        public int Id;
        public float X;
        public float Z;
        public string Name = "";
        public int OwnerTeam = -1;
        public int CapturingTeam = -1;
        public float Progress;
        public bool Contested;
        public float Radius = 7.5f;
    }

    public struct PlayerStats
    {
        public int UnitsTrained;
        public int UnitsLost;
        public int EnemiesKilled;
        public int BuildingsBuilt;
        public int BuildingsRazed;
        public Resources ResourcesGathered;
    }

    public sealed class PlayerState
    {
        public int Team;
        public int AllianceId;
        public CivId Civ;
        public string Name = "";
        public int Age = 1;
        public int AgeUpInProgress; // 0 = none, else target age 2..4
        public Resources Resources;
        public float Spirit;
        public float MaxSpirit = 150f;
        public readonly float[] BrushCooldowns = new float[4];
        public int Population;
        public int PopCap;
        public int MaxPopCap = 100;
        public int DemonCount;
        public int DemonCap = 15;
        public readonly HashSet<TechId> ResearchedTechs = new HashSet<TechId>();
        public readonly HashSet<TechId> TechsInProgress = new HashSet<TechId>();
        public bool HasHeroSaved;
        public UnitKind HeroSavedKind;
        public int HeroSavedLevel;
        public float HeroSavedXp;
        public bool SunmoGiftUnlocked;
        public float SunmoGiftCooldown;
        public float AltarPrayerCooldown;
        public float TownGuardCooldown;
        public float CommanderCooldown;
        public float Alignment; // -500 (Oni) .. +500 (Kitsune)
        public readonly HashSet<int> KitsuneGrantedTiers = new HashSet<int>();
        public readonly HashSet<int> OniGrantedTiers = new HashSet<int>();
        public readonly List<int> KitsuneBonusUnitIds = new List<int>(8);
        public readonly List<int> OniBonusUnitIds = new List<int>(8);
        public PlayerStats Stats;
        public bool Defeated;
    }

    public struct SimEvent
    {
        public SimEventType Type;
        public int Team;
        public Vec3 Pos;
        public int EntityId;
        public string Detail;
    }

    public sealed class SamuraiQuestState
    {
        public SamuraiQuestPhase Phase = SamuraiQuestPhase.Inactive;
        public int AcceptedByTeam = -1;
        public int SamuraiUnitId = -1;
        public int WifeUnitId = -1;
        public Vec2 HousePos;
        public Vec2 CampPos;
        public readonly List<int> BanditIds = new List<int>(6);
        public int BanditsAlive;
        public readonly bool[] DiscoveredByTeam = new bool[TeamConstants.MaxPlayableTeams];
    }

    public sealed class EdoiaQuestState
    {
        public EdoiaQuestPhase Phase = EdoiaQuestPhase.Inactive;
        public int AcceptedByTeam = -1;
        public Vec2 EdoiaCenter;
        public Vec2 ShumonCenter;
        public readonly List<int> ShumonBuildingIds = new List<int>(8);
        public readonly List<int> ShumonUnitIds = new List<int>(12);
        public int ShumonRemaining;
        public float NextRaidTime = 600f;
        public float NextEdoiaHarassTime = 150f;
        public readonly bool[] DiscoveredByTeam = new bool[TeamConstants.MaxPlayableTeams];
    }

    public sealed class PeasantQuestState
    {
        public int Id;
        public string SettlementName = "";
        public float X;
        public float Z;
        public bool IsHuntQuest; // false = donate, true = hunt
        public byte Status; // 0=available, 1=active, 2=completed, 3=failed
        public float RequestWood;
        public float RequestFood;
        public float RequestStone;
        public byte RewardKind; // 0=join_villagers, 1=gift_army, 2=gift_resources
        public string RewardLabel = "";
        public string Title = "";
        public string Description = "";
        public readonly List<int> PeasantUnitIds = new List<int>(4);
        public readonly List<int> BuildingIds = new List<int>(4);
        public readonly List<int> PredatorAnimalIds = new List<int>(4);
        public int AcceptedByTeam = -1;
        public bool RewardGranted;
        public Resources GrantedReward;
        public float DeclineCooldown;
        public readonly bool[] DiscoveredByTeam = new bool[TeamConstants.MaxPlayableTeams];
    }

    public sealed class NeutralEnterpriseEntity
    {
        public const int MaxWorkersPerEnterprise = 2;
        public const float DefaultEnterpriseReserve = 2000f;

        public int Id;
        public EnterpriseKind Kind;
        public string Name = "";
        public string Description = "";
        public float X;
        public float Z;
        public int MainBuildingId = -1;
        public readonly List<int> BuildingIds = new List<int>(4);
        public readonly List<int> PeasantUnitIds = new List<int>(4);
        public byte Status; // 0 = Available, 1 = Active (Hunting Threats), 2 = Completed (Allied & Gatherable), 3 = Failed / Razed
        public int AlliedTeam = -1;
        public float ResourceRemaining = DefaultEnterpriseReserve;
        public float MaxResource = DefaultEnterpriseReserve;
        public bool RewardGranted;
        public Resources GrantedReward;
        public Vec2 WorkFacePos;
        public Vec2 WorkSlot0;
        public Vec2 WorkSlot1;
        public bool HasWorkSpots;
        public int WorkersCount;
        public string TaskKind = "hunt"; // "hunt" or "donate" or "repair"
        public int ReqWood;
        public int ReqFood;
        public int ReqStone;
        public int ReqGold;
        public readonly List<int> ThreatAnimalIds = new List<int>(4);
        public readonly List<int> ThreatUnitIds = new List<int>(4);
        public Vec2 ThreatCenter;
        public int ThreatsAlive;
        public int AcceptedByTeam = -1;
        public int LastAttackerTeam = -1;
        public readonly float[] DeclineCooldownByTeam = new float[TeamConstants.MaxPlayableTeams];
        public readonly bool[] DiscoveredByTeam = new bool[TeamConstants.MaxPlayableTeams];

        public ResourceKind YieldKind => Kind switch
        {
            EnterpriseKind.Sawmill => ResourceKind.Wood,
            EnterpriseKind.GoldMine => ResourceKind.Gold,
            _ => ResourceKind.Food,
        };
    }

    public sealed class QuestDialogPrompt
    {
        public int Id;
        public int Team = -1;
        public string Speaker = "";
        public string Title = "";
        public string Text = "";
        public string QuestKind = "";
        public bool HasTargetPos;
        public Vec2 TargetPos;
        public int QuestId = -1;
        public int PeasantQuestId = -1;
        public string AcceptLabel = "";
        public bool CanAccept;
        public string DeclineLabel = "";
    }

    public sealed class GameConfig
    {
        public GameMode Mode = GameMode.Skirmish;
        public int PlayerCount = 2;
        public CivId PlayerCiv = CivId.Oda;
        public CivId AiCiv = CivId.Takeda;
        public CivId[]? SlotCivs;
        public int[]? HumanTeams;
        public int[]? ActiveTeams;
        public int[]? TeamAlliances;
        public bool DiplomacyMode = false;
        public int LocalTeam = 0;
        public string?[]? PlayerNames;
        public DifficultyLevel Difficulty = DifficultyLevel.Normal;
        public int StartingAge = 1;
        public Resources? StartingResources;
        public int PopulationLimit = 100;
        public int Seed = 1337;
        public bool RevealMap = false;
        public bool EnableSacredVictory = false;
    }

    // =========================================================================
    // THREAD-SAFE IMMUTABLE RENDER SNAPSHOT (20 Hz worker -> 60-144 FPS Godot)
    // =========================================================================

    public readonly struct UnitSnap
    {
        public readonly int Id;
        public readonly UnitKind Kind;
        public readonly byte Team;
        public readonly CivId Civ;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float Rotation;
        public readonly float Hp;
        public readonly float MaxHp;
        public readonly float Radius;
        public readonly UnitAnimState AnimState;
        public readonly float AnimTime;
        public readonly OrderKind OrderKind;
        public readonly Stance Stance;
        public readonly FormationKind Formation;
        public readonly float HitFlashTimer;
        public readonly VillagerTool GatherTool;
        public readonly byte HeroLevel;
        public readonly float HeroMana;
        public readonly float HeroMaxMana;
        public readonly float SkillCd0;
        public readonly float SkillCd1;
        public readonly float SkillCd2;
        public readonly float SkillCd3;
        public readonly int PossessingTargetId;
        public readonly float PossessProgress;
        public readonly int BeingPossessedById;
        public readonly int DanceDrainedById;
        public readonly int DevourVictimId;
        public readonly float DevourProgress;
        public readonly float AttackProgress;
        public readonly float EffectiveAttack;
        public readonly int GarrisonedInId;
        public readonly uint StatusFlags; // bitmask for visual shaders/overlays

        // StatusFlag bits
        public const uint FlagGarrisoned = 1u << 0;
        public const uint FlagStealthed = 1u << 1;
        public const uint FlagFlying = 1u << 2;
        public const uint FlagBurning = 1u << 3;
        public const uint FlagPoisoned = 1u << 4;
        public const uint FlagBuffed = 1u << 5;
        public const uint FlagInvulnerable = 1u << 6;
        public const uint FlagCursed = 1u << 7;
        public const uint FlagSolarBuff = 1u << 8;
        public const uint FlagDemonCopy = 1u << 9;
        public const uint FlagJorogumoMutated = 1u << 10;
        public const uint FlagOndekoSpinning = 1u << 11;
        public const uint FlagDancingTrance = 1u << 12;
        public const uint FlagPossessed = 1u << 13;
        public const uint FlagShiroDismounted = 1u << 14;
        public const uint FlagCharged = 1u << 15;
        public const uint FlagStunned = 1u << 16;
        public const uint FlagEyesAwakened = 1u << 17;
        public const uint FlagSelected = 1u << 18;
        public const uint FlagSquadCommander = 1u << 19;
        public const uint FlagCommanderAura = 1u << 20;
        public const uint FlagCaptiveTied = 1u << 21;
        public const uint FlagHuntingSpear = 1u << 22;
        public const uint FlagStanceDefensive = 1u << 23;
        public const uint FlagStanceStandGround = 1u << 24;
        public const uint FlagCarryFood = 1u << 25;
        public const uint FlagCarryMineral = 1u << 26;
        public const uint FlagRegenOrb = 1u << 27;
        public const uint FlagTanzenDemonBlood = 1u << 28;
        public const uint FlagTanzenSpinning = 1u << 29;
        public const uint FlagTanzenWindup = 1u << 30;
        public const uint FlagFrozen = 1u << 31;

        public UnitSnap(UnitEntity u, float effectiveAttack = -1f)
        {
            Id = u.Id;
            Kind = u.Kind;
            Team = (byte)u.Team;
            Civ = u.Civ;
            X = u.X;
            Y = u.Y;
            Z = u.Z;
            Rotation = u.Rotation;
            Hp = u.Hp;
            MaxHp = u.MaxHp;
            Radius = u.Radius;
            AnimState = u.AnimState;
            AnimTime = u.AnimTime;
            OrderKind = u.Order.Kind;
            Stance = u.Stance;
            Formation = u.Formation;
            HitFlashTimer = u.HitFlashTimer;
            GatherTool = u.GatherTool;
            HeroLevel = (byte)u.HeroLevel;
            HeroMana = u.HeroMana;
            HeroMaxMana = u.HeroMaxMana;
            SkillCd0 = u.HeroSkillCooldowns[0];
            SkillCd1 = u.HeroSkillCooldowns[1];
            SkillCd2 = u.HeroSkillCooldowns[2];
            SkillCd3 = u.HeroSkillCooldowns[3];
            PossessingTargetId = u.PossessingTargetId;
            PossessProgress = u.PossessProgress;
            BeingPossessedById = u.BeingPossessedById;
            DanceDrainedById = u.DanceDrainedById;
            DevourVictimId = u.DevourVictimId >= 0 ? u.DevourVictimId : u.FeastVictimId;
            DevourProgress = u.DevourVictimId >= 0 ? u.DevourProgress : u.FeastProgress;
            if (u.PendingAttackTimer > 0f)
                AttackProgress = Math.Clamp(1.0f - u.PendingAttackTimer / MathF.Max(0.06f, u.PendingAttackDuration), 0.01f, 0.99f);
            else if (u.AttackReleaseTimer > 0f)
                AttackProgress = 1.0f + Math.Clamp(1.0f - u.AttackReleaseTimer / 0.36f, 0.0f, 0.99f);
            else
                AttackProgress = 0.0f;
            EffectiveAttack = effectiveAttack >= 0f ? effectiveAttack : GameData.GetUnit(u.Kind).Attack;
            GarrisonedInId = u.GarrisonedInId;

            uint flags = 0;
            if (u.GarrisonedInId >= 0) flags |= FlagGarrisoned;
            if (u.StealthTimer > 0f) flags |= FlagStealthed;
            if (u.FlyingTimer > 0f || u.Kind == UnitKind.KansaiDragon) flags |= FlagFlying;
            if (u.BurnTimer > 0f) flags |= FlagBurning;
            if (u.PoisonTimer > 0f) flags |= FlagPoisoned;
            if (u.BuffTimer > 0f || u.RegenOrbTimer > 0f) flags |= FlagBuffed;
            if (u.InvulnerableTimer > 0f) flags |= FlagInvulnerable;
            if (u.CurseTimer > 0f) flags |= FlagCursed;
            if (u.SolarBuffTimer > 0f) flags |= FlagSolarBuff;
            if (u.IsDemonCopy) flags |= FlagDemonCopy;
            if (u.JorogumoMutated) flags |= FlagJorogumoMutated;
            if (u.OndekoSpinning) flags |= FlagOndekoSpinning;
            if (u.DanceTranceTimer > 0f) flags |= FlagDancingTrance;
            if (u.PossessedByTeam >= 0) flags |= FlagPossessed;
            if (u.ShiroDismountedTimer > 0f) flags |= FlagShiroDismounted;
            if (u.IsCharged) flags |= FlagCharged;
            if (u.StunTimer > 0f) flags |= FlagStunned;
            if (u.EyesAwakened) flags |= FlagEyesAwakened;
            if (u.Selected) flags |= FlagSelected;
            if (u.IsSquadCommander) flags |= FlagSquadCommander;
            if (u.CommanderAuraTimer > 0f) flags |= FlagCommanderAura;
            if (u.IsCaptiveTied) flags |= FlagCaptiveTied;
            if (u.Kind == UnitKind.Villager && u.GatherTool == VillagerTool.Spear) flags |= FlagHuntingSpear;
            if (u.Stance == Stance.Defensive) flags |= FlagStanceDefensive;
            if (u.Stance == Stance.StandGround) flags |= FlagStanceStandGround;
            if (u.HasCarryKind && u.CarryKind == ResourceKind.Food) flags |= FlagCarryFood;
            if (u.HasCarryKind && (u.CarryKind == ResourceKind.Gold || u.CarryKind == ResourceKind.Stone)) flags |= FlagCarryMineral;
            if (u.RegenOrbTimer > 0f) flags |= FlagRegenOrb;
            if (u.TanzenDemonBloodTimer > 0f) flags |= FlagTanzenDemonBlood;
            if (u.TanzenSpinTimer > 0f) flags |= FlagTanzenSpinning;
            if (u.TanzenLeapWindupTimer > 0f) flags |= FlagTanzenWindup;
            if (u.FreezeTimer > 0f) flags |= FlagFrozen;
            StatusFlags = flags;
        }
    }

    public readonly struct BuildingSnap
    {
        public readonly int Id;
        public readonly BuildingKind Kind;
        public readonly byte Team;
        public readonly CivId Civ;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float Rotation;
        public readonly float Hp;
        public readonly float MaxHp;
        public readonly float Radius;
        public readonly bool IsConstructed;
        public readonly float BuildProgress;
        public readonly float FoodRemaining;
        public readonly float MaxFood;
        public readonly bool DemonBurning;
        public readonly bool GateLocked;
        public readonly float GateOpenProgress;
        public readonly int QueueCount;
        public readonly float FrontQueueProgress;
        public readonly float FrontQueueTotal;
        public readonly int GarrisonCount;
        public readonly bool TownBellActive;
        public readonly int EnterpriseId;
        public readonly byte VisualUpgradeMask;
        public readonly bool IsStormDamaged;
        public readonly bool HasRallyPoint;
        public readonly float RallyX;
        public readonly float RallyZ;
        public readonly RallyTargetKind RallyTargetKind;

        public BuildingSnap(BuildingEntity b)
        {
            Id = b.Id;
            Kind = b.Kind;
            Team = (byte)b.Team;
            Civ = b.Civ;
            X = b.X;
            Y = b.Y;
            Z = b.Z;
            Rotation = b.Rotation;
            Hp = b.Hp;
            MaxHp = b.MaxHp;
            Radius = b.Radius;
            IsConstructed = b.IsConstructed;
            BuildProgress = b.BuildProgress;
            FoodRemaining = b.FoodRemaining;
            MaxFood = b.MaxFood;
            DemonBurning = b.DemonBurning;
            GateLocked = b.GateLocked;
            GateOpenProgress = b.GateOpenProgress;
            QueueCount = b.Queue.Count;
            VisualUpgradeMask = b.VisualUpgradeMask;
            IsStormDamaged = b.IsStormDamaged;
            HasRallyPoint = b.HasRallyPoint;
            RallyX = b.RallyPoint.X;
            RallyZ = b.RallyPoint.Z;
            RallyTargetKind = b.RallyTargetKind;
            if (b.Queue.Count > 0)
            {
                FrontQueueProgress = b.Queue[0].Progress;
                FrontQueueTotal = b.Queue[0].TotalTime;
            }
            else
            {
                FrontQueueProgress = 0f;
                FrontQueueTotal = 0f;
            }
            GarrisonCount = b.GarrisonedUnitIds.Count;
            TownBellActive = b.TownBellActive;
            EnterpriseId = b.EnterpriseId;
        }
    }

    public readonly struct ResourceSnap
    {
        public readonly int Id;
        public readonly NatureKind Kind;
        public readonly ResourceKind ResourceKind;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float Rotation;
        public readonly float Scale;
        public readonly float Amount;
        public readonly float MaxAmount;
        public readonly bool Depleted;
        public readonly float FallProgress;

        public ResourceSnap(ResourceNode r)
        {
            Id = r.Id;
            Kind = r.Kind;
            ResourceKind = r.ResourceKind;
            X = r.X;
            Y = r.Y;
            Z = r.Z;
            Rotation = r.Rotation;
            Scale = r.Scale;
            Amount = r.Amount;
            MaxAmount = r.MaxAmount;
            Depleted = r.Depleted;
            FallProgress = r.FallProgress;
        }
    }

    public readonly struct AnimalSnap
    {
        public readonly int Id;
        public readonly NatureKind Kind;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float Rotation;
        public readonly float Hp;
        public readonly float MaxHp;
        public readonly float FoodRemaining;
        public readonly UnitAnimState AnimState;
        public readonly bool IsHostile;
        public readonly bool IsSacred;
        public readonly bool IsMythic;
        public readonly bool Dead;

        public AnimalSnap(AnimalEntity a)
        {
            Id = a.Id;
            Kind = a.Kind;
            X = a.X;
            Y = a.Y;
            Z = a.Z;
            Rotation = a.Rotation;
            Hp = a.Hp;
            MaxHp = a.MaxHp;
            FoodRemaining = a.FoodRemaining;
            AnimState = a.AnimState;
            IsHostile = a.IsHostile;
            IsSacred = a.IsSacred;
            IsMythic = a.IsMythic;
            Dead = a.Dead;
        }
    }

    public readonly struct ProjectileSnap
    {
        public readonly int Id;
        public readonly ProjectileKind Kind;
        public readonly byte Team;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float TargetX;
        public readonly float TargetY;
        public readonly float TargetZ;
        public readonly float Progress;
        public readonly bool IsFlaming;

        public ProjectileSnap(ProjectileEntity p)
        {
            Id = p.Id;
            Kind = p.Kind;
            Team = (byte)p.Team;
            X = p.Pos.X;
            Y = p.Pos.Y;
            Z = p.Pos.Z;
            TargetX = p.TargetPos.X;
            TargetY = p.TargetPos.Y;
            TargetZ = p.TargetPos.Z;
            Progress = p.Progress;
            IsFlaming = p.IsFlaming;
        }
    }

    public readonly struct LavaFissureSnap
    {
        public readonly int Id;
        public readonly byte Team;
        public readonly float StartX;
        public readonly float StartZ;
        public readonly float EndX;
        public readonly float EndZ;
        public readonly float Width;
        public readonly float Life;
        public readonly float MaxLife;

        public LavaFissureSnap(LavaFissureEntity f)
        {
            Id = f.Id;
            Team = (byte)f.Team;
            StartX = f.StartX;
            StartZ = f.StartZ;
            EndX = f.EndX;
            EndZ = f.EndZ;
            Width = f.Width;
            Life = f.Life;
            MaxLife = f.MaxLife;
        }
    }

    public readonly struct SolarSunSnap
    {
        public readonly int Id;
        public readonly byte Team;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float Age;
        public readonly float MaxLife;
        public readonly bool Detonated;

        public SolarSunSnap(SolarSunEntity s)
        {
            Id = s.Id;
            Team = (byte)s.Team;
            X = s.X;
            Y = s.Y;
            Z = s.Z;
            Age = s.Age;
            MaxLife = s.MaxLife;
            Detonated = s.Detonated;
        }
    }

    public readonly struct TsunamiWaveSnap
    {
        public readonly int Id;
        public readonly byte Team;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float DirX;
        public readonly float DirZ;
        public readonly float Width;
        public readonly float Age;
        public readonly float MaxLife;
        public readonly bool IsBlood;

        public TsunamiWaveSnap(TsunamiWaveEntity w)
        {
            Id = w.Id;
            Team = (byte)w.Team;
            X = w.X;
            Y = w.Y;
            Z = w.Z;
            DirX = w.DirX;
            DirZ = w.DirZ;
            Width = w.Width;
            Age = w.Age;
            MaxLife = w.MaxLife;
            IsBlood = w.IsBlood;
        }
    }

    public readonly struct BlizzardZoneSnap
    {
        public readonly int Id;
        public readonly byte Team;
        public readonly float X;
        public readonly float Z;
        public readonly float Radius;
        public readonly float Progress;
        public readonly float TimeRemaining;

        public BlizzardZoneSnap(BlizzardZoneEntity b)
        {
            Id = b.Id;
            Team = (byte)b.Team;
            X = b.X;
            Z = b.Z;
            Radius = b.Radius;
            Progress = b.MaxDuration > 0.01f ? Math.Clamp(1f - b.Duration / b.MaxDuration, 0f, 1f) : 1f;
            TimeRemaining = b.Duration;
        }
    }

    public readonly struct TreasureSnap
    {
        public readonly int Id;
        public readonly TreasureKind Kind;
        public readonly string Name;
        public readonly string RewardSummary;
        public readonly int GuardiansAlive;
        public readonly float X;
        public readonly float Y;
        public readonly float Z;
        public readonly float Rotation;
        public readonly bool Claimed;
        public readonly int ClaimedBy;

        public TreasureSnap(TreasureEntity t, string? rewardSummary = null, int guardiansAlive = 0)
        {
            Id = t.Id;
            Kind = t.Kind;
            Name = t.Name ?? "";
            RewardSummary = rewardSummary ?? t.RewardSummary ?? "";
            GuardiansAlive = guardiansAlive;
            X = t.X;
            Y = t.Y;
            Z = t.Z;
            Rotation = t.Rotation;
            Claimed = t.Claimed;
            ClaimedBy = t.ClaimedBy;
        }
    }

    public readonly struct SolarRevealSnap
    {
        public readonly int Id;
        public readonly int Team;
        public readonly float X;
        public readonly float Z;
        public readonly float Radius;
        public readonly float TimeRemaining;

        public SolarRevealSnap(SolarRevealBeacon b)
        {
            Id = b.Id;
            Team = b.Team;
            X = b.X;
            Z = b.Z;
            Radius = b.Radius;
            TimeRemaining = b.TimeRemaining;
        }

        public SolarRevealSnap(int id, int team, float x, float z, float radius, float timeRemaining)
        {
            Id = id;
            Team = team;
            X = x;
            Z = z;
            Radius = radius;
            TimeRemaining = timeRemaining;
        }
    }

    public readonly struct SacredSiteSnap
    {
        public readonly int Id;
        public readonly float X;
        public readonly float Z;
        public readonly string Name;
        public readonly int OwnerTeam;
        public readonly int CapturingTeam;
        public readonly float Progress;
        public readonly bool Contested;
        public readonly float Radius;

        public SacredSiteSnap(SacredSiteEntity s)
        {
            Id = s.Id;
            X = s.X;
            Z = s.Z;
            Name = s.Name;
            OwnerTeam = s.OwnerTeam;
            CapturingTeam = s.CapturingTeam;
            Progress = s.Progress;
            Contested = s.Contested;
            Radius = s.Radius;
        }

        public SacredSiteSnap(int id, float x, float z, string name, int ownerTeam, int capturingTeam, float progress, bool contested, float radius)
        {
            Id = id;
            X = x;
            Z = z;
            Name = name;
            OwnerTeam = ownerTeam;
            CapturingTeam = capturingTeam;
            Progress = progress;
            Contested = contested;
            Radius = radius;
        }
    }

    public readonly struct PlayerSnap
    {
        public readonly int Team;
        public readonly int AllianceId;
        public readonly bool HasMarket;
        public readonly byte AlliedMask;
        public readonly byte PendingProposalFromMask;
        public readonly CivId Civ;
        public readonly string Name;
        public readonly int Age;
        public readonly int AgeUpInProgress;
        public readonly Resources Resources;
        public readonly float Spirit;
        public readonly float MaxSpirit;
        public readonly float BloomCd;
        public readonly float ThunderCd;
        public readonly float GaleCd;
        public readonly float SunriseCd;
        public readonly int Population;
        public readonly int PopCap;
        public readonly int MaxPopCap;
        public readonly int DemonCount;
        public readonly int DemonCap;
        public readonly float Alignment;
        public readonly float AltarPrayerCooldown;
        public readonly float TownGuardCooldown;
        public readonly float CommanderCooldown;
        public readonly bool HasActiveCommander;
        public readonly bool SunmoGiftUnlocked;
        public readonly float SunmoGiftCooldown;
        public readonly bool Defeated;
        public readonly int ResearchedTechCount;
        public readonly int EnemiesKilled;
        public readonly int UnitsLost;
        public readonly float MarketFee;

        public PlayerSnap(PlayerState p, bool hasActiveCommander = false, bool hasMarket = false,
            byte alliedMask = 0, byte pendingProposalFromMask = 0)
        {
            Team = p.Team;
            AllianceId = p.AllianceId;
            HasMarket = hasMarket;
            AlliedMask = alliedMask;
            PendingProposalFromMask = pendingProposalFromMask;
            Civ = p.Civ;
            Name = p.Name;
            Age = p.Age;
            AgeUpInProgress = p.AgeUpInProgress;
            Resources = p.Resources;
            Spirit = p.Spirit;
            MaxSpirit = p.MaxSpirit;
            BloomCd = p.BrushCooldowns[0];
            ThunderCd = p.BrushCooldowns[1];
            GaleCd = p.BrushCooldowns[2];
            SunriseCd = p.BrushCooldowns[3];
            Population = p.Population;
            PopCap = p.PopCap;
            MaxPopCap = p.MaxPopCap;
            DemonCount = p.DemonCount;
            DemonCap = p.DemonCap;
            Alignment = p.Alignment;
            AltarPrayerCooldown = p.AltarPrayerCooldown;
            TownGuardCooldown = p.TownGuardCooldown;
            CommanderCooldown = p.CommanderCooldown;
            HasActiveCommander = hasActiveCommander;
            SunmoGiftUnlocked = p.SunmoGiftUnlocked;
            SunmoGiftCooldown = p.SunmoGiftCooldown;
            Defeated = p.Defeated;
            ResearchedTechCount = p.ResearchedTechs.Count;
            EnemiesKilled = p.Stats.EnemiesKilled;
            UnitsLost = p.Stats.UnitsLost;
            MarketFee = RtsSimulation.ComputePlayerMarketFee(p);
        }

        public PlayerSnap(
            int team, CivId civ, string name, int age, int ageUpInProgress, Resources resources,
            float spirit, float maxSpirit, float bloomCd, float thunderCd, float galeCd, float sunriseCd,
            int population, int popCap, int maxPopCap, float alignment,
            float altarPrayerCooldown, float townGuardCooldown, bool sunmoGiftUnlocked, float sunmoGiftCooldown,
            bool defeated, int researchedTechCount, int enemiesKilled, int unitsLost,
            int demonCount = 0, int demonCap = 15, float marketFee = RtsSimulation.BaseMarketCommission,
            float commanderCooldown = 0f, bool hasActiveCommander = false,
            int allianceId = 0, bool hasMarket = false, byte alliedMask = 0, byte pendingProposalFromMask = 0)
        {
            Team = team;
            AllianceId = allianceId;
            HasMarket = hasMarket;
            AlliedMask = alliedMask;
            PendingProposalFromMask = pendingProposalFromMask;
            Civ = civ;
            Name = name;
            Age = age;
            AgeUpInProgress = ageUpInProgress;
            Resources = resources;
            Spirit = spirit;
            MaxSpirit = maxSpirit;
            BloomCd = bloomCd;
            ThunderCd = thunderCd;
            GaleCd = galeCd;
            SunriseCd = sunriseCd;
            Population = population;
            PopCap = popCap;
            MaxPopCap = maxPopCap;
            DemonCount = demonCount;
            DemonCap = demonCap;
            Alignment = alignment;
            AltarPrayerCooldown = altarPrayerCooldown;
            TownGuardCooldown = townGuardCooldown;
            CommanderCooldown = commanderCooldown;
            HasActiveCommander = hasActiveCommander;
            SunmoGiftUnlocked = sunmoGiftUnlocked;
            SunmoGiftCooldown = sunmoGiftCooldown;
            Defeated = defeated;
            ResearchedTechCount = researchedTechCount;
            EnemiesKilled = enemiesKilled;
            UnitsLost = unitsLost;
            MarketFee = age >= 4 ? 0f : marketFee;
        }
    }

    public readonly struct TeamDialogSnap
    {
        public readonly int Id;
        public readonly int Team;
        public readonly string Speaker;
        public readonly string Title;
        public readonly string Text;
        public readonly string QuestKind;
        public readonly float TargetX;
        public readonly float TargetZ;
        public readonly bool HasTarget;
        public readonly int QuestId;
        public readonly string AcceptLabel;
        public readonly string DeclineLabel;
        public readonly bool CanAccept;

        public bool HasDialog => Id > 0 && (!string.IsNullOrEmpty(Title) || !string.IsNullOrEmpty(Text));

        public TeamDialogSnap(QuestDialogPrompt p, int fallbackTeam)
        {
            Id = p.Id;
            Team = p.Team >= 0 ? p.Team : fallbackTeam;
            Speaker = p.Speaker ?? "";
            Title = p.Title ?? "";
            Text = p.Text ?? "";
            QuestKind = p.QuestKind ?? "";
            TargetX = p.TargetPos.X;
            TargetZ = p.TargetPos.Z;
            HasTarget = p.HasTargetPos;
            QuestId = p.QuestId >= 0 ? p.QuestId : p.PeasantQuestId;
            AcceptLabel = p.AcceptLabel ?? "";
            DeclineLabel = p.DeclineLabel ?? "";
            CanAccept = p.CanAccept;
        }
    }

    public readonly struct EnterpriseSnap
    {
        public readonly int Id;
        public readonly EnterpriseKind Kind;
        public readonly string Name;
        public readonly string Description;
        public readonly float X;
        public readonly float Z;
        public readonly int BuildingId;
        public readonly byte Status;
        public readonly int AlliedTeam;
        public readonly float ResourceRemaining;
        public readonly float MaxResource;
        public readonly string TaskKind;
        public readonly int ReqWood;
        public readonly int ReqFood;
        public readonly int ReqStone;
        public readonly int ReqGold;
        public readonly int ThreatsAlive;
        public readonly bool ThreatsAreBandits;
        public readonly float ThreatX;
        public readonly float ThreatZ;
        public readonly byte DiscoveredMask;
        public readonly int WorkersCount;
        public readonly int MaxWorkers;

        public EnterpriseSnap(NeutralEnterpriseEntity e)
        {
            Id = e.Id;
            Kind = e.Kind;
            Name = e.Name ?? "";
            Description = e.Description ?? "";
            X = e.X;
            Z = e.Z;
            BuildingId = e.MainBuildingId;
            Status = e.Status;
            AlliedTeam = e.AlliedTeam;
            ResourceRemaining = e.ResourceRemaining;
            MaxResource = e.MaxResource;
            TaskKind = e.TaskKind ?? "hunt";
            ReqWood = e.ReqWood;
            ReqFood = e.ReqFood;
            ReqStone = e.ReqStone;
            ReqGold = e.ReqGold;
            ThreatsAlive = e.ThreatsAlive;
            ThreatsAreBandits = e.ThreatUnitIds.Count > 0;
            ThreatX = e.ThreatCenter.X;
            ThreatZ = e.ThreatCenter.Z;
            byte mask = 0;
            for (int t = 0; t < TeamConstants.MaxPlayableTeams && t < e.DiscoveredByTeam.Length; t++)
                if (e.DiscoveredByTeam[t]) mask |= (byte)(1 << t);
            DiscoveredMask = mask;
            WorkersCount = e.WorkersCount;
            MaxWorkers = NeutralEnterpriseEntity.MaxWorkersPerEnterprise;
        }
    }

    public readonly struct QuestHintSnap
    {
        public readonly string Id;
        public readonly string Kind;
        public readonly float X;
        public readonly float Z;
        public readonly bool Active;
        public readonly bool Completed;
        public readonly byte DiscoveredMask;

        public QuestHintSnap(string id, string kind, float x, float z, bool active, bool completed, byte discoveredMask = 0)
        {
            Id = id;
            Kind = kind;
            X = x;
            Z = z;
            Active = active;
            Completed = completed;
            DiscoveredMask = discoveredMask;
        }
    }

    /// <summary>
    /// Immutable snapshot published by the 20 Hz simulation thread and read lock-free by the Godot render thread.
    /// </summary>
    public sealed class RenderSnapshot
    {
        public int Tick;
        public float ElapsedSeconds;
        public bool Paused;
        public float GameSpeed;
        public bool AiEnabled;
        public int Winner = -1;
        public int WinningAllianceId = -1;
        public byte WinningTeamsMask;
        public bool DiplomacyMode;
        public int PlayerCount;
        public int FogVersion;
        public float SunmoPeaceTimer;
        public int SunmoPeaceCasterTeam = -1;
        public int SacredVictoryTeam = -1;
        public float SacredVictoryTimer;
        public string VictoryReason = "";
        public float MarketWoodPrice = 100f;
        public float MarketFoodPrice = 100f;
        public float MarketStonePrice = 100f;
        public SamuraiQuestPhase SamuraiQuestPhase;
        public EdoiaQuestPhase EdoiaQuestPhase;
        public string ActiveDialogTitle = "";
        public string ActiveDialogText = "";

        public TeamDialogSnap[] TeamDialogs = new TeamDialogSnap[TeamConstants.MaxPlayableTeams];
        public EnterpriseSnap[] Enterprises = Array.Empty<EnterpriseSnap>();
        public QuestHintSnap[] QuestHints = Array.Empty<QuestHintSnap>();

        public PlayerSnap[] Players = Array.Empty<PlayerSnap>();
        public UnitSnap[] Units = Array.Empty<UnitSnap>();
        public BuildingSnap[] Buildings = Array.Empty<BuildingSnap>();
        public ResourceSnap[] Resources = Array.Empty<ResourceSnap>();
        public AnimalSnap[] Animals = Array.Empty<AnimalSnap>();
        public ProjectileSnap[] Projectiles = Array.Empty<ProjectileSnap>();
        public LavaFissureSnap[] LavaFissures = Array.Empty<LavaFissureSnap>();
        public SolarSunSnap[] SolarSuns = Array.Empty<SolarSunSnap>();
        public TsunamiWaveSnap[] TsunamiWaves = Array.Empty<TsunamiWaveSnap>();
        public BlizzardZoneSnap[] BlizzardZones = Array.Empty<BlizzardZoneSnap>();
        public TreasureSnap[] Treasures = Array.Empty<TreasureSnap>();
        public SacredSiteSnap[] SacredSites = Array.Empty<SacredSiteSnap>();
        public SolarRevealSnap[] SolarReveals = Array.Empty<SolarRevealSnap>();
    }

    /// <summary>
    /// Replicated world-state snapshot container used by multiplayer clients when applying
    /// keyframe or delta binary packets produced by <see cref="WorldSnapshotCodec"/>.
    /// </summary>
    public sealed class WorldSnapshotState
    {
        public int Tick;
        public float ElapsedSeconds;
        public int Winner = -1;
        public int WinningAllianceId = -1;
        public byte WinningTeamsMask;
        public bool DiplomacyMode;
        public int PlayerCount = 2;
        public int SacredVictoryTeam = -1;
        public float SacredVictoryTimer;
        public string VictoryReason = "";
        public PlayerSnap[] Players = Array.Empty<PlayerSnap>();
        public SacredSiteSnap[] SacredSites = Array.Empty<SacredSiteSnap>();
        public SolarRevealSnap[] SolarReveals = Array.Empty<SolarRevealSnap>();
        public bool HasKeyframe;
    }

    /// <summary>
    /// Compact little-endian binary codec for keyframe & delta world-state replication
    /// (4 Celestial Brush cooldowns, Sacred Sites, Sacred Victory countdown, VictoryReason, SolarRevealBeacons).
    /// </summary>
    public static class WorldSnapshotCodec
    {
        private const uint Magic = 0x314D4B4Fu; // "OKM1"
        private const byte FormatVersion = 1;
        private const byte FlagDelta = 1 << 0;
        private const byte MaskHeader = 1 << 0;
        private const byte MaskPlayers = 1 << 1;
        private const byte MaskSacredSites = 1 << 2;
        private const byte MaskSolarReveals = 1 << 3;

        public static byte[] SerializeKeyframe(RenderSnapshot snap) => SerializeInternal(snap, null);

        public static byte[] SerializeDelta(RenderSnapshot curr, RenderSnapshot? prev) =>
            SerializeInternal(curr, prev);

        private static byte[] SerializeInternal(RenderSnapshot curr, RenderSnapshot? prev)
        {
            bool isDelta = prev != null;
            byte sectionMask;
            if (!isDelta)
            {
                sectionMask = MaskHeader | MaskPlayers | MaskSacredSites | MaskSolarReveals;
            }
            else
            {
                sectionMask = 0;
                if (HeaderChanged(curr, prev!)) sectionMask |= MaskHeader;
                if (PlayersChanged(curr.Players, prev!.Players)) sectionMask |= MaskPlayers;
                if (SacredSitesChanged(curr.SacredSites, prev!.SacredSites)) sectionMask |= MaskSacredSites;
                if (SolarRevealsChanged(curr.SolarReveals, prev!.SolarReveals)) sectionMask |= MaskSolarReveals;
            }

            using var ms = new MemoryStream(256);
            using var bw = new BinaryWriter(ms, Encoding.UTF8, leaveOpen: true);

            bw.Write(Magic);
            bw.Write(FormatVersion);
            bw.Write((byte)(isDelta ? FlagDelta : 0));
            bw.Write(sectionMask);
            bw.Write(curr.Tick);
            bw.Write(curr.ElapsedSeconds);

            if ((sectionMask & MaskHeader) != 0)
            {
                bw.Write((sbyte)curr.Winner);
                bw.Write((sbyte)curr.WinningAllianceId);
                bw.Write(curr.WinningTeamsMask);
                bw.Write(curr.DiplomacyMode);
                bw.Write((byte)Math.Clamp(curr.PlayerCount, 0, 8));
                bw.Write((sbyte)curr.SacredVictoryTeam);
                bw.Write(curr.SacredVictoryTimer);
                bw.Write(curr.VictoryReason ?? "");
            }

            if ((sectionMask & MaskPlayers) != 0)
            {
                int pCount = Math.Min(curr.Players.Length, TeamConstants.TotalTeams);
                bw.Write((byte)pCount);
                for (int i = 0; i < pCount; i++)
                {
                    ref readonly var p = ref curr.Players[i];
                    bw.Write((byte)p.Team);
                    bw.Write((byte)Math.Clamp(p.AllianceId, 0, 255));
                    bw.Write(p.HasMarket);
                    bw.Write(p.AlliedMask);
                    bw.Write(p.PendingProposalFromMask);
                    bw.Write((byte)p.Civ);
                    bw.Write(p.Name ?? "");
                    bw.Write((byte)p.Age);
                    bw.Write((byte)p.AgeUpInProgress);
                    bw.Write(p.Resources.Wood);
                    bw.Write(p.Resources.Food);
                    bw.Write(p.Resources.Gold);
                    bw.Write(p.Resources.Stone);
                    bw.Write(p.Spirit);
                    bw.Write(p.MaxSpirit);
                    bw.Write(p.BloomCd);
                    bw.Write(p.ThunderCd);
                    bw.Write(p.GaleCd);
                    bw.Write(p.SunriseCd);
                    bw.Write((short)Math.Clamp(p.Population, 0, short.MaxValue));
                    bw.Write((short)Math.Clamp(p.PopCap, 0, short.MaxValue));
                    bw.Write((short)Math.Clamp(p.MaxPopCap, 0, short.MaxValue));
                    bw.Write(p.Alignment);
                    bw.Write(p.Defeated);
                }
            }

            if ((sectionMask & MaskSacredSites) != 0)
            {
                int sCount = Math.Min(curr.SacredSites.Length, 32);
                bw.Write((byte)sCount);
                for (int i = 0; i < sCount; i++)
                {
                    ref readonly var s = ref curr.SacredSites[i];
                    bw.Write(s.Id);
                    bw.Write(s.X);
                    bw.Write(s.Z);
                    bw.Write(s.Name ?? "");
                    bw.Write((sbyte)s.OwnerTeam);
                    bw.Write((sbyte)s.CapturingTeam);
                    bw.Write(s.Progress);
                    bw.Write(s.Contested);
                    bw.Write(s.Radius);
                }
            }

            if ((sectionMask & MaskSolarReveals) != 0)
            {
                int bCount = Math.Min(curr.SolarReveals.Length, 256);
                bw.Write((ushort)bCount);
                for (int i = 0; i < bCount; i++)
                {
                    ref readonly var b = ref curr.SolarReveals[i];
                    bw.Write(b.Id);
                    bw.Write((sbyte)b.Team);
                    bw.Write(b.X);
                    bw.Write(b.Z);
                    bw.Write(b.Radius);
                    bw.Write(b.TimeRemaining);
                }
            }

            bw.Flush();
            return ms.ToArray();
        }

        public static bool Apply(byte[]? data, WorldSnapshotState target)
        {
            if (data == null || data.Length < 15 || target == null)
                return false;

            try
            {
                using var ms = new MemoryStream(data, writable: false);
                using var br = new BinaryReader(ms, Encoding.UTF8, leaveOpen: true);

                uint magic = br.ReadUInt32();
                byte version = br.ReadByte();
                byte flags = br.ReadByte();
                byte sectionMask = br.ReadByte();
                if (magic != Magic || version != FormatVersion)
                    return false;

                bool isDelta = (flags & FlagDelta) != 0;
                if (isDelta && !target.HasKeyframe)
                    return false;

                int tick = br.ReadInt32();
                float elapsed = br.ReadSingle();

                int winner = target.Winner;
                int winningAllianceId = target.WinningAllianceId;
                byte winningTeamsMask = target.WinningTeamsMask;
                bool diplomacyMode = target.DiplomacyMode;
                int playerCount = target.PlayerCount;
                int sacredTeam = target.SacredVictoryTeam;
                float sacredTimer = target.SacredVictoryTimer;
                string victoryReason = target.VictoryReason;

                if ((sectionMask & MaskHeader) != 0)
                {
                    winner = br.ReadSByte();
                    winningAllianceId = br.ReadSByte();
                    winningTeamsMask = br.ReadByte();
                    diplomacyMode = br.ReadBoolean();
                    playerCount = br.ReadByte();
                    sacredTeam = br.ReadSByte();
                    sacredTimer = br.ReadSingle();
                    victoryReason = br.ReadString();
                }

                PlayerSnap[]? players = null;
                if ((sectionMask & MaskPlayers) != 0)
                {
                    int pCount = br.ReadByte();
                    if (pCount > TeamConstants.TotalTeams) return false;
                    players = new PlayerSnap[pCount];
                    for (int i = 0; i < pCount; i++)
                    {
                        int team = br.ReadByte();
                        int allianceId = br.ReadByte();
                        bool hasMarket = br.ReadBoolean();
                        byte alliedMask = br.ReadByte();
                        byte pendingMask = br.ReadByte();
                        var civ = (CivId)br.ReadByte();
                        string name = br.ReadString();
                        int age = br.ReadByte();
                        int ageUp = br.ReadByte();
                        var res = new Resources(br.ReadSingle(), br.ReadSingle(), br.ReadSingle(), br.ReadSingle());
                        float spirit = br.ReadSingle();
                        float maxSpirit = br.ReadSingle();
                        float bloomCd = br.ReadSingle();
                        float thunderCd = br.ReadSingle();
                        float galeCd = br.ReadSingle();
                        float sunriseCd = br.ReadSingle();
                        int pop = br.ReadInt16();
                        int popCap = br.ReadInt16();
                        int maxPopCap = br.ReadInt16();
                        float alignment = br.ReadSingle();
                        bool defeated = br.ReadBoolean();
                        players[i] = new PlayerSnap(
                            team, civ, name, age, ageUp, res, spirit, maxSpirit,
                            bloomCd, thunderCd, galeCd, sunriseCd,
                            pop, popCap, maxPopCap, alignment,
                            0f, 0f, false, 0f, defeated, 0, 0, 0,
                            0, 15, RtsSimulation.BaseMarketCommission, 0f, false,
                            allianceId, hasMarket, alliedMask, pendingMask);
                    }
                }

                SacredSiteSnap[]? sites = null;
                if ((sectionMask & MaskSacredSites) != 0)
                {
                    int sCount = br.ReadByte();
                    if (sCount > 32) return false;
                    sites = new SacredSiteSnap[sCount];
                    for (int i = 0; i < sCount; i++)
                    {
                        int id = br.ReadInt32();
                        float x = br.ReadSingle();
                        float z = br.ReadSingle();
                        string name = br.ReadString();
                        int owner = br.ReadSByte();
                        int capturing = br.ReadSByte();
                        float progress = br.ReadSingle();
                        bool contested = br.ReadBoolean();
                        float radius = br.ReadSingle();
                        sites[i] = new SacredSiteSnap(id, x, z, name, owner, capturing, progress, contested, radius);
                    }
                }

                SolarRevealSnap[]? reveals = null;
                if ((sectionMask & MaskSolarReveals) != 0)
                {
                    int bCount = br.ReadUInt16();
                    if (bCount > 256) return false;
                    reveals = new SolarRevealSnap[bCount];
                    for (int i = 0; i < bCount; i++)
                    {
                        int id = br.ReadInt32();
                        int team = br.ReadSByte();
                        float x = br.ReadSingle();
                        float z = br.ReadSingle();
                        float radius = br.ReadSingle();
                        float timeRem = br.ReadSingle();
                        reveals[i] = new SolarRevealSnap(id, team, x, z, radius, timeRem);
                    }
                }

                // Commit atomically only after full buffer validation succeeds
                target.Tick = tick;
                target.ElapsedSeconds = elapsed;
                target.Winner = winner;
                target.WinningAllianceId = winningAllianceId;
                target.WinningTeamsMask = winningTeamsMask;
                target.DiplomacyMode = diplomacyMode;
                target.PlayerCount = playerCount;
                target.SacredVictoryTeam = sacredTeam;
                target.SacredVictoryTimer = sacredTimer;
                target.VictoryReason = victoryReason;
                if (players != null) target.Players = players;
                if (sites != null) target.SacredSites = sites;
                if (reveals != null) target.SolarReveals = reveals;
                if (!isDelta) target.HasKeyframe = true;
                return true;
            }
            catch
            {
                return false;
            }
        }

        private static bool HeaderChanged(RenderSnapshot a, RenderSnapshot b) =>
            a.Winner != b.Winner ||
            a.WinningAllianceId != b.WinningAllianceId ||
            a.WinningTeamsMask != b.WinningTeamsMask ||
            a.DiplomacyMode != b.DiplomacyMode ||
            a.PlayerCount != b.PlayerCount ||
            a.SacredVictoryTeam != b.SacredVictoryTeam ||
            MathF.Abs(a.SacredVictoryTimer - b.SacredVictoryTimer) > 0.005f ||
            !string.Equals(a.VictoryReason, b.VictoryReason, StringComparison.Ordinal);

        private static bool PlayersChanged(PlayerSnap[] a, PlayerSnap[] b)
        {
            if (a.Length != b.Length) return true;
            for (int i = 0; i < a.Length; i++)
            {
                ref readonly var pa = ref a[i];
                ref readonly var pb = ref b[i];
                if (pa.Age != pb.Age || pa.AgeUpInProgress != pb.AgeUpInProgress ||
                    pa.AllianceId != pb.AllianceId || pa.HasMarket != pb.HasMarket ||
                    pa.AlliedMask != pb.AlliedMask || pa.PendingProposalFromMask != pb.PendingProposalFromMask ||
                    pa.Population != pb.Population || pa.PopCap != pb.PopCap || pa.Defeated != pb.Defeated ||
                    MathF.Abs(pa.Spirit - pb.Spirit) > 0.01f ||
                    MathF.Abs(pa.BloomCd - pb.BloomCd) > 0.01f ||
                    MathF.Abs(pa.ThunderCd - pb.ThunderCd) > 0.01f ||
                    MathF.Abs(pa.GaleCd - pb.GaleCd) > 0.01f ||
                    MathF.Abs(pa.SunriseCd - pb.SunriseCd) > 0.01f ||
                    MathF.Abs(pa.Resources.Wood - pb.Resources.Wood) > 0.25f ||
                    MathF.Abs(pa.Resources.Food - pb.Resources.Food) > 0.25f ||
                    MathF.Abs(pa.Resources.Gold - pb.Resources.Gold) > 0.25f ||
                    MathF.Abs(pa.Resources.Stone - pb.Resources.Stone) > 0.25f ||
                    MathF.Abs(pa.Alignment - pb.Alignment) > 0.25f)
                    return true;
            }
            return false;
        }

        private static bool SacredSitesChanged(SacredSiteSnap[] a, SacredSiteSnap[] b)
        {
            if (a.Length != b.Length) return true;
            for (int i = 0; i < a.Length; i++)
            {
                ref readonly var sa = ref a[i];
                ref readonly var sb = ref b[i];
                if (sa.Id != sb.Id || sa.OwnerTeam != sb.OwnerTeam || sa.CapturingTeam != sb.CapturingTeam ||
                    sa.Contested != sb.Contested || MathF.Abs(sa.Progress - sb.Progress) > 0.002f)
                    return true;
            }
            return false;
        }

        private static bool SolarRevealsChanged(SolarRevealSnap[] a, SolarRevealSnap[] b)
        {
            if (a.Length != b.Length) return true;
            for (int i = 0; i < a.Length; i++)
            {
                ref readonly var ra = ref a[i];
                ref readonly var rb = ref b[i];
                if (ra.Id != rb.Id || ra.Team != rb.Team ||
                    MathF.Abs(ra.X - rb.X) > 0.02f || MathF.Abs(ra.Z - rb.Z) > 0.02f ||
                    MathF.Abs(ra.Radius - rb.Radius) > 0.02f || MathF.Abs(ra.TimeRemaining - rb.TimeRemaining) > 0.02f)
                    return true;
            }
            return false;
        }
    }

    public static class EnumCodec
    {
        private static readonly Dictionary<string, CivId> CivMap = new(StringComparer.OrdinalIgnoreCase)
        {
            ["oda"] = CivId.Oda,
            ["takeda"] = CivId.Takeda,
            ["tokugawa"] = CivId.Tokugawa,
            ["iga"] = CivId.Iga,
            ["uesugi"] = CivId.Uesugi,
        };

        private static readonly string[] CivNames = { "oda", "takeda", "tokugawa", "iga", "uesugi" };

        private static readonly Dictionary<string, UnitKind> UnitMap = new(StringComparer.OrdinalIgnoreCase)
        {
            ["villager"] = UnitKind.Villager,
            ["ashigaru"] = UnitKind.Ashigaru,
            ["samurai"] = UnitKind.Samurai,
            ["yumi"] = UnitKind.Yumi,
            ["cavalry"] = UnitKind.Cavalry,
            ["shinobi"] = UnitKind.Shinobi,
            ["sohei"] = UnitKind.Sohei,
            ["teppo"] = UnitKind.Teppo,
            ["daimyo"] = UnitKind.Daimyo,
            ["ozutsu"] = UnitKind.Ozutsu,
            ["oda_tanegashima"] = UnitKind.OdaTanegashima,
            ["takeda_akazonae"] = UnitKind.TakedaAkazonae,
            ["tokugawa_hatamoto"] = UnitKind.TokugawaHatamoto,
            ["iga_jonin"] = UnitKind.IgaJonin,
            ["uesugi_yamabushi"] = UnitKind.UesugiYamabushi,
            ["hero_onijutsu"] = UnitKind.HeroOnijutsu,
            ["hero_dzumamoto"] = UnitKind.HeroDzumamoto,
            ["hero_shiro"] = UnitKind.HeroShiro,
            ["demon_akuryo"] = UnitKind.DemonAkuryo,
            ["demon_jorogumo"] = UnitKind.DemonJorogumo,
            ["demon_ondeko"] = UnitKind.DemonOndeko,
            ["demon_suuiba"] = UnitKind.DemonSuuiba,
            ["kansai_dragon"] = UnitKind.KansaiDragon,
            ["terracotta_warrior"] = UnitKind.TerracottaWarrior,
            ["quest_samurai"] = UnitKind.QuestSamurai,
            ["quest_wife"] = UnitKind.QuestWife,
            ["bandit_raider"] = UnitKind.BanditRaider,
            ["edoia_villager"] = UnitKind.EdoiaVillager,
            ["shumon_rider"] = UnitKind.ShumonRider,
            ["peaceful_peasant"] = UnitKind.PeacefulPeasant,
            ["hero_tanzen"] = UnitKind.HeroTanzen,
            ["hero_yukihime"] = UnitKind.HeroYukihime,
            ["ram_bomb_cart"] = UnitKind.RamBombCart,
        };

        private static readonly string[] UnitNames =
        {
            "villager", "ashigaru", "samurai", "yumi", "cavalry", "shinobi", "sohei", "teppo", "daimyo", "ozutsu",
            "oda_tanegashima", "takeda_akazonae", "tokugawa_hatamoto", "iga_jonin", "uesugi_yamabushi",
            "hero_onijutsu", "hero_dzumamoto", "hero_shiro",
            "demon_akuryo", "demon_jorogumo", "demon_ondeko", "demon_suuiba",
            "kansai_dragon", "terracotta_warrior", "quest_samurai", "quest_wife",
            "bandit_raider", "edoia_villager", "shumon_rider", "peaceful_peasant", "hero_tanzen",
            "hero_yukihime", "ram_bomb_cart",
        };

        private static readonly Dictionary<string, BuildingKind> BuildingMap = new(StringComparer.OrdinalIgnoreCase)
        {
            ["town_center"] = BuildingKind.TownCenter,
            ["house"] = BuildingKind.House,
            ["mill"] = BuildingKind.Mill,
            ["lumber_camp"] = BuildingKind.LumberCamp,
            ["mining_camp"] = BuildingKind.MiningCamp,
            ["farm"] = BuildingKind.Farm,
            ["dojo"] = BuildingKind.Dojo,
            ["archery"] = BuildingKind.Archery,
            ["stable"] = BuildingKind.Stable,
            ["forge"] = BuildingKind.Forge,
            ["shrine"] = BuildingKind.Shrine,
            ["market"] = BuildingKind.Market,
            ["watch_tower"] = BuildingKind.WatchTower,
            ["wall"] = BuildingKind.Wall,
            ["gate"] = BuildingKind.Gate,
            ["castle"] = BuildingKind.Castle,
            ["hero_altar"] = BuildingKind.HeroAltar,
            ["demon_barracks"] = BuildingKind.DemonBarracks,
            ["siege_workshop"] = BuildingKind.SiegeWorkshop,
        };

        private static readonly string[] BuildingNames =
        {
            "town_center", "house", "mill", "lumber_camp", "mining_camp", "farm", "dojo", "archery", "stable",
            "forge", "shrine", "market", "watch_tower", "wall", "gate", "castle", "hero_altar", "demon_barracks",
            "siege_workshop",
        };

        private static readonly string[] NatureNames =
        {
            "tree_sakura", "tree_bamboo", "tree_maple", "tree_pine", "gold_mine", "stone_mine", "berry_bush",
            "deer", "fox", "amaterasu_wolf", "oni", "tengu", "kitsune", "kappa", "wolf",
        };

        private static readonly Dictionary<string, TechId> TechMap = new(StringComparer.OrdinalIgnoreCase);
        private static readonly string[] TechNames =
        {
            "straw_sandals", "tc_village_watch", "tc_clan_banner", "tc_imperial_edict",
            "house_hearth", "house_tatami", "house_tile_roof", "house_clan_quarter",
            "mill_irrigation", "mill_terrace_paddy", "mill_waterwheel", "mill_imperial_granary",
            "lumber_iron_hatchet", "bamboo_forestry", "lumber_sawmill", "lumber_cedar_guild",
            "mining_iron_picks", "mining_gold_sluice", "mining_quarry_chisels", "mining_deep_shafts",
            "farm_seed_selection", "farm_fertilizer", "farm_double_crop", "farm_golden_harvest",
            "dojo_yari_drills", "dojo_kendo_stance", "bushido", "ninja_arts", "dojo_master_swordsmen",
            "archery_bamboo_fletching", "archery_fire_arrows", "teppo_drills",
            "takeda_steeds", "stable_barding", "stable_shock_charge",
            "tamahagane", "oyoroi_armor", "yumi_archery", "forge_folded_steel", "forge_tosei_gusoku",
            "shrine_purification", "shinto_blessing", "shrine_celestial_grace",
            "market_caravans", "market_za_guilds", "market_shogun_mint",
            "tower_watchfire", "tower_stone_base", "tower_matchlock_posts",
            "wall_plaster_coat", "wall_fortified_ishigaki", "wall_shogun_bastion",
            "stone_base", "castle_archers", "castle_siege_engineers",
            "hero_vitality_1", "hero_mastery_1", "hero_ascension_2",
        };

        private static readonly string[] BrushNames = { "bloom", "thunder", "gale", "sunrise" };
        private static readonly string[] ResourceNames = { "wood", "food", "gold", "stone" };
        private static readonly string[] AnimNames =
        {
            "Idle", "Walk", "Run", "Fly", "Attack", "Attack2", "Chop", "Mine", "Farm", "Forage",
            "Butcher", "Build", "Carry", "CastSlam", "CastSummon", "CastDevour", "Emerge", "Statue",
            "Awaken", "Transform", "Eat", "DanceSpin", "Leap", "Death", "ThrowBomb",
        };

        private static readonly string[] ProjectileNames =
        {
            "none", "arrow", "shuriken", "boulder", "musket_ball", "spirit_bolt", "oni_magma_rock",
            "tengu_wind_blade", "tengu_cyclone", "kitsune_foxfire", "kitsune_curse_orb",
            "kappa_water_orb", "solar_orb", "dragon_fireball", "shiro_arrow", "hunting_spear",
            "fire_bomb",
        };

        private static readonly string[] EventNames =
        {
            "arrow_fired", "fire_arrow_fired", "musket_fired", "shuriken_fired", "ozutsu_fired",
            "melee_hit", "projectile_hit", "iaido_crit", "charge_impact", "parry_clash", "smoke_dash",
            "war_cry", "heal_pulse", "wood_chop", "tree_fell", "mine_hit", "farm_gather", "forage_gather",
            "butcher_gather", "build_hammer", "building_complete", "building_destroyed", "unit_trained",
            "unit_died", "age_up", "tech_researched", "under_attack", "resource_dropoff", "brush_bloom",
            "brush_thunder", "brush_gale", "amaterasu_blessing", "treasure_claimed", "yokai_oni_slam",
            "yokai_tengu_gale", "yokai_kitsune_fire", "yokai_kappa_grab", "yokai_kappa_bite",
            "hero_summoned", "hero_level_up", "hero_lava_fissure", "hero_terracotta_horde",
            "terracotta_eye_ignite", "hero_devour_grab", "hero_devour", "hero_demon_legion",
            "hero_solar_orbs", "hero_solar_aegis", "hero_eclipse_curse", "hero_solar_zenith_start",
            "hero_solar_zenith_strike", "hero_dragon_flight", "hero_dragon_fireball", "hero_arrow_hail",
            "hero_dragon_split", "hero_dragon_reunite", "quest_accepted", "quest_updated", "quest_completed",
            "quest_failed", "quest_samurai_depart", "shumon_raid", "sunmo_gift", "shinobi_stealth",
            "farm_occupied", "karma_shift", "peasant_plunder", "demon_possess_start", "demon_possess",
            "demon_possess_emerge", "demon_jorogumo_morph", "demon_jorogumo_impale", "demon_jorogumo_eat",
            "demon_poison_tick", "demon_ondeko_dance", "demon_ondeko_spin", "demon_suuiba_leap",
            "demon_suuiba_blood_nova", "demon_feast_kill", "toast_notice",
            "brush_sunrise", "sacred_site_captured", "sacred_victory_started", "sacred_victory_broken",
            "corpse_blast_launch",
            "hero_tanzen_windup", "hero_tanzen_leap", "hero_tanzen_water_slash", "hero_tanzen_decapitate",
            "hero_tanzen_spin", "hero_tanzen_deflect", "hero_tanzen_tsunami", "hero_tanzen_blood_ult",
            "hero_tanzen_blood_eat",
            "hero_yukihime_slash", "hero_yukihime_lance", "hero_yukihime_ward",
            "hero_yukihime_blizzard", "hero_yukihime_zero",
            "ram_cart_explode", "ram_cart_defused",
            "diplomacy_proposal", "diplomacy_formed", "diplomacy_broken", "diplomacy_betrayal",
        };

        static EnumCodec()
        {
            for (int i = 0; i < TechNames.Length; i++)
            {
                TechMap[TechNames[i]] = (TechId)i;
            }
        }

        public static bool TryParseCiv(string s, out CivId id) => CivMap.TryGetValue(s ?? "", out id);
        public static string ToKey(CivId id) => CivNames[(int)id];

        public static bool TryParseUnit(string s, out UnitKind k) => UnitMap.TryGetValue(s ?? "", out k);
        public static string ToKey(UnitKind k) => UnitNames[(int)k];

        public static bool TryParseBuilding(string s, out BuildingKind k) => BuildingMap.TryGetValue(s ?? "", out k);
        public static string ToKey(BuildingKind k) => BuildingNames[(int)k];

        public static string ToKey(NatureKind k) => NatureNames[(int)k];

        public static bool TryParseTech(string s, out TechId t) => TechMap.TryGetValue(s ?? "", out t);
        public static string ToKey(TechId t) => TechNames[(int)t];

        public static bool TryParseBrush(string s, out BrushPowerId id)
        {
            if (string.Equals(s, "bloom", StringComparison.OrdinalIgnoreCase)) { id = BrushPowerId.Bloom; return true; }
            if (string.Equals(s, "thunder", StringComparison.OrdinalIgnoreCase)) { id = BrushPowerId.Thunder; return true; }
            if (string.Equals(s, "gale", StringComparison.OrdinalIgnoreCase)) { id = BrushPowerId.Gale; return true; }
            if (string.Equals(s, "sunrise", StringComparison.OrdinalIgnoreCase)) { id = BrushPowerId.Sunrise; return true; }
            id = BrushPowerId.Bloom;
            return false;
        }
        public static string ToKey(BrushPowerId id) => BrushNames[(int)id];

        public static bool TryParseResource(string s, out ResourceKind r)
        {
            if (string.Equals(s, "wood", StringComparison.OrdinalIgnoreCase)) { r = ResourceKind.Wood; return true; }
            if (string.Equals(s, "food", StringComparison.OrdinalIgnoreCase)) { r = ResourceKind.Food; return true; }
            if (string.Equals(s, "gold", StringComparison.OrdinalIgnoreCase)) { r = ResourceKind.Gold; return true; }
            if (string.Equals(s, "stone", StringComparison.OrdinalIgnoreCase)) { r = ResourceKind.Stone; return true; }
            r = ResourceKind.Wood;
            return false;
        }
        public static string ToKey(ResourceKind r) => ResourceNames[(int)r];

        public static bool TryParseDifficulty(string s, out DifficultyLevel d)
        {
            if (string.Equals(s, "easy", StringComparison.OrdinalIgnoreCase)) { d = DifficultyLevel.Easy; return true; }
            if (string.Equals(s, "hard", StringComparison.OrdinalIgnoreCase)) { d = DifficultyLevel.Hard; return true; }
            d = DifficultyLevel.Normal;
            return true;
        }

        public static bool TryParseGameMode(string s, out GameMode m)
        {
            if (string.Equals(s, "training", StringComparison.OrdinalIgnoreCase)) { m = GameMode.Training; return true; }
            if (string.Equals(s, "tutorial", StringComparison.OrdinalIgnoreCase)) { m = GameMode.Tutorial; return true; }
            if (string.Equals(s, "stresstest400", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(s, "stress_test_400", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(s, "stress", StringComparison.OrdinalIgnoreCase))
            {
                m = GameMode.StressTest400;
                return true;
            }
            m = GameMode.Skirmish;
            return true;
        }

        public static bool TryParseStance(string s, out Stance st)
        {
            if (string.Equals(s, "defensive", StringComparison.OrdinalIgnoreCase)) { st = Stance.Defensive; return true; }
            if (string.Equals(s, "stand_ground", StringComparison.OrdinalIgnoreCase)) { st = Stance.StandGround; return true; }
            st = Stance.Aggressive;
            return true;
        }

        public static bool TryParseFormation(string s, out FormationKind f)
        {
            if (string.Equals(s, "box", StringComparison.OrdinalIgnoreCase)) { f = FormationKind.Box; return true; }
            if (string.Equals(s, "staggered", StringComparison.OrdinalIgnoreCase)) { f = FormationKind.Staggered; return true; }
            f = FormationKind.Line;
            return true;
        }

        public static string ToKey(UnitAnimState a) => AnimNames[(int)a];
        public static string ToKey(ProjectileKind p) => ProjectileNames[(int)p];
        public static string ToKey(SimEventType e) => EventNames[(int)e];
    }
}
