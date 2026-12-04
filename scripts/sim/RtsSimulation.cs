using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Threading;

namespace KamisOfSengoku.Sim
{
    public enum SimCommandKind : byte
    {
        Move,
        AttackUnit,
        AttackBuilding,
        HuntAnimal,
        Gather,
        GatherFarm,
        Build,
        Repair,
        Train,
        Research,
        AgeUp,
        CastBrush,
        CastHeroSkill,
        PrayAltar,
        ToggleGateLock,
        SetStance,
        SetFormation,
        Trade,
        ActivateStealth,
        CastSunmoGift,
        CallTownGuards,
        Garrison,
        Ungarrison,
        AdjustKarma,
        SetRevealMap,
        SandboxSpawnUnit,
        SandboxPlaceBuilding,
        SummonSquadCommander,
        SandboxAddResources,
        SandboxSetAge,
        SandboxAdjustKarma,
        SandboxRefillSpirit,
        SandboxSetAiEnabled,
        SandboxDeleteSelected,
        SandboxResetKarma,
        SandboxResetCooldowns,
        Stop,
        Patrol,
        SetRallyPoint,
        DismissDialog,
        AcceptQuest,
        GatherEnterprise,
        MoveFormationSlots,
        SummonTownGuard,
        DemolishBuilding,
        TownBell,
        UngarrisonUnit,
        SummonCommanderFromBuilding,
        DetonateCart,
        MarketTribute,
        DiplomacyPropose,
        DiplomacyRespond,
        DiplomacyBreak,
        CancelPartnerAttack,
    }

    public struct SimCommand
    {
        public SimCommandKind Kind;
        public int Team;
        public int[]? Ids;
        public float[]? TargetXs;
        public float[]? TargetZs;
        public float[]? TargetRots;
        public int EntityId;
        public int SlotIndex;
        public int TargetKind;
        public int TargetId;
        public float X;
        public float Z;
        public float Rotation;
        public bool Flag;
        public UnitKind UnitKind;
        public BuildingKind BuildingKind;
        public TechId TechId;
        public BrushPowerId BrushPower;
        public ResourceKind ResourceKind;
        public Stance Stance;
        public FormationKind Formation;
        public string? Text;
        public bool EnforceTeamOwnership;
        public bool Queued;
    }

    public sealed partial class RtsSimulation : ISimCommandHost
    {
        public const float FixedTimestep = 0.05f; // 20 Hz
        public const float MarketBasePriceInitial = 100f;
        public const float MarketBasePriceMin = 30f;
        public const float MarketBasePriceMax = 340f;
        public const float MarketBuyPriceStep = 12f;
        public const float MarketSellPriceStep = 10f;
        public const float MarketPriceDriftPerSec = 0.18f;
        public const float BaseMarketCommission = 0.30f;

        private const int MaxQueuedOrders = 16;
        private const float DeathDespawnSeconds = 3.5f;
        private const float TreeFallSeconds = 1.85f;
        private const float BaseSpiritRegen = 0.14f;
        private const float SoheiSpiritRate = 0.16f;
        private const float AmaterasuBlessingCooldown = 20.0f;
        private const float AmaterasuBlessingRadius = 9.0f;
        private const float AmaterasuHealAmount = 20f;
        private const float AmaterasuSpiritBonus = 26f;

        public GameConfig Config { get; }
        public MapData Map { get; }
        public NavGrid Nav { get; }
        public FogOfWar Fog { get; }
        public int Tick { get; private set; }
        public float ElapsedSeconds { get; private set; }
        public bool Paused { get; set; }
        private volatile bool _pauseStateDirty;
        public float GameSpeed { get; private set; } = 1.0f;
        public int Winner { get; private set; } = -1;
        public int WinningAllianceId { get; private set; } = -1;
        public byte WinningTeamsMask { get; private set; }
        public int SacredVictoryTeam { get; private set; } = -1;
        public float SacredVictoryTimer { get; private set; }
        public string VictoryReason { get; private set; } = "";
        public float SunmoPeaceTimer { get; private set; }
        public int SunmoPeaceCasterTeam { get; private set; } = -1;

        public PlayerState[] Players { get; } = new PlayerState[TeamConstants.TotalTeams];
        public List<UnitEntity> Units { get; } = new List<UnitEntity>(512);
        public List<BuildingEntity> Buildings { get; } = new List<BuildingEntity>(128);
        public List<ResourceNode> Resources { get; } = new List<ResourceNode>(512);
        public List<AnimalEntity> Animals { get; } = new List<AnimalEntity>(64);
        public List<TreasureEntity> Treasures { get; } = new List<TreasureEntity>(8);
        public List<ProjectileEntity> Projectiles { get; } = new List<ProjectileEntity>(128);
        public List<LavaFissureEntity> LavaFissures { get; } = new List<LavaFissureEntity>(16);
        public List<SolarSunEntity> SolarSuns { get; } = new List<SolarSunEntity>(8);
        public List<TsunamiWaveEntity> TsunamiWaves { get; } = new List<TsunamiWaveEntity>(8);
        public List<BlizzardZoneEntity> BlizzardZones { get; } = new List<BlizzardZoneEntity>(8);
        public List<SacredSiteEntity> SacredSites { get; } = new List<SacredSiteEntity>(4);
        public List<SolarRevealBeacon> SolarReveals { get; } = new List<SolarRevealBeacon>(8);
        public List<NeutralEnterpriseEntity> Enterprises { get; } = new List<NeutralEnterpriseEntity>(8);
        public SamuraiQuestState SamuraiQuest => _samuraiQuest;
        public EdoiaQuestState EdoiaQuest => _edoiaQuest;
        public IReadOnlyList<PeasantQuestState> PeasantQuests => _peasantQuests;

        // O(1) lookup tables
        private readonly Dictionary<int, UnitEntity> _unitById = new(512);
        private readonly Dictionary<int, BuildingEntity> _buildingById = new(128);
        private readonly Dictionary<int, ResourceNode> _resourceById = new(1200);
        private readonly Dictionary<int, AnimalEntity> _animalById = new(64);
        private readonly Dictionary<int, NeutralEnterpriseEntity> _enterpriseById = new(8);

        // O(1) spatial hash & dedicated non-overlapping scratch buffers (zero re-entrancy / zero GC)
        private readonly UnitSpatialHash _spatial = new();
        private readonly ResourceSpatialHash _resourceSpatial = new();
        private readonly List<int> _resScratch = new(32);
        private readonly List<int> _spatialScratch = new(64);
        private readonly List<int> _hardColScratch = new(32);
        private readonly List<int> _hardColDirtyA = new(128);
        private readonly List<int> _hardColDirtyB = new(128);
        private int[] _hardColTouchedStamp = new int[512];
        private int[] _hardColDirtyStamp = new int[512];
        private int _hardColStamp;
        private int _hardColPassStamp;
        private readonly List<int> _cleaveScratch = new(32);
        private readonly List<UnitEntity> _cleaveTargets = new(32);
        private readonly List<int> _hatamotoAuraScratch = new(32);
        private readonly List<int> _daimyoAuraScratch = new(32);
        private readonly List<int> _deathFeastScratch = new(32);
        private readonly List<int> _retaliateScratch = new(32);
        private readonly List<int> _fireAuraScratch = new(32);
        private readonly List<UnitEntity> _fireAuraTargets = new(32);
        private readonly List<int> _ondekoScratch = new(32);
        private readonly List<UnitEntity> _ondekoTargets = new(32);
        private readonly List<int> _suuibaScratch = new(32);
        private readonly List<UnitEntity> _suuibaTargets = new(32);
        private readonly List<int> _projSplashScratch = new(32);
        private readonly List<UnitEntity> _projSplashTargets = new(32);
        private readonly List<int> _fissureScratch = new(32);
        private readonly List<UnitEntity> _fissureTargets = new(32);
        private readonly List<int> _sunScratch = new(64);
        private readonly List<UnitEntity> _sunTargets = new(64);
        private readonly List<int> _brushScratch = new(64);
        private readonly List<UnitEntity> _brushTargets = new(64);
        private readonly List<Vec2> _sharedPathBuf = new(64);
        private readonly List<int> _cmdIdScratch = new(64);
        private readonly Dictionary<int, float> _peasantAmbientTimers = new(64);
        private readonly Dictionary<int, UnitAnimState> _peasantIdleTask = new(64);

        private readonly List<StrategicAi> _ais = new(TeamConstants.MaxPlayableTeams);
        private readonly HashSet<int> _humanTeams = new();
        private readonly int[] _activeTeams;
        private readonly bool[,] _alliedMatrix = new bool[TeamConstants.MaxPlayableTeams, TeamConstants.MaxPlayableTeams];
        private readonly bool[,] _pendingProposalMatrix = new bool[TeamConstants.MaxPlayableTeams, TeamConstants.MaxPlayableTeams];
        private readonly float[,] _betrayalPromptCooldown = new float[TeamConstants.MaxPlayableTeams, TeamConstants.MaxPlayableTeams];
        private readonly float[,] _aiBetrayedGrudge = new float[TeamConstants.MaxPlayableTeams, TeamConstants.MaxPlayableTeams];
        private readonly byte[] _alliedMasksScratch = new byte[TeamConstants.MaxPlayableTeams];
        private readonly long[] _commandsExecutedByTeam = new long[TeamConstants.TotalTeams];
        private long _rejectedTeamCommands;
        private volatile bool _aiEnabled;
        public bool AiEnabled => _aiEnabled;
        public int AiCount => _ais.Count;
        public long GetCommandsExecutedForTeam(int team) =>
            (team >= 0 && team < _commandsExecutedByTeam.Length) ? Interlocked.Read(ref _commandsExecutedByTeam[team]) : 0;
        public long RejectedTeamCommands => Interlocked.Read(ref _rejectedTeamCommands);
        private Mulberry32 _rng;

        private int _nextId = 1;
        private int _nextDialogId = 1;
        private bool _navDirty;
        private float _navRebuildCooldown;
        private int _pathsComputedThisTick;
        private const int MaxPathsPerTick = 48;

        private readonly float[] _lastUnderAttackTime = new float[TeamConstants.TotalTeams];
        private readonly float[] _lastPopCapWarnTime = new float[TeamConstants.TotalTeams];
        public float[] MarketBasePrices { get; } =
        {
            MarketBasePriceInitial, // Wood
            MarketBasePriceInitial, // Food
            MarketBasePriceInitial, // Gold (unused)
            MarketBasePriceInitial, // Stone
        };
        private float _amaterasuBlessingTimer;
        private float _questAccum;
        private readonly QuestDialogPrompt?[] _teamDialogs = new QuestDialogPrompt?[TeamConstants.MaxPlayableTeams];
        private readonly float[] _teamDialogTimers = new float[TeamConstants.MaxPlayableTeams];

        private readonly SamuraiQuestState _samuraiQuest = new();
        private readonly EdoiaQuestState _edoiaQuest = new();
        private readonly List<PeasantQuestState> _peasantQuests = new(10);
        private readonly List<(UnitKind kind, int team)> _fallenUnits = new(64);
        private readonly HashSet<int> _covenantAlertedTeams = new();

        private readonly ConcurrentQueue<SimCommand> _cmdQueue = new();
        private readonly ConcurrentQueue<SimEvent> _eventQueue = new();
        private RenderSnapshot _latestSnapshot;

        public RtsSimulation(GameConfig? config = null)
        {
            Config = config ?? new GameConfig();
            if (Config.Mode == GameMode.StressTest400)
            {
                Config.PlayerCount = 4;
                Config.StartingAge = 4;
                Config.PopulationLimit = 300;
                Config.RevealMap = true;
            }
            else if (Config.Mode == GameMode.Training)
            {
                Config.PopulationLimit = Math.Max(Config.PopulationLimit, 200);
                Config.RevealMap = true;
            }
            else if (Config.Mode == GameMode.Tutorial)
            {
                Config.PlayerCount = 2;
                Config.StartingAge = 1;
                Config.PopulationLimit = Math.Max(Config.PopulationLimit, 80);
                Config.RevealMap = false;
            }

            Config.PlayerCount = Math.Clamp(Config.PlayerCount, 2, TeamConstants.MaxPlayableTeams);
            Config.StartingAge = Math.Clamp(Config.StartingAge, 1, 4);
            _aiEnabled = Config.Mode != GameMode.Training && Config.Mode != GameMode.Tutorial;

            if (Config.ActiveTeams != null && Config.ActiveTeams.Length > 0)
            {
                _activeTeams = Config.ActiveTeams;
                int maxActive = 1;
                for (int i = 0; i < _activeTeams.Length; i++)
                {
                    if (_activeTeams[i] > maxActive && _activeTeams[i] < TeamConstants.MaxPlayableTeams)
                        maxActive = _activeTeams[i];
                }
                if (maxActive + 1 > Config.PlayerCount)
                    Config.PlayerCount = Math.Clamp(maxActive + 1, 2, TeamConstants.MaxPlayableTeams);
            }
            else
            {
                _activeTeams = new int[Config.PlayerCount];
                for (int i = 0; i < Config.PlayerCount; i++) _activeTeams[i] = i;
            }

            if (Config.HumanTeams != null && Config.HumanTeams.Length > 0)
            {
                foreach (int ht in Config.HumanTeams) _humanTeams.Add(ht);
            }
            else
            {
                _humanTeams.Add(0);
            }

            Array.Fill(_lastUnderAttackTime, -999f);
            Array.Fill(_lastPopCapWarnTime, -999f);
            _rng = new Mulberry32(Config.Seed ^ unchecked((int)0x9E3779B9));
            Map = MapGenerator.Generate(Config.Seed, Config.PlayerCount, Config.DiplomacyMode ? null : Config.TeamAlliances);
            Nav = new NavGrid(Map);
            Fog = new FogOfWar(Map, Config.RevealMap || Config.Mode == GameMode.Training, Config.LocalTeam);

            CivId[] defaultCycle = { Config.PlayerCiv, Config.AiCiv, CivId.Tokugawa, CivId.Iga, CivId.Uesugi, CivId.Oda };
            var activeSet = new HashSet<int>(_activeTeams);

            for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
            {
                CivId civ = (Config.SlotCivs != null && t < Config.SlotCivs.Length) ? Config.SlotCivs[t] : defaultCycle[t];
                string defaultName = _humanTeams.Contains(t) ? (t == 0 ? "Игрок" : $"Игрок {t + 1}") : $"Сёгунат ИИ {t + 1}";
                string name = (Config.PlayerNames != null && t < Config.PlayerNames.Length && !string.IsNullOrEmpty(Config.PlayerNames[t]))
                    ? Config.PlayerNames[t]! : defaultName;
                Players[t] = CreatePlayerState(t, civ, name);
                int aid = t + 1;
                if (!Config.DiplomacyMode && Config.TeamAlliances != null && t < Config.TeamAlliances.Length && Config.TeamAlliances[t] > 0)
                    aid = Config.TeamAlliances[t];
                Players[t].AllianceId = aid;
                if (!activeSet.Contains(t)) Players[t].Defeated = true;
            }
            for (int a = 0; a < TeamConstants.MaxPlayableTeams; a++)
            {
                for (int b = 0; b < TeamConstants.MaxPlayableTeams; b++)
                {
                    if (a == b) _alliedMatrix[a, b] = true;
                    else if (!Config.DiplomacyMode && Players[a].AllianceId > 0 && Players[a].AllianceId == Players[b].AllianceId)
                        _alliedMatrix[a, b] = true;
                }
            }
            Players[TeamConstants.NeutralEdoia] = CreatePlayerState(TeamConstants.NeutralEdoia, CivId.Uesugi, "Племя Эдуя");
            Players[TeamConstants.NeutralShumon] = CreatePlayerState(TeamConstants.NeutralShumon, CivId.Takeda, "Кочевники Шумоны");
            Players[TeamConstants.NeutralQuest] = CreatePlayerState(TeamConstants.NeutralQuest, CivId.Tokugawa, "Самурай усадьбы");
            Players[TeamConstants.NeutralPeasants] = CreatePlayerState(TeamConstants.NeutralPeasants, CivId.Oda, "Мирные жители");

            foreach (int t in _activeTeams)
            {
                if (!_humanTeams.Contains(t))
                    _ais.Add(new StrategicAi(t, Config.Difficulty));
            }
            _aiEnabled = Config.Mode != GameMode.Training && Config.Mode != GameMode.Tutorial && _ais.Count > 0;

            SpawnInitialWorld(activeSet);
            SpawnQuestSettlements();
            SpawnPeasantSettlements();
            SpawnNeutralEnterprises();
            SpawnSacredSites();
            SpawnTreasuresAndGuardians();

            if (Config.Mode == GameMode.StressTest400)
            {
                SpawnStressTest400World();
            }
            else if (Config.Mode == GameMode.Tutorial)
            {
                SpawnTutorialEncounter();
            }

            Nav.RebuildObstacles(Buildings, Resources);
            _resourceSpatial.Rebuild(Resources);
            foreach (int t in _activeTeams) RecomputePopulation(t);
            AutoStartVillageLife();
            _spatial.Rebuild(Units);
            Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());
            _latestSnapshot = BuildRenderSnapshot();
        }

        public (float X, float Z) TutorialScoutCampPos { get; private set; }
        public readonly List<int> TutorialScoutIds = new();

        private void SpawnTutorialEncounter()
        {
            var bp = Map.PlayerBases[0];
            float dx = -bp.X;
            float dz = -bp.Z;
            float dlen = MathF.Max(1f, MathF.Sqrt(dx * dx + dz * dz));
            float fx = dx / dlen;
            float fz = dz / dlen;
            float cx = Math.Clamp(bp.X + fx * 30f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
            float cz = Math.Clamp(bp.Z + fz * 30f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
            // Ensure dry passable ground near camp
            if (Map.SampleHeight(cx, cz) < 0.25f)
            {
                cx = Math.Clamp(bp.X + fx * 22f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
                cz = Math.Clamp(bp.Z + fz * 22f, -MapData.MapHalf + 18f, MapData.MapHalf - 18f);
            }
            TutorialScoutCampPos = (cx, cz);
            TutorialScoutIds.Clear();
            float facePlayer = MathF.Atan2(bp.X - cx, bp.Z - cz);
            for (int i = 0; i < 3; i++)
            {
                float off = (i - 1) * 2.4f;
                float sx = cx - fz * off;
                float sz = cz + fx * off;
                var scout = SpawnUnitEntity(1, UnitKind.Ashigaru, sx, sz, facePlayer);
                scout.Stance = Stance.StandGround;
                scout.MaxHp = 55f;
                scout.Hp = 55f;
                TutorialScoutIds.Add(scout.Id);
            }
        }

        public void GrantTutorialBonus(int team, int wood, int food, int gold, int stone, float spirit)
        {
            if (Config.Mode != GameMode.Tutorial || !IsValidTeam(team)) return;
            var p = Players[team];
            p.Resources.Wood += Math.Max(0, wood);
            p.Resources.Food += Math.Max(0, food);
            p.Resources.Gold += Math.Max(0, gold);
            p.Resources.Stone += Math.Max(0, stone);
            p.Spirit = Math.Clamp(p.Spirit + Math.Max(0f, spirit), 0f, p.MaxSpirit);
        }

        private PlayerState CreatePlayerState(int team, CivId civ, string name)
        {
            Resources res = Config.StartingResources ?? (Config.Mode == GameMode.Training
                ? new Resources(2500, 2500, 2500, 2500)
                : Config.Mode == GameMode.Tutorial && team == 0
                    ? new Resources(450, 400, 280, 200)
                    : Config.Mode == GameMode.StressTest400
                        ? new Resources(5000, 5000, 5000, 5000)
                        : GetDefaultStartingResources(Config.StartingAge));
            const float maxSpirit = 150f;
            return new PlayerState
            {
                Team = team,
                Civ = civ,
                Name = name,
                Age = Config.StartingAge,
                Resources = res,
                Spirit = (Config.Mode == GameMode.Training && team == 0)
                    ? maxSpirit
                    : (Config.Mode == GameMode.Tutorial && team == 0 ? 110f : 60f),
                MaxSpirit = maxSpirit,
                MaxPopCap = Config.PopulationLimit,
            };
        }

        private static Resources GetDefaultStartingResources(int age) => age switch
        {
            >= 4 => new Resources(1000, 1000, 800, 500),
            3 => new Resources(700, 700, 500, 350),
            2 => new Resources(450, 450, 300, 200),
            _ => new Resources(250, 250, 150, 150),
        };

        public void SetPaused(bool paused)
        {
            if (Paused != paused)
            {
                Paused = paused;
                _pauseStateDirty = true;
            }
        }

        public void SetGameSpeed(float speed) => GameSpeed = Math.Clamp(speed, 0.25f, 4.0f);
        public void EnqueueCommand(in SimCommand cmd) => _cmdQueue.Enqueue(cmd);
        public RenderSnapshot GetLatestSnapshot() => Volatile.Read(ref _latestSnapshot);
        public byte[] SerializeWorldSnapshot() => WorldSnapshotCodec.SerializeKeyframe(GetLatestSnapshot());
        public byte[] SerializeWorldSnapshotDelta(RenderSnapshot? previous) => WorldSnapshotCodec.SerializeDelta(GetLatestSnapshot(), previous);

        public int DrainEvents(List<SimEvent> destination, int maxCount = 256)
        {
            int count = 0;
            while (count < maxCount && _eventQueue.TryDequeue(out var ev))
            {
                destination.Add(ev);
                count++;
            }
            return count;
        }

        private void EmitEvent(SimEventType type, int team, float x, float y, float z, int entityId = -1, string detail = "")
        {
            while (_eventQueue.Count >= 2048 && _eventQueue.TryDequeue(out _)) { }
            _eventQueue.Enqueue(new SimEvent
            {
                Type = type,
                Team = team,
                Pos = new Vec3(x, y, z),
                EntityId = entityId,
                Detail = detail,
            });
        }

        private void SpawnInitialWorld(HashSet<int> activeSet)
        {
            for (int i = 0; i < Map.InitialResources.Count; i++)
            {
                var r = Map.InitialResources[i];
                var rk = IsTreeKind(r.Kind) ? ResourceKind.Wood
                    : r.Kind == NatureKind.GoldMine ? ResourceKind.Gold
                    : r.Kind == NatureKind.StoneMine ? ResourceKind.Stone : ResourceKind.Food;
                float rad = (r.Kind == NatureKind.GoldMine || r.Kind == NatureKind.StoneMine) ? 1.85f
                    : r.Kind == NatureKind.BerryBush ? 0.95f : 1.05f * r.Scale;
                var node = new ResourceNode
                {
                    Id = _nextId++, Kind = r.Kind, ResourceKind = rk,
                    X = r.X, Y = Map.SampleHeight(r.X, r.Z), Z = r.Z,
                    Rotation = r.Rotation, Scale = r.Scale, Amount = r.Amount, MaxAmount = r.Amount, Radius = rad
                };
                Resources.Add(node);
                _resourceById[node.Id] = node;
            }

            for (int i = 0; i < Map.InitialAnimals.Count; i++)
            {
                var a = Map.InitialAnimals[i];
                bool isAma = a.Kind == NatureKind.AmaterasuWolf;
                bool isWolf = a.Kind == NatureKind.Wolf;
                float hp = isAma ? 999f : isWolf ? 105f : a.Kind == NatureKind.Deer ? 45f : 12f;
                var ent = new AnimalEntity
                {
                    Id = _nextId++, Kind = a.Kind, Team = a.Team,
                    X = a.X, Y = Map.SampleHeight(a.X, a.Z), Z = a.Z, Rotation = a.Rotation,
                    Hp = hp, MaxHp = hp,
                    FoodRemaining = a.Kind == NatureKind.Deer ? 280f : isWolf ? 160f : 0f,
                    Radius = isAma ? 0.65f : isWolf ? 0.78f : a.Kind == NatureKind.Deer ? 0.55f : 0.4f,
                    IsHostile = isWolf,
                    IsSacred = isAma || a.IsSacred,
                    AttackDamage = isWolf ? 14f : 0f,
                    AttackRange = isWolf ? 1.65f : 0f,
                    HomePos = new Vec2(a.X, a.Z),
                    WanderTimer = a.Kind == NatureKind.Deer ? (2.5f + _rng.NextFloat() * 4.5f) : 0f,
                };
                Animals.Add(ent);
                _animalById[ent.Id] = ent;
            }

            for (int i = 0; i < Map.InitialBuildings.Count; i++)
            {
                var b = Map.InitialBuildings[i];
                if (!activeSet.Contains(b.Team)) continue;
                SpawnBuildingEntity(b.Team, b.Kind, b.X, b.Z, b.Rotation, true);
            }

            for (int i = 0; i < Map.InitialUnits.Count; i++)
            {
                var u = Map.InitialUnits[i];
                if (!activeSet.Contains(u.Team)) continue;
                SpawnUnitEntity(u.Team, u.Kind, u.X, u.Z, u.Rotation);
            }
        }

        /// <summary>
        /// Stage 5 4K 60+ FPS profiling preset: 4 clans, 400+ active combat & eco units,
        /// 40+ buildings, Heroes (including flying Shiro + Kansai Dragon + Onijutsu + Dzumamoto),
        /// all 4 Demons, and forests with live marching & clashing!
        /// </summary>
        private void SpawnStressTest400World()
        {
            BuildingKind[] clanBuildings =
            {
                BuildingKind.Castle, BuildingKind.Dojo, BuildingKind.Archery, BuildingKind.Stable,
                BuildingKind.Forge, BuildingKind.Shrine, BuildingKind.HeroAltar, BuildingKind.DemonBarracks,
                BuildingKind.WatchTower, BuildingKind.House, BuildingKind.House, BuildingKind.Mill, BuildingKind.LumberCamp,
            };

            UnitKind[] armyMix =
            {
                UnitKind.Ashigaru, UnitKind.Samurai, UnitKind.Yumi, UnitKind.Cavalry, UnitKind.Shinobi,
                UnitKind.Sohei, UnitKind.Teppo, UnitKind.Ozutsu, UnitKind.Daimyo,
                UnitKind.DemonAkuryo, UnitKind.DemonJorogumo, UnitKind.DemonOndeko, UnitKind.DemonSuuiba,
            };

            UnitKind[] heroByTeam = { UnitKind.HeroShiro, UnitKind.HeroOnijutsu, UnitKind.HeroDzumamoto, UnitKind.HeroShiro };

            for (int t = 0; t < 4; t++)
            {
                if (!Map.HasPlayerBase[t]) continue;
                var bp = Map.PlayerBases[t];
                var pl = Players[t];
                pl.Alignment = t == 1 ? -350f : t == 2 ? 350f : -220f;
                float toCenter = MathF.Atan2(-bp.X, -bp.Z);
                float fX = MathF.Sin(toCenter), fZ = MathF.Cos(toCenter);
                float rX = MathF.Cos(toCenter), rZ = -MathF.Sin(toCenter);

                // 13 extra buildings per clan -> 4 * 14 = 56+ clan buildings total!
                for (int bi = 0; bi < clanBuildings.Length; bi++)
                {
                    float ang = toCenter + (bi / (float)clanBuildings.Length) * MathF.PI * 2f;
                    float dist = 12f + (bi % 3) * 6.5f;
                    float bx = Math.Clamp(bp.X + MathF.Cos(ang) * dist, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                    float bz = Math.Clamp(bp.Z + MathF.Sin(ang) * dist, -MapData.MapHalf + 10f, MapData.MapHalf - 10f);
                    if (!Map.IsWater(bx, bz))
                        SpawnBuildingEntity(t, clanBuildings[bi], bx, bz, toCenter, true);
                }

                // 100 units per clan (4 * 100 = 400+ units!)
                var uniqueKind = GameData.GetCiv(pl.Civ).UniqueUnit;
                var marchIds = new List<int>(90);

                // 12 extra eco villagers per clan
                for (int v = 0; v < 12; v++)
                {
                    float ang = (v / 12f) * MathF.PI * 2f;
                    var vill = SpawnUnitEntity(t, UnitKind.Villager, bp.X + MathF.Cos(ang) * 9f, bp.Z + MathF.Sin(ang) * 9f, ang);
                    var nearestTree = FindNearestResourceNode(vill.X, vill.Z, ResourceKind.Wood, true);
                    if (nearestTree != null)
                        AssignGatherNode(vill, nearestTree);
                }

                // 1 Altar Hero per clan (Team 0 Shiro starts flying + spawns Kansai Dragon!)
                var hero = SpawnUnitEntity(t, heroByTeam[t], bp.X + fX * 14f, bp.Z + fZ * 14f, toCenter);
                ApplyHeroLevelStats(hero, 6, true);
                marchIds.Add(hero.Id);
                if (hero.Kind == UnitKind.HeroShiro)
                {
                    hero.FlyingTimer = 12f;
                    hero.AnimState = UnitAnimState.Fly;
                    var dragon = SpawnUnitEntity(t, UnitKind.KansaiDragon, hero.X + fX * 3f, hero.Z + fZ * 3f, toCenter);
                    dragon.FlyingTimer = 30f;
                    dragon.SummonTimer = 30f;
                    dragon.SummonMaxTimer = 30f;
                    dragon.DragonOwnerHeroId = hero.Id;
                    dragon.AnimState = UnitAnimState.Fly;
                    marchIds.Add(dragon.Id);
                }

                // 88 combat units per clan (including unique clan units & demons) marching toward central battleground!
                for (int u = 0; u < 88; u++)
                {
                    int row = u / 11;
                    int col = u % 11 - 5;
                    float ux = Math.Clamp(bp.X + fX * (18f + row * 2.2f) + rX * (col * 2.2f), -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    float uz = Math.Clamp(bp.Z + fZ * (18f + row * 2.2f) + rZ * (col * 2.2f), -MapData.MapHalf + 6f, MapData.MapHalf - 6f);
                    UnitKind kind = (u % 7 == 0) ? uniqueKind : armyMix[u % armyMix.Length];
                    // Enforce max-5 demon cap per kind nicely by clamping after 2 per demon kind
                    if (kind == UnitKind.DemonAkuryo || kind == UnitKind.DemonJorogumo || kind == UnitKind.DemonOndeko || kind == UnitKind.DemonSuuiba)
                    {
                        if (u >= 32) kind = UnitKind.Samurai;
                    }
                    if (kind == UnitKind.Daimyo && u >= 12) kind = uniqueKind;

                    var spawned = SpawnUnitEntity(t, kind, ux, uz, toCenter);
                    marchIds.Add(spawned.Id);
                }

                // Issue attack-move toward the central gold plateau (0, 0) for instant cinematic 4-way clash!
                IssueMove(marchIds, (t % 2 == 0 ? -6f : 6f), (t < 2 ? 6f : -6f), true);
            }
        }

        private void AutoStartVillageLife()
        {
            // Evenly distribute each clan's starting villagers across all 4 core resources right next to their Town Center:
            // 0 = Wood, 1 = Food (Berries), 2 = Gold, 3 = Stone (strictly <= 28m from their own home base, ZERO map-wide wandering!)
            ResourceKind[] balancedOrder = { ResourceKind.Wood, ResourceKind.Food, ResourceKind.Gold, ResourceKind.Stone };
            int[] teamVillIdx = new int[TeamConstants.MaxPlayableTeams];

            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Order.Kind != OrderKind.Idle || !TeamConstants.IsPlayableTeam(u.Team)) continue;
                if (u.Kind == UnitKind.Villager)
                {
                    int slot = teamVillIdx[u.Team]++;
                    var desired = balancedOrder[slot % balancedOrder.Length];
                    var node = FindNearestResourceNodeForUnit(u, desired, false, 28.0f);
                    if (node == null)
                    {
                        // Try any other nearby home-base resource (<= 28m) before ever staying Idle
                        for (int k = 1; k < balancedOrder.Length && node == null; k++)
                            node = FindNearestResourceNodeForUnit(u, balancedOrder[(slot + k) % balancedOrder.Length], false, 28.0f);
                    }
                    if (node != null) AssignGatherNode(u, node);
                }
            }
        }

        // =========================================================================
        // MAIN 20 Hz SIMULATION STEP
        // =========================================================================

        public void Step(float dt = FixedTimestep)
        {
            bool hadCommands = DrainCommands();
            if (Paused || Winner >= 0)
            {
                if (hadCommands || _pauseStateDirty)
                {
                    _pauseStateDirty = false;
                    Volatile.Write(ref _latestSnapshot, BuildRenderSnapshot());
                }
                return;
            }

            float effDt = dt * GameSpeed;
            Tick++;
            ElapsedSeconds += effDt;
            _pathsComputedThisTick = 0;

            if (SunmoPeaceTimer > 0f)
            {
                SunmoPeaceTimer = MathF.Max(0f, SunmoPeaceTimer - effDt);
                if (SunmoPeaceTimer <= 0f) SunmoPeaceCasterTeam = -1;
            }
            for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
            {
                if (_teamDialogTimers[t] > 0f)
                {
                    _teamDialogTimers[t] = MathF.Max(0f, _teamDialogTimers[t] - effDt);
                    if (_teamDialogTimers[t] <= 0f)
                        _teamDialogs[t] = null;
                }
            }
            for (int a = 0; a < TeamConstants.MaxPlayableTeams; a++)
            {
                for (int b = 0; b < TeamConstants.MaxPlayableTeams; b++)
                {
                    if (_betrayalPromptCooldown[a, b] > 0f)
                        _betrayalPromptCooldown[a, b] = MathF.Max(0f, _betrayalPromptCooldown[a, b] - effDt);
                    if (_aiBetrayedGrudge[a, b] > 0f)
                        _aiBetrayedGrudge[a, b] = MathF.Max(0f, _aiBetrayedGrudge[a, b] - effDt);
                }
            }

            if (_navDirty)
            {
                _navRebuildCooldown -= effDt;
                if (_navRebuildCooldown <= 0f)
                {
                    Nav.RebuildObstacles(Buildings, Resources);
                    _resourceSpatial.Rebuild(Resources);
                    _navDirty = false;
                    _navRebuildCooldown = 0.25f;
                }
            }

            // Prune expired corpses BEFORE rebuilding the spatial hash so Units.Count never shrinks
            // mid-tick while _spatial holds live list indices!
            PruneDespawnedUnits();

            // Rebuild uniform spatial hash for O(1) queries across all 400+ units
            _spatial.Rebuild(Units);

            UpdatePlayersAndPassiveIncome(effDt);
            UpdateBuildings(effDt);
            UpdateUnits(effDt);
            ResolveHardUnitCollisions();
            UpdateProjectiles(effDt);
            UpdateLavaFissures(effDt);
            UpdateSolarSuns(effDt);
            UpdateTsunamiWaves(effDt);
            UpdateBlizzardZones(effDt);
            UpdateAnimalsAndTreasures(effDt);
            UpdateResources(effDt);
            UpdateQuests(effDt);
            UpdateSolarReveals(effDt);
            UpdateSacredSites(effDt);

            if (_aiEnabled)
            {
                for (int i = 0; i < _ais.Count; i++)
                    _ais[i].Update(effDt, this);
            }

            Fog.Update(effDt, Units, Buildings, false, SolarReveals, ComputeAlliedMasks());
            CheckVictoryCondition();

            Volatile.Write(ref _latestSnapshot, BuildRenderSnapshot());
        }

        private void PruneDespawnedUnits()
        {
            for (int i = Units.Count - 1; i >= 0; i--)
            {
                var u = Units[i];
                if (u.Hp <= 0f && u.DeathTimer >= DeathDespawnSeconds)
                {
                    _unitById.Remove(u.Id);
                    _peasantAmbientTimers.Remove(u.Id);
                    _peasantIdleTask.Remove(u.Id);
                    _unitStuckTimers.Remove(u.Id);
                    _unitStuckCount.Remove(u.Id);
                    _unitProgressCheck.Remove(u.Id);
                    Units.RemoveAt(i);
                }
            }
        }

        private bool IsValidTeam(int team) => (uint)team < (uint)Players.Length;

        private void CopySpatialUnits(List<int> idxBuf, List<UnitEntity> dst)
        {
            dst.Clear();
            int count = Units.Count;
            for (int k = 0; k < idxBuf.Count; k++)
            {
                int idx = idxBuf[k];
                if ((uint)idx < (uint)count)
                    dst.Add(Units[idx]);
            }
        }

        private IReadOnlyList<int>? ResolveAuthorizedUnits(in SimCommand cmd)
        {
            if (cmd.Ids == null || cmd.Ids.Length == 0) return null;
            if (!cmd.EnforceTeamOwnership || (Config.Mode == GameMode.Training && cmd.Team == 0)) return cmd.Ids;
            _cmdIdScratch.Clear();
            int team = cmd.Team;
            for (int i = 0; i < cmd.Ids.Length; i++)
            {
                int id = cmd.Ids[i];
                if (_unitById.TryGetValue(id, out var u) && u.Team == team && u.Hp > 0f)
                    _cmdIdScratch.Add(id);
            }
            if (_cmdIdScratch.Count == 0)
            {
                Interlocked.Increment(ref _rejectedTeamCommands);
                return null;
            }
            return _cmdIdScratch;
        }

        private bool IsAlliedEnterpriseForTeam(int enterpriseId, int team)
        {
            if (enterpriseId <= 0 || !TeamConstants.IsPlayableTeam(team)) return false;
            return _enterpriseById.TryGetValue(enterpriseId, out var ent) &&
                   ent.Status == 2 && ent.AlliedTeam == team && ent.ResourceRemaining > 0.05f;
        }

        public QuestDialogPrompt? GetTeamDialog(int team) =>
            TeamConstants.IsPlayableTeam(team) ? _teamDialogs[team] : null;

        private void SetTeamDialog(int team, QuestDialogPrompt dialog, float clearSeconds)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return;
            if (dialog.Id <= 0) dialog.Id = _nextDialogId++;
            dialog.Team = team;
            _teamDialogs[team] = dialog;
            _teamDialogTimers[team] = clearSeconds;
        }

        private void BroadcastDialogToAllPlayableTeams(
            string speaker, string title, string text, string questKind, float clearSeconds,
            bool hasTarget = false, Vec2 targetPos = default, string declineLabel = "Закрыть")
        {
            for (int i = 0; i < _activeTeams.Length; i++)
            {
                int t = _activeTeams[i];
                if (!TeamConstants.IsPlayableTeam(t) || Players[t].Defeated) continue;
                SetTeamDialog(t, new QuestDialogPrompt
                {
                    Id = _nextDialogId++,
                    Team = t,
                    Speaker = speaker,
                    Title = title,
                    Text = text,
                    QuestKind = questKind,
                    HasTargetPos = hasTarget,
                    TargetPos = targetPos,
                    DeclineLabel = declineLabel,
                }, clearSeconds);
            }
        }

        public bool DismissDialog(int team, int dialogId = -1)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return false;
            var cur = _teamDialogs[team];
            if (cur == null) return false;
            if (dialogId > 0 && cur.Id != dialogId) return false;

            // If dismissing an enterprise quest prompt, give a short per-team cooldown so it does not immediately re-open
            if (cur.QuestKind == "enterprise" && cur.QuestId > 0 &&
                _enterpriseById.TryGetValue(cur.QuestId, out var ent))
            {
                ent.DeclineCooldownByTeam[team] = 12.0f;
            }
            _teamDialogs[team] = null;
            _teamDialogTimers[team] = 0f;
            return true;
        }

        private void ClearDialogsForEnterprise(int enterpriseId, int exceptTeam = -1)
        {
            for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
            {
                if (t == exceptTeam) continue;
                var d = _teamDialogs[t];
                if (d != null && d.QuestKind == "enterprise" && d.QuestId == enterpriseId)
                {
                    _teamDialogs[t] = null;
                    _teamDialogTimers[t] = 0f;
                }
            }
        }

        private bool IsAuthorizedBuilding(in SimCommand cmd, int buildingId)
        {
            if (!cmd.EnforceTeamOwnership || (Config.Mode == GameMode.Training && cmd.Team == 0)) return true;
            if (_buildingById.TryGetValue(buildingId, out var b) && b.Team == cmd.Team && b.Hp > 0f)
                return true;
            Interlocked.Increment(ref _rejectedTeamCommands);
            return false;
        }

        private void RecordAuthorizedExec(in SimCommand cmd)
        {
            if (cmd.Team >= 0 && cmd.Team < _commandsExecutedByTeam.Length)
                Interlocked.Increment(ref _commandsExecutedByTeam[cmd.Team]);
        }

        private bool DrainCommands()
        {
            bool any = false;
            while (_cmdQueue.TryDequeue(out var cmd))
            {
                any = true;
                if (cmd.EnforceTeamOwnership && (!TeamConstants.IsPlayableTeam(cmd.Team) || Players[cmd.Team].Defeated))
                {
                    Interlocked.Increment(ref _rejectedTeamCommands);
                    continue;
                }
                switch (cmd.Kind)
                {
                    case SimCommandKind.Move:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueMove(ids, cmd.X, cmd.Z, cmd.Flag, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.MoveFormationSlots:
                    {
                        if (cmd.Ids == null || cmd.TargetXs == null || cmd.TargetZs == null) break;
                        int n = Math.Min(cmd.Ids.Length, Math.Min(cmd.TargetXs.Length, cmd.TargetZs.Length));
                        if (n <= 0) break;
                        bool bypassOwnership = !cmd.EnforceTeamOwnership || (Config.Mode == GameMode.Training && cmd.Team == 0);
                        if (bypassOwnership)
                        {
                            IssueMoveFormationSlots(cmd.Ids, cmd.TargetXs, cmd.TargetZs, cmd.TargetRots, cmd.Queued);
                            RecordAuthorizedExec(in cmd);
                        }
                        else
                        {
                            _cmdIdScratch.Clear();
                            var xs = new List<float>(n);
                            var zs = new List<float>(n);
                            var rots = cmd.TargetRots != null ? new List<float>(n) : null;
                            int team = cmd.Team;
                            for (int i = 0; i < n; i++)
                            {
                                int id = cmd.Ids[i];
                                if (_unitById.TryGetValue(id, out var u) && u.Team == team && u.Hp > 0f)
                                {
                                    _cmdIdScratch.Add(id);
                                    xs.Add(cmd.TargetXs[i]);
                                    zs.Add(cmd.TargetZs[i]);
                                    if (rots != null && i < cmd.TargetRots!.Length)
                                        rots.Add(cmd.TargetRots[i]);
                                }
                            }
                            if (_cmdIdScratch.Count == 0)
                            {
                                Interlocked.Increment(ref _rejectedTeamCommands);
                            }
                            else
                            {
                                IssueMoveFormationSlots(
                                    _cmdIdScratch,
                                    xs.ToArray(),
                                    zs.ToArray(),
                                    rots != null ? rots.ToArray() : null,
                                    cmd.Queued);
                                RecordAuthorizedExec(in cmd);
                            }
                        }
                        break;
                    }
                    case SimCommandKind.AttackUnit:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueAttackUnit(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.AttackBuilding:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueAttackBuilding(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.HuntAnimal:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueHuntAnimal(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.Gather:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueGather(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.GatherFarm:
                    {
                        bool allowEnt = _buildingById.TryGetValue(cmd.EntityId, out var maybeEntB) &&
                                        maybeEntB.Hp > 0f && maybeEntB.EnterpriseId > 0 &&
                                        IsAlliedEnterpriseForTeam(maybeEntB.EnterpriseId, cmd.Team);
                        if (!allowEnt && !IsAuthorizedBuilding(in cmd, cmd.EntityId)) break;
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueGatherFarm(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.GatherEnterprise:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueGatherEnterprise(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.Build:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null)
                        {
                            if (IssueBuild(ids, cmd.BuildingKind, cmd.X, cmd.Z, cmd.Rotation, cmd.Queued) != null)
                                RecordAuthorizedExec(in cmd);
                        }
                        break;
                    }
                    case SimCommandKind.Repair:
                    {
                        bool allowNeutralStorm = _buildingById.TryGetValue(cmd.EntityId, out var repB) &&
                                                 repB.Hp > 0f && repB.Team == TeamConstants.NeutralPeasants &&
                                                 repB.IsStormDamaged && repB.Hp < repB.MaxHp;
                        if (!allowNeutralStorm && !IsAuthorizedBuilding(in cmd, cmd.EntityId)) break;
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueRepair(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.Train:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && QueueUnit(cmd.EntityId, cmd.UnitKind))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.Research:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && QueueTech(cmd.EntityId, cmd.TechId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.AgeUp:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && _buildingById.TryGetValue(cmd.EntityId, out var tcB) && IsValidTeam(tcB.Team))
                        {
                            var next = GameData.GetNextAgeTech(Players[tcB.Team].Age);
                            if (next != null && QueueAgeUp(cmd.EntityId, next.Id))
                                RecordAuthorizedExec(in cmd);
                        }
                        break;
                    case SimCommandKind.CastBrush:
                        if (CastBrushPower(cmd.Team, cmd.BrushPower, cmd.X, cmd.Z))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.CastHeroSkill:
                    {
                        bool sandboxAny = Config.Mode == GameMode.Training && cmd.Team == 0;
                        if (!_unitById.TryGetValue(cmd.EntityId, out var heroU) || heroU.Hp <= 0f ||
                            (cmd.EnforceTeamOwnership && !sandboxAny && heroU.Team != cmd.Team))
                        {
                            Interlocked.Increment(ref _rejectedTeamCommands);
                            break;
                        }
                        int castTeam = sandboxAny ? heroU.Team : cmd.Team;
                        if (CastHeroSkill(castTeam, cmd.EntityId, cmd.SlotIndex, cmd.X, cmd.Z, cmd.Flag ? (int)cmd.Rotation : -1))
                            RecordAuthorizedExec(in cmd);
                        break;
                    }
                    case SimCommandKind.PrayAltar:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && PrayAtAltar(cmd.Team, cmd.EntityId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.ToggleGateLock:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && ToggleGateLock(cmd.Team, cmd.EntityId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.SetStance:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { SetStance(ids, cmd.Stance); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.SetFormation:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { SetFormation(ids, cmd.Formation); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.Trade:
                        if (MarketTrade(cmd.Team, cmd.Flag, cmd.ResourceKind))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.MarketTribute:
                        if (SendMarketTribute(cmd.Team, cmd.TargetId, cmd.ResourceKind, cmd.X, out _))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.DiplomacyPropose:
                        if (ProposeDiplomacy(cmd.Team, cmd.TargetId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.DiplomacyRespond:
                        if (RespondDiplomacy(cmd.Team, cmd.TargetId, cmd.Flag))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.DiplomacyBreak:
                        if (BreakDiplomacy(cmd.Team, cmd.TargetId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.CancelPartnerAttack:
                        CancelManualPartnerAttackOrders(cmd.Team, cmd.TargetId);
                        RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.ActivateStealth:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null && ActivateShinobiStealth(cmd.Team, ids) > 0)
                            RecordAuthorizedExec(in cmd);
                        break;
                    }
                    case SimCommandKind.DetonateCart:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null && DetonateCarts(ids) > 0)
                            RecordAuthorizedExec(in cmd);
                        break;
                    }
                    case SimCommandKind.CastSunmoGift:
                        if (CastSunmoGift(cmd.Team))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.CallTownGuards:
                    case SimCommandKind.SummonTownGuard:
                        if (cmd.EntityId >= 0 && !IsAuthorizedBuilding(in cmd, cmd.EntityId)) break;
                        if (CallTownGuards(cmd.Team, cmd.EntityId) > 0)
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.Garrison:
                    {
                        if (!IsAuthorizedBuilding(in cmd, cmd.EntityId)) break;
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueGarrison(ids, cmd.EntityId); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.Ungarrison:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId))
                        {
                            UngarrisonAll(cmd.EntityId);
                            RecordAuthorizedExec(in cmd);
                        }
                        break;
                    case SimCommandKind.TownBell:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId))
                        {
                            ToggleTownBell(cmd.Team, cmd.EntityId);
                            RecordAuthorizedExec(in cmd);
                        }
                        break;
                    case SimCommandKind.UngarrisonUnit:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId))
                        {
                            if (UngarrisonSingleUnit(cmd.Team, cmd.EntityId, cmd.TargetId))
                                RecordAuthorizedExec(in cmd);
                        }
                        break;
                    case SimCommandKind.AdjustKarma:
                        AdjustAlignment(cmd.Team, cmd.X, "Изменение кармы");
                        break;
                    case SimCommandKind.SetRevealMap:
                        Fog.SetRevealMap(cmd.Flag);
                        break;
                    case SimCommandKind.SandboxSpawnUnit:
                        if (!string.IsNullOrWhiteSpace(cmd.Text))
                            SandboxSpawnUnit(cmd.Text, cmd.X, cmd.Z, cmd.Team, cmd.Flag);
                        break;
                    case SimCommandKind.SandboxPlaceBuilding:
                        if (!string.IsNullOrWhiteSpace(cmd.Text))
                            SandboxPlaceBuilding(cmd.Text, cmd.X, cmd.Z, cmd.Team, cmd.Rotation);
                        break;
                    case SimCommandKind.SummonSquadCommander:
                        SummonSquadCommander(cmd.Team, cmd.EntityId);
                        break;
                    case SimCommandKind.SummonCommanderFromBuilding:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) &&
                            SummonCommanderFromBuilding(cmd.Team, cmd.EntityId, cmd.UnitKind) > 0)
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.SandboxAddResources:
                        SandboxAddResources(cmd.EntityId);
                        break;
                    case SimCommandKind.SandboxSetAge:
                        SandboxSetAge(cmd.EntityId);
                        break;
                    case SimCommandKind.SandboxAdjustKarma:
                        SandboxAdjustKarma(cmd.X);
                        break;
                    case SimCommandKind.SandboxRefillSpirit:
                        SandboxRefillSpirit();
                        break;
                    case SimCommandKind.SandboxSetAiEnabled:
                        SandboxSetAiEnabled(cmd.Flag);
                        break;
                    case SimCommandKind.SandboxDeleteSelected:
                        if (cmd.Ids != null) SandboxDeleteSelected(cmd.Team, cmd.Ids);
                        break;
                    case SimCommandKind.SandboxResetKarma:
                        SandboxResetKarma(cmd.Team);
                        break;
                    case SimCommandKind.SandboxResetCooldowns:
                        SandboxResetCooldowns(cmd.Team);
                        break;
                    case SimCommandKind.Stop:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueStop(ids); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.Patrol:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssuePatrol(ids, cmd.X, cmd.Z); RecordAuthorizedExec(in cmd); }
                        break;
                    }
                    case SimCommandKind.SetRallyPoint:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) &&
                            SetBuildingRallyPoint(cmd.Team, cmd.EntityId, cmd.X, cmd.Z, cmd.TargetKind, cmd.TargetId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.DemolishBuilding:
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && DemolishBuilding(cmd.Team, cmd.EntityId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.DismissDialog:
                        if (DismissDialog(cmd.Team, cmd.EntityId))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.AcceptQuest:
                        if (AcceptQuest(cmd.Team, cmd.EntityId))
                            RecordAuthorizedExec(in cmd);
                        break;
                }
            }
            return any;
        }

        public static string BuildTreasureRewardSummary(TreasureEntity tr)
        {
            if (!string.IsNullOrEmpty(tr.RewardSummary)) return tr.RewardSummary;
            var parts = new List<string>(6);
            if (tr.RewardResources.Gold > 0f) parts.Add($"+{(int)MathF.Round(tr.RewardResources.Gold)} Золота");
            if (tr.RewardResources.Wood > 0f) parts.Add($"+{(int)MathF.Round(tr.RewardResources.Wood)} Дерева");
            if (tr.RewardResources.Food > 0f) parts.Add($"+{(int)MathF.Round(tr.RewardResources.Food)} Риса");
            if (tr.RewardResources.Stone > 0f) parts.Add($"+{(int)MathF.Round(tr.RewardResources.Stone)} Камня");
            if (tr.RewardSpirit > 0f) parts.Add($"+{(int)MathF.Round(tr.RewardSpirit)} Духа");
            if (tr.HasRewardUnit && tr.RewardUnitCount > 0)
            {
                string unitLabel = tr.RewardUnit == UnitKind.Samurai
                    ? (tr.RewardUnitCount == 1 ? "Самурай" : "Самурая")
                    : GameData.GetUnit(tr.RewardUnit).Name;
                parts.Add($"+{tr.RewardUnitCount} {unitLabel}");
            }
            tr.RewardSummary = string.Join(", ", parts);
            return tr.RewardSummary;
        }

        private static byte PackDiscoveredMask(bool[] flags)
        {
            byte mask = 0;
            for (int t = 0; t < TeamConstants.MaxPlayableTeams && t < flags.Length; t++)
                if (flags[t]) mask |= (byte)(1 << t);
            return mask;
        }

        private RenderSnapshot BuildRenderSnapshot()
        {
            int localT = Math.Clamp(Config.LocalTeam, 0, TeamConstants.MaxPlayableTeams - 1);
            var localDlg = _teamDialogs[localT];

            int visibleAnimals = 0;
            for (int i = 0; i < Animals.Count; i++)
            {
                var a = Animals[i];
                if (a.Dead && ((a.Kind == NatureKind.Deer && a.FoodRemaining <= 0.05f) || (a.Kind != NatureKind.Deer && a.DeathTimer >= 3.2f))) continue;
                visibleAnimals++;
            }

            var snap = new RenderSnapshot
            {
                Tick = Tick,
                ElapsedSeconds = ElapsedSeconds,
                Paused = Paused,
                GameSpeed = GameSpeed,
                AiEnabled = _aiEnabled,
                Winner = Winner,
                WinningAllianceId = WinningAllianceId,
                WinningTeamsMask = WinningTeamsMask,
                DiplomacyMode = Config.DiplomacyMode,
                PlayerCount = Config.PlayerCount,
                FogVersion = Fog.FogVersion,
                SunmoPeaceTimer = SunmoPeaceTimer,
                SunmoPeaceCasterTeam = SunmoPeaceCasterTeam,
                SacredVictoryTeam = SacredVictoryTeam,
                SacredVictoryTimer = SacredVictoryTimer,
                VictoryReason = VictoryReason,
                MarketWoodPrice = MarketBasePrices[(int)ResourceKind.Wood],
                MarketFoodPrice = MarketBasePrices[(int)ResourceKind.Food],
                MarketStonePrice = MarketBasePrices[(int)ResourceKind.Stone],
                SamuraiQuestPhase = _samuraiQuest.Phase,
                EdoiaQuestPhase = _edoiaQuest.Phase,
                ActiveDialogTitle = localDlg?.Title ?? "",
                ActiveDialogText = localDlg?.Text ?? "",
                TeamDialogs = new TeamDialogSnap[TeamConstants.MaxPlayableTeams],
                Enterprises = new EnterpriseSnap[Enterprises.Count],
                QuestHints = new QuestHintSnap[2 + Enterprises.Count],
                Players = new PlayerSnap[TeamConstants.TotalTeams],
                Units = new UnitSnap[Units.Count],
                Buildings = new BuildingSnap[Buildings.Count],
                Resources = new ResourceSnap[Resources.Count],
                Animals = new AnimalSnap[visibleAnimals],
                Projectiles = new ProjectileSnap[Projectiles.Count],
                LavaFissures = new LavaFissureSnap[LavaFissures.Count],
                SolarSuns = new SolarSunSnap[SolarSuns.Count],
                TsunamiWaves = new TsunamiWaveSnap[TsunamiWaves.Count],
                BlizzardZones = new BlizzardZoneSnap[BlizzardZones.Count],
                Treasures = new TreasureSnap[Treasures.Count],
                SacredSites = new SacredSiteSnap[SacredSites.Count],
                SolarReveals = new SolarRevealSnap[SolarReveals.Count],
            };

            for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
            {
                var td = _teamDialogs[t];
                snap.TeamDialogs[t] = td != null ? new TeamDialogSnap(td, t) : default;
            }
            for (int i = 0; i < Enterprises.Count; i++)
            {
                Enterprises[i].WorkersCount = CountEnterpriseWorkers(Enterprises[i].Id);
                snap.Enterprises[i] = new EnterpriseSnap(Enterprises[i]);
            }

            snap.QuestHints[0] = new QuestHintSnap(
                "samurai_house",
                "samurai",
                _samuraiQuest.HousePos.X,
                _samuraiQuest.HousePos.Z,
                _samuraiQuest.Phase == SamuraiQuestPhase.Active || _samuraiQuest.Phase == SamuraiQuestPhase.Rescued,
                _samuraiQuest.Phase == SamuraiQuestPhase.Completed,
                PackDiscoveredMask(_samuraiQuest.DiscoveredByTeam));
            snap.QuestHints[1] = new QuestHintSnap(
                "edoia_shrine",
                "edoia",
                _edoiaQuest.EdoiaCenter.X,
                _edoiaQuest.EdoiaCenter.Z,
                _edoiaQuest.Phase == EdoiaQuestPhase.Active || _edoiaQuest.Phase == EdoiaQuestPhase.ReadyTurnIn,
                _edoiaQuest.Phase == EdoiaQuestPhase.Completed,
                PackDiscoveredMask(_edoiaQuest.DiscoveredByTeam));
            for (int i = 0; i < Enterprises.Count; i++)
            {
                var e = Enterprises[i];
                snap.QuestHints[2 + i] = new QuestHintSnap(
                    $"enterprise_{e.Id}",
                    "enterprise",
                    e.X,
                    e.Z,
                    e.Status == 1,
                    e.Status == 2,
                    PackDiscoveredMask(e.DiscoveredByTeam));
            }

            Span<bool> teamHasCommander = stackalloc bool[TeamConstants.TotalTeams];
            Span<bool> teamHasMarket = stackalloc bool[TeamConstants.TotalTeams];
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Hp > 0f && u.IsSquadCommander && IsValidTeam(u.Team))
                    teamHasCommander[u.Team] = true;
            }
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp > 0f && b.Kind == BuildingKind.Market && b.IsConstructed && IsValidTeam(b.Team))
                    teamHasMarket[b.Team] = true;
            }
            for (int i = 0; i < TeamConstants.TotalTeams; i++)
            {
                byte am = TeamConstants.IsPlayableTeam(i) ? GetAlliedMask(i) : (byte)0;
                byte pm = TeamConstants.IsPlayableTeam(i) ? GetPendingProposalFromMask(i) : (byte)0;
                snap.Players[i] = new PlayerSnap(Players[i], teamHasCommander[i], teamHasMarket[i], am, pm);
            }
            for (int i = 0; i < Units.Count; i++) snap.Units[i] = new UnitSnap(Units[i], ComputeUnitAttackOutput(Units[i], null).damage);
            for (int i = 0; i < Buildings.Count; i++) snap.Buildings[i] = new BuildingSnap(Buildings[i]);
            for (int i = 0; i < Resources.Count; i++) snap.Resources[i] = new ResourceSnap(Resources[i]);
            int animalOut = 0;
            for (int i = 0; i < Animals.Count; i++)
            {
                var a = Animals[i];
                if (a.Dead && ((a.Kind == NatureKind.Deer && a.FoodRemaining <= 0.05f) || (a.Kind != NatureKind.Deer && a.DeathTimer >= 3.2f))) continue;
                snap.Animals[animalOut++] = new AnimalSnap(a);
            }
            for (int i = 0; i < Projectiles.Count; i++) snap.Projectiles[i] = new ProjectileSnap(Projectiles[i]);
            for (int i = 0; i < LavaFissures.Count; i++) snap.LavaFissures[i] = new LavaFissureSnap(LavaFissures[i]);
            for (int i = 0; i < SolarSuns.Count; i++) snap.SolarSuns[i] = new SolarSunSnap(SolarSuns[i]);
            for (int i = 0; i < TsunamiWaves.Count; i++) snap.TsunamiWaves[i] = new TsunamiWaveSnap(TsunamiWaves[i]);
            for (int i = 0; i < BlizzardZones.Count; i++) snap.BlizzardZones[i] = new BlizzardZoneSnap(BlizzardZones[i]);
            for (int i = 0; i < Treasures.Count; i++)
            {
                var tr = Treasures[i];
                int gAlive = 0;
                for (int g = 0; g < tr.GuardianIds.Count; g++)
                    if (_animalById.TryGetValue(tr.GuardianIds[g], out var ga) && !ga.Dead) gAlive++;
                snap.Treasures[i] = new TreasureSnap(tr, BuildTreasureRewardSummary(tr), gAlive);
            }
            for (int i = 0; i < SacredSites.Count; i++) snap.SacredSites[i] = new SacredSiteSnap(SacredSites[i]);
            for (int i = 0; i < SolarReveals.Count; i++) snap.SolarReveals[i] = new SolarRevealSnap(SolarReveals[i]);
            return snap;
        }

        // =========================================================================
        // ENTITY SPAWNING & STATS
        // =========================================================================

        private UnitEntity SpawnUnitEntity(int team, UnitKind kind, float x, float z, float rotation)
        {
            if (!IsValidTeam(team)) team = 0;
            var stats = GameData.GetUnit(kind);
            var player = Players[team];
            float maxHp = ComputeUnitMaxHp(team, kind);
            float y = Map.SampleHeight(x, z);

            var u = new UnitEntity
            {
                Id = _nextId++,
                Kind = kind,
                Team = team,
                Civ = player.Civ,
                X = x,
                Y = y,
                Z = z,
                Rotation = rotation,
                Hp = maxHp,
                MaxHp = maxHp,
                Radius = stats.Radius,
                Stance = Stance.Aggressive,
                Formation = FormationKind.Line,
                AnimState = UnitAnimState.Idle,
                IdleVariant = _rng.NextInt(3),
                GuardPos = new Vec2(x, z),
                HasGuardPos = true,
            };

            if (stats.IsAltarHero)
            {
                u.HeroPrimaryAttr = stats.HeroPrimaryAttr;
                u.FireImmune = kind == UnitKind.HeroOnijutsu;
                u.HeroXp = 0f;
                ApplyHeroLevelStats(u, 1, true);
                EmitEvent(SimEventType.HeroSummoned, team, x, y + 1.2f, z, u.Id, EnumCodec.ToKey(kind));
            }

            Units.Add(u);
            _unitById[u.Id] = u;
            return u;
        }

        private BuildingEntity SpawnBuildingEntity(int team, BuildingKind kind, float x, float z, float rotation, bool constructed)
        {
            if (!IsValidTeam(team)) team = 0;
            var stats = GameData.GetBuilding(kind);
            var player = Players[team];
            float maxHp = ComputeBuildingMaxHp(team, kind);
            float y = Map.SampleHeight(x, z);

            float farmFood = stats.IsFarm ? ComputeFarmMaxFood(team) : 0f;
            var b = new BuildingEntity
            {
                Id = _nextId++,
                Kind = kind,
                Team = team,
                Civ = player.Civ,
                X = x,
                Y = y,
                Z = z,
                Rotation = rotation,
                Hp = constructed ? maxHp : MathF.Max(1f, maxHp * 0.1f),
                MaxHp = maxHp,
                Radius = stats.FootprintRadius,
                IsConstructed = constructed,
                BuildProgress = constructed ? 1f : 0.05f,
                FoodRemaining = farmFood,
                MaxFood = farmFood,
            };

            if (kind == BuildingKind.TownCenter)
            {
                b.HasRallyPoint = true;
                b.RallyPoint = new Vec2(x + (team == 0 ? 5.5f : -5.5f), z + (team == 0 ? -5.5f : 5.5f));
            }

            Buildings.Add(b);
            _buildingById[b.Id] = b;
            _navDirty = true;
            return b;
        }

        private float ComputeUnitMaxHp(int team, UnitKind kind)
        {
            var stats = GameData.GetUnit(kind);
            var player = Players[team];
            var mods = GameData.GetCiv(player.Civ).Modifiers;
            float hp = stats.Hp;

            if (stats.HasClass(ArmorClass.Cavalry)) hp *= mods.CavalryHpMultiplier;
            if (kind == UnitKind.Samurai || kind == UnitKind.Sohei || kind == UnitKind.UesugiYamabushi)
                hp *= mods.SamuraiMonkHpMultiplier;

            foreach (var tid in player.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                if (kind == UnitKind.Villager) hp += ef.VillagerHpBonus;
                if (stats.HasClass(ArmorClass.Infantry)) hp += ef.InfantryHpBonus;
                if (kind == UnitKind.Ashigaru) hp += ef.AshigaruHpBonus;
                if (kind == UnitKind.Samurai || kind == UnitKind.TokugawaHatamoto) hp += ef.SamuraiHpBonus;
                if (kind == UnitKind.Sohei || kind == UnitKind.UesugiYamabushi) hp += ef.SoheiHpBonus;
                if (kind == UnitKind.Daimyo) hp += ef.DaimyoHpBonus;
                if (stats.HasClass(ArmorClass.Cavalry)) hp += ef.CavalryHpBonus;
                if (stats.IsAltarHero) hp += ef.HeroHpBonus;
            }
            bool isDemon = stats.HasClass(ArmorClass.Demon);
            if (!isDemon && player.Alignment >= 400f) hp *= 1.15f;
            else if (isDemon && player.Alignment <= -400f) hp *= 1.12f;
            return MathF.Round(hp);
        }

        private float ComputeBuildingMaxHp(int team, BuildingKind kind)
        {
            var stats = GameData.GetBuilding(kind);
            var player = Players[team];
            float mult = GameData.GetBuildingHpMultiplier(player.Civ, player.Age);
            foreach (var tid in player.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                mult *= ef.BuildingHpMultiplier;
                if (kind == BuildingKind.House) mult *= ef.HouseHpMultiplier;
                if (kind == BuildingKind.Wall) mult *= ef.WallHpMultiplier;
                if (kind == BuildingKind.WatchTower) mult *= ef.TowerHpMultiplier;
            }
            return MathF.Round(stats.Hp * mult);
        }

        private float ComputeFarmMaxFood(int team)
        {
            float food = GameData.GetBuilding(BuildingKind.Farm).FarmFoodAmount;
            foreach (var tid in Players[team].ResearchedTechs)
                food += GameData.GetTech(tid).Effects.FarmFoodBonus;
            return food;
        }

        public static bool IsCountedDemonUnit(UnitKind kind) =>
            kind == UnitKind.DemonAkuryo || kind == UnitKind.DemonJorogumo ||
            kind == UnitKind.DemonOndeko || kind == UnitKind.DemonSuuiba;

        public int GetDemonCap(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return 15;
            var p = Players[team];
            return (p.Alignment <= -500f || p.OniGrantedTiers.Contains(500)) ? 20 : 15;
        }

        private void EnforceDemonCapForTeam(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return;
            int cap = GetDemonCap(team);
            var liveDemons = new List<UnitEntity>(24);
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team == team && u.Hp > 0f && !u.IsDemonCopy && IsCountedDemonUnit(u.Kind))
                    liveDemons.Add(u);
            }

            // First cancel excess queued demons from Demon Barracks if over cap
            int queuedDemons = 0;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f) continue;
                for (int q = b.Queue.Count - 1; q >= 0; q--)
                {
                    if (b.Queue[q].Kind == ProductionKind.Unit && IsCountedDemonUnit((UnitKind)b.Queue[q].ItemId))
                    {
                        if (liveDemons.Count + queuedDemons >= cap)
                            b.Queue.RemoveAt(q);
                        else
                            queuedDemons++;
                    }
                }
            }

            if (liveDemons.Count <= cap)
            {
                RecomputePopulation(team);
                return;
            }

            // Sort newest-created Demons first (highest Id) and kill exact excess over 15!
            liveDemons.Sort((a, b) => b.Id.CompareTo(a.Id));
            int excess = liveDemons.Count - cap;
            for (int i = 0; i < excess; i++)
            {
                var victim = liveDemons[i];
                if (victim.Hp <= 0f) continue;
                victim.InvulnerableTimer = 0f;
                victim.FireImmune = false;
                EmitEvent(SimEventType.HeroDragonFireball, team, victim.X, victim.Y + 0.8f, victim.Z, victim.Id, "demon_cap_drop");
                ApplyDamageToUnit(victim, victim.MaxHp + 99999f, DamageType.Spirit, team, 0.35f);
            }
            RecomputePopulation(team);
            var bp = Map.HasPlayerBase[team] ? Map.PlayerBases[team] : Map.PlayerBase;
            EmitEvent(SimEventType.ToastNotice, team, bp.X, Map.SampleHeight(bp.X, bp.Z) + 1.4f, bp.Z, -1,
                $"Карма Они упала! Погибло лишних демонов: {excess} (лимит вернулся к {cap})");
        }

        private void RecomputePopulation(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return;
            var player = Players[team];
            int pop = 0;
            int demons = 0;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f || u.IsTownGuard || u.IsDemonCopy) continue;
                if (IsCountedDemonUnit(u.Kind)) demons++;
                else pop += GameData.GetUnit(u.Kind).PopCost;
            }
            int housePopBonus = 0;
            foreach (var tid in player.ResearchedTechs)
                housePopBonus += GameData.GetTech(tid).Effects.HousePopBonus;

            int cap = 0;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f || !b.IsConstructed) continue;
                cap += GameData.GetBuilding(b.Kind).PopProvide;
                if (b.Kind == BuildingKind.House) cap += housePopBonus;
                for (int q = 0; q < b.Queue.Count; q++)
                {
                    if (b.Queue[q].Kind == ProductionKind.Unit)
                    {
                        var quk = (UnitKind)b.Queue[q].ItemId;
                        if (IsCountedDemonUnit(quk)) demons++;
                        else pop += GameData.GetUnit(quk).PopCost;
                    }
                }
            }
            int kitsunePopBonus = (player.Alignment >= 500f || player.KitsuneGrantedTiers.Contains(500)) ? 15 : 0;
            player.Population = pop;
            player.PopCap = Math.Min(player.MaxPopCap + kitsunePopBonus, cap + kitsunePopBonus);
            player.DemonCount = demons;
            player.DemonCap = GetDemonCap(team);
        }

        // =========================================================================
        // COMMAND IMPLEMENTATION (ISimCommandHost)
        // =========================================================================

        public static int GetTownCenterCap(int age) => GameData.GetTownCenterCap(age);

        private int CountTeamTownCenters(int team)
        {
            int count = 0;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team == team && b.Kind == BuildingKind.TownCenter && b.Hp > 0f)
                    count++;
            }
            return count;
        }

        public bool CanPlaceBuilding(int team, BuildingKind kind, float x, float z, out string reason)
        {
            reason = "";
            if (!TeamConstants.IsPlayableTeam(team)) { reason = "Недопустимый клан"; return false; }
            var player = Players[team];
            var stats = GameData.GetBuilding(kind);
            bool isTrainingSandbox = Config.Mode == GameMode.Training && team == 0;

            if (kind == BuildingKind.TownCenter)
            {
                int tcCap = GetTownCenterCap(player.Age);
                if (CountTeamTownCenters(team) >= tcCap)
                {
                    reason = player.Age < 2
                        ? "В I эпохе можно иметь только 1 Главную усадьбу (2-я открывается во II эпохе)."
                        : (player.Age < 4
                            ? "Во II–III эпохе можно не более 2 Главных усадеб (3-я открывается в IV эпохе)."
                            : "Достигнут предел: максимум 3 Главные усадьбы.");
                    return false;
                }
            }

            if (!isTrainingSandbox && player.Age < stats.AgeReq) { reason = $"Требуется эпоха {stats.AgeReq}"; return false; }
            if (!isTrainingSandbox && stats.RequiredOniKarma > 0f && MathF.Max(0f, -player.Alignment) < stats.RequiredOniKarma)
            {
                reason = $"Требуется карма Демона Они >= {stats.RequiredOniKarma}";
                return false;
            }
            if (!isTrainingSandbox && kind == BuildingKind.Shrine && HasDemonBarracks(team))
            {
                reason = "Казармы Демонов запрещают святилища";
                return false;
            }
            if (MathF.Abs(x) > MapData.MapHalf - 6f || MathF.Abs(z) > MapData.MapHalf - 6f)
            {
                reason = "За границей карты";
                return false;
            }
            if (Map.IsOnBridge(x, z, 2.4f))
            {
                reason = "Нельзя строить на мосту";
                return false;
            }
            if (Map.IsWater(x, z) || Map.SampleHeight(x, z) < 0.2f || Map.SampleNormal(x, z).Y < 0.8f)
            {
                reason = "Неровная почва или вода";
                return false;
            }

            float rad = stats.FootprintRadius;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp <= 0f) continue;
                float minD = rad + b.Radius * 0.85f;
                bool isWallOrGate = kind == BuildingKind.Wall || kind == BuildingKind.Gate;
                bool otherWallOrGate = b.Kind == BuildingKind.Wall || b.Kind == BuildingKind.Gate;
                if (isWallOrGate && otherWallOrGate)
                    minD = (kind == BuildingKind.Gate && b.Kind == BuildingKind.Gate) ? 4.4f : 3.8f;
                else if ((kind == BuildingKind.Wall && b.Kind == BuildingKind.WatchTower) ||
                         (kind == BuildingKind.WatchTower && b.Kind == BuildingKind.Wall))
                    minD = 3.25f;
                if (Hypot(b.X - x, b.Z - z) < minD) { reason = "Пересечение с постройкой"; return false; }
            }
            for (int i = 0; i < Resources.Count; i++)
            {
                var r = Resources[i];
                if (r.Depleted || r.Amount <= 0f) continue;
                if (Hypot(r.X - x, r.Z - z) < rad + r.Radius * 0.65f) { reason = "Мешает ресурс"; return false; }
            }
            return true;
        }

        private Resources ComputeEffectiveBuildingCost(int team, BuildingKind kind)
        {
            var stats = GameData.GetBuilding(kind);
            var player = Players[team];
            var mods = GameData.GetCiv(player.Civ).Modifiers;
            var cost = stats.Cost;

            float woodMult = 1f;
            foreach (var tid in player.ResearchedTechs)
                woodMult -= GameData.GetTech(tid).Effects.WoodBuildingDiscount;
            woodMult = MathF.Max(0.5f, woodMult);

            if (kind == BuildingKind.TownCenter) woodMult *= mods.TcWoodCostMultiplier;
            if (kind == BuildingKind.Farm) woodMult *= mods.FarmCostMultiplier;
            if (kind == BuildingKind.Shrine || kind == BuildingKind.Dojo)
            {
                cost.Wood = MathF.Round(cost.Wood * mods.ShrineDojoCostMultiplier);
                cost.Stone = MathF.Round(cost.Stone * mods.ShrineDojoCostMultiplier);
            }
            cost.Wood = MathF.Round(cost.Wood * woodMult);
            return cost;
        }

        private void EjectUnitsFromBuildingFootprint(BuildingEntity b)
        {
            if (b.Kind == BuildingKind.Farm || b.Kind == BuildingKind.Gate) return;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Hp <= 0f || u.GarrisonedInId >= 0 || IsUnitFlying(u)) continue;
                float minDist = b.Radius + u.Radius + 0.45f;
                float dx = u.X - b.X;
                float dz = u.Z - b.Z;
                if (dx * dx + dz * dz >= minDist * minDist) continue;

                float baseAng = (dx * dx + dz * dz > 1e-4f)
                    ? MathF.Atan2(dz, dx)
                    : ((unchecked((uint)u.Id * 2654435761u)) % 360u) * (MathF.PI / 180f);

                bool placed = false;
                for (float rOff = 0f; rOff <= 2.4f && !placed; rOff += 0.8f)
                {
                    float r = minDist + rOff;
                    for (int s = 0; s < 16; s++)
                    {
                        float ang = baseAng + (s == 0 ? 0f : (s % 2 == 1 ? 1f : -1f) * ((s + 1) / 2) * (MathF.PI / 8f));
                        float cx = Math.Clamp(b.X + MathF.Cos(ang) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float cz = Math.Clamp(b.Z + MathF.Sin(ang) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        if (Nav.IsWorldWalkable(cx, cz) && IsSpotClearOfSolidBuildings(cx, cz, u.Radius + 0.25f))
                        {
                            u.X = cx;
                            u.Z = cz;
                            u.Y = Map.SampleHeight(cx, cz);
                            u.Waypoints.Clear();
                            placed = true;
                            break;
                        }
                    }
                }

                if (!placed)
                {
                    float rx = Math.Clamp(b.X + MathF.Cos(baseAng) * minDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    float rz = Math.Clamp(b.Z + MathF.Sin(baseAng) * minDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    var cell = Map.WorldToCell(rx, rz);
                    if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 12))
                    {
                        var w = Map.CellToWorld(wcx, wcz);
                        u.X = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        u.Z = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    }
                    else
                    {
                        u.X = rx;
                        u.Z = rz;
                    }
                    u.Y = Map.SampleHeight(u.X, u.Z);
                    u.Waypoints.Clear();
                }
            }
        }

        private bool IsUnitBusyForQueue(UnitEntity u, bool forBuildQueue = false)
        {
            if (u.Order.Kind == OrderKind.Idle) return false;
            // When starting a Shift-build chain with a gathering villager (who has no queued builds yet),
            // interrupt the infinite gathering loop immediately so building #1 begins right away,
            // and buildings #2, #3, #4 strictly queue in exact FIFO placement order!
            if (forBuildQueue && u.QueuedOrders.Count == 0 &&
                (u.Order.Kind == OrderKind.Gather || u.Order.Kind == OrderKind.ReturnResource))
                return false;
            if (u.Order.Kind == OrderKind.Build)
            {
                if (!_buildingById.TryGetValue(u.Order.TargetId, out var curB) || curB.Hp <= 0f || curB.IsConstructed)
                    return false;
            }
            return true;
        }

        public static bool IsSquadCommanderEligible(UnitKind kind)
        {
            if (kind == UnitKind.Villager || kind == UnitKind.KansaiDragon ||
                kind == UnitKind.TerracottaWarrior || kind == UnitKind.QuestSamurai || kind == UnitKind.QuestWife ||
                kind == UnitKind.BanditRaider || kind == UnitKind.EdoiaVillager || kind == UnitKind.ShumonRider ||
                kind == UnitKind.PeacefulPeasant)
                return false;
            return !GameData.GetUnit(kind).IsAltarHero;
        }

        public static Resources ComputeSquadCommanderCost(UnitKind kind)
        {
            var baseCost = GameData.GetUnit(kind).Cost;
            return new Resources(
                MathF.Ceiling(baseCost.Wood * 1.45f / 5f) * 5f,
                MathF.Ceiling(baseCost.Food * 1.45f / 5f) * 5f,
                MathF.Ceiling(baseCost.Gold * 1.45f / 5f) * 5f + 20f,
                MathF.Ceiling(baseCost.Stone * 1.45f / 5f) * 5f
            );
        }

        public int SummonSquadCommander(int team, int refUnitId)
        {
            if (TeamConstants.IsPlayableTeam(team))
            {
                float ex = Map.HasPlayerBase[team] ? Map.PlayerBases[team].X : 0f;
                float ez = Map.HasPlayerBase[team] ? Map.PlayerBases[team].Z : 0f;
                float ey = Map.SampleHeight(ex, ez) + 1.4f;
                if (_unitById.TryGetValue(refUnitId, out var refUnit))
                {
                    ex = refUnit.X;
                    ey = refUnit.Y + 1.4f;
                    ez = refUnit.Z;
                }
                EmitEvent(SimEventType.ToastNotice, team, ex, ey, ez, refUnitId,
                    "Командира можно призвать только в Казарме или Замке (Додзё, Стрельбище, Конюшня, Замок)!");
            }
            return -1;
        }

        public int SummonCommanderFromBuilding(int team, int buildingId, UnitKind unitKind)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return -1;
            var player = Players[team];
            if (player.Defeated) return -1;
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Team != team || b.Hp <= 0f || !b.IsConstructed)
                return -1;
            if (b.Kind != BuildingKind.Dojo && b.Kind != BuildingKind.Archery &&
                b.Kind != BuildingKind.Stable && b.Kind != BuildingKind.Castle)
            {
                EmitEvent(SimEventType.ToastNotice, team, b.X, b.Y + 1.5f, b.Z, b.Id,
                    "Командира можно призвать только в Казарме или Замке (Додзё, Стрельбище, Конюшня, Замок)!");
                return -1;
            }
            if (!IsSquadCommanderEligible(unitKind)) return -1;

            // Enforce MAX 1 active Squad Commander per clan
            for (int i = 0; i < Units.Count; i++)
            {
                var cu = Units[i];
                if (cu.Team == team && cu.Hp > 0f && cu.IsSquadCommander)
                {
                    EmitEvent(SimEventType.ToastNotice, team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        "У клана уже есть командир отряда (максимум 1)!");
                    return -1;
                }
            }

            // Enforce 5-minute (300s) clan-wide Commander cooldown
            if (player.CommanderCooldown > 0.05f)
            {
                int totalSec = (int)MathF.Ceiling(player.CommanderCooldown);
                int mins = totalSec / 60;
                int secs = totalSec % 60;
                EmitEvent(SimEventType.ToastNotice, team, b.X, b.Y + 1.5f, b.Z, b.Id,
                    $"Командир на перезарядке ({mins}:{secs:00})!");
                return -1;
            }

            var stats = GameData.GetUnit(unitKind);
            bool isFree = Config.Mode == GameMode.Training && team == 0;
            if (!isFree)
            {
                if (player.Population + stats.PopCost > player.PopCap)
                {
                    EmitEvent(SimEventType.ToastNotice, team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        "Недостаточно лимита населения для призыва командира!");
                    return -1;
                }
                var cost = ComputeSquadCommanderCost(unitKind);
                if (!player.Resources.CanAfford(cost))
                {
                    EmitEvent(SimEventType.ToastNotice, team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        "Недостаточно ресурсов для призыва командира отряда!");
                    return -1;
                }
                player.Resources.Deduct(cost);
            }

            float uRad = stats.Radius;
            float baseAng = b.HasRallyPoint
                ? MathF.Atan2(b.RallyPoint.Z - b.Z, b.RallyPoint.X - b.X)
                : _rng.NextFloat() * MathF.PI * 2f;
            float baseDist = b.Radius + uRad + 0.85f;
            float sx = Math.Clamp(b.X + MathF.Cos(baseAng) * baseDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float sz = Math.Clamp(b.Z + MathF.Sin(baseAng) * baseDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            bool foundSpawn = false;
            for (int pass = 0; pass < 2 && !foundSpawn; pass++)
            {
                bool checkUnits = pass == 0;
                float maxROff = checkUnits ? 3.2f : 2.4f;
                for (float rOff = 0f; rOff <= maxROff && !foundSpawn; rOff += 0.8f)
                {
                    float r = baseDist + rOff;
                    for (int s = 0; s < 16; s++)
                    {
                        float a = baseAng + (s == 0 ? 0f : (s % 2 == 1 ? 1f : -1f) * ((s + 1) / 2) * (MathF.PI / 8f));
                        float cx = Math.Clamp(b.X + MathF.Cos(a) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float cz = Math.Clamp(b.Z + MathF.Sin(a) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        if (Nav.IsWorldWalkable(cx, cz) &&
                            IsSpotClearOfSolidBuildings(cx, cz, uRad + 0.25f) &&
                            (!checkUnits || IsSpotClearOfUnits(cx, cz, uRad)))
                        {
                            sx = cx;
                            sz = cz;
                            foundSpawn = true;
                            break;
                        }
                    }
                }
            }
            if (!foundSpawn)
            {
                var cell = Map.WorldToCell(sx, sz);
                if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 12))
                {
                    var w = Map.CellToWorld(wcx, wcz);
                    sx = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    sz = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                }
            }

            var cmd = SpawnUnitEntity(team, unitKind, sx, sz, baseAng);
            cmd.IsSquadCommander = true;
            cmd.CommanderAuraTimer = 1.5f;
            cmd.MaxHp = MathF.Round(cmd.MaxHp * 1.30f);
            cmd.Hp = cmd.MaxHp;
            player.CommanderCooldown = 300f;
            player.Stats.UnitsTrained++;
            if (b.HasRallyPoint)
                AssignSpawnedUnitRallyOrder(cmd, b);
            RecomputePopulation(team);
            EmitEvent(SimEventType.WarCry, team, cmd.X, cmd.Y + 1.5f, cmd.Z, cmd.Id, "squad_commander");
            EmitEvent(SimEventType.UnitTrained, team, cmd.X, cmd.Y + 1.0f, cmd.Z, cmd.Id, EnumCodec.ToKey(cmd.Kind));
            return cmd.Id;
        }

        private static void EnqueueUnitOrder(UnitEntity u, in UnitOrder order)
        {
            if (u.QueuedOrders.Count < MaxQueuedOrders)
                u.QueuedOrders.Add(order);
        }

        public BuildingEntity? IssueBuild(IReadOnlyList<int> unitIds, BuildingKind kind, float x, float z, float rotation = 0f) =>
            IssueBuild(unitIds, kind, x, z, rotation, false);

        public BuildingEntity? IssueBuild(IReadOnlyList<int> unitIds, BuildingKind kind, float x, float z, float rotation, bool queued)
        {
            if (unitIds.Count == 0) return null;
            UnitEntity? firstBuilder = null;
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (_unitById.TryGetValue(unitIds[i], out var u) && u.Hp > 0f && GameData.GetUnit(u.Kind).CanBuild)
                {
                    firstBuilder = u;
                    break;
                }
            }
            if (firstBuilder == null) return null;
            int team = firstBuilder.Team;
            if (!CanPlaceBuilding(team, kind, x, z, out string cantReason))
            {
                if (kind == BuildingKind.TownCenter && !string.IsNullOrEmpty(cantReason))
                    EmitEvent(SimEventType.ToastNotice, team, x, Map.SampleHeight(x, z) + 1.5f, z, -1, cantReason);
                return null;
            }

            var player = Players[team];
            var cost = ComputeEffectiveBuildingCost(team, kind);
            if (!player.Resources.CanAfford(cost)) return null;
            player.Resources.Deduct(cost);

            var bldg = SpawnBuildingEntity(team, kind, x, z, rotation, false);
            if (kind != BuildingKind.Farm && kind != BuildingKind.Gate)
            {
                Nav.RebuildObstacles(Buildings, Resources);
                _navDirty = false;
                EjectUnitsFromBuildingFootprint(bldg);
            }

            var buildOrder = new UnitOrder { Kind = OrderKind.Build, TargetId = bldg.Id, HasTargetPos = true, TargetPos = new Vec2(x, z) };
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Team != team || u.Hp <= 0f || !GameData.GetUnit(u.Kind).CanBuild)
                    continue;
                if (queued && IsUnitBusyForQueue(u, forBuildQueue: true))
                {
                    EnqueueUnitOrder(u, in buildOrder);
                }
                else
                {
                    if (!queued) u.QueuedOrders.Clear();
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                    u.Order = buildOrder;
                    AssignApproachPath(u, x, z, bldg.Radius + u.Radius + 0.65f, true);
                }
            }

            if (kind == BuildingKind.DemonBarracks && !(Config.Mode == GameMode.Training && team == 0))
                EnforceDemonBarracksCovenant(team);

            return bldg;
        }

        public void IssueRepair(IReadOnlyList<int> unitIds, int buildingId) =>
            IssueRepair(unitIds, buildingId, false);

        public void IssueRepair(IReadOnlyList<int> unitIds, int buildingId, bool queued)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f) return;
            var repOrder = new UnitOrder
            {
                Kind = b.IsConstructed ? OrderKind.Repair : OrderKind.Build,
                TargetId = buildingId,
                HasTargetPos = true,
                TargetPos = new Vec2(b.X, b.Z)
            };
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || !GameData.GetUnit(u.Kind).CanBuild)
                    continue;
                bool canHelpNeutralStorm = b.Team == TeamConstants.NeutralPeasants && b.IsStormDamaged && b.Hp < b.MaxHp;
                if (!AreTeamsAllied(u.Team, b.Team) && !canHelpNeutralStorm)
                    continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in repOrder);
                }
                else
                {
                    if (!queued) u.QueuedOrders.Clear();
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                    u.Order = repOrder;
                    AssignApproachPath(u, b.X, b.Z, b.Radius + u.Radius + 0.65f, true);
                }
            }
        }

        private void ClampToWalkableTarget(UnitEntity u, ref float tx, ref float tz)
        {
            tx = Math.Clamp(tx, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            tz = Math.Clamp(tz, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            if (!IsUnitFlying(u) && !Nav.IsWorldWalkable(tx, tz))
            {
                var cell = Map.WorldToCell(tx, tz);
                if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 12))
                {
                    var w = Map.CellToWorld(wcx, wcz);
                    tx = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    tz = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                }
            }
        }

        public void IssueMoveFormationSlots(IReadOnlyList<int> unitIds, float[] targetXs, float[] targetZs, float[]? targetRots, bool queued = false)
        {
            if (unitIds == null || targetXs == null || targetZs == null) return;
            int n = Math.Min(unitIds.Count, Math.Min(targetXs.Length, targetZs.Length));
            if (n <= 0) return;

            var validUnits = new List<(UnitEntity u, float tx, float tz, bool hasRot, float rot)>(n);
            float sumTx = 0f, sumTz = 0f;
            float sumCurX = 0f, sumCurZ = 0f;
            float sumSin = 0f, sumCos = 0f;
            int rotCount = 0;
            float minSpeed = float.PositiveInfinity;

            for (int i = 0; i < n; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                float tx = targetXs[i];
                float tz = targetZs[i];
                ClampToWalkableTarget(u, ref tx, ref tz);
                bool hasRot = targetRots != null && i < targetRots.Length;
                float rot = hasRot ? targetRots![i] : 0f;

                validUnits.Add((u, tx, tz, hasRot, rot));
                sumTx += tx;
                sumTz += tz;
                sumCurX += u.X;
                sumCurZ += u.Z;
                if (hasRot)
                {
                    sumSin += MathF.Sin(rot);
                    sumCos += MathF.Cos(rot);
                    rotCount++;
                }
                float effSpd = GetEffectiveUnitSpeed(u, GameData.GetUnit(u.Kind), ignoreFormationCap: true);
                if (effSpd < minSpeed) minSpeed = effSpd;
            }

            int validCount = validUnits.Count;
            if (validCount == 0) return;

            float cx = sumTx / validCount;
            float cz = sumTz / validCount;
            float curX = sumCurX / validCount;
            float curZ = sumCurZ / validCount;

            float baseRot;
            if (rotCount > 0 && Hypot(sumSin, sumCos) > 1e-3f)
            {
                baseRot = MathF.Atan2(sumSin, sumCos);
            }
            else if (Hypot(cx - curX, cz - curZ) > 0.25f)
            {
                baseRot = MathF.Atan2(cx - curX, cz - curZ);
            }
            else
            {
                float uSin = 0f, uCos = 0f;
                for (int i = 0; i < validCount; i++)
                {
                    uSin += MathF.Sin(validUnits[i].u.Rotation);
                    uCos += MathF.Cos(validUnits[i].u.Rotation);
                }
                baseRot = Hypot(uSin, uCos) > 1e-3f ? MathF.Atan2(uSin, uCos) : 0f;
            }

            float fwdX = MathF.Sin(baseRot), fwdZ = MathF.Cos(baseRot);
            float rightX = MathF.Cos(baseRot), rightZ = -MathF.Sin(baseRot);
            int shapeId = validCount >= 2 ? _nextId++ : 0;
            float speedCap = (validCount >= 2 && float.IsFinite(minSpeed)) ? minSpeed : 0f;

            for (int i = 0; i < validCount; i++)
            {
                var (u, tx, tz, hasRot, rot) = validUnits[i];
                if (validCount >= 2)
                {
                    float dx = tx - cx;
                    float dz = tz - cz;
                    u.HasCustomFormation = true;
                    u.CustomFormationId = shapeId;
                    u.CustomOffsetX = dx * rightX + dz * rightZ;
                    u.CustomOffsetZ = dx * fwdX + dz * fwdZ;
                }

                var moveOrder = new UnitOrder
                {
                    Kind = OrderKind.Move,
                    HasTargetPos = true,
                    TargetPos = new Vec2(tx, tz),
                    TargetId = -1,
                    HasFinalFacing = hasRot,
                    FinalFacing = hasRot ? rot : 0f,
                };

                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in moveOrder);
                    continue;
                }

                if (!queued) u.QueuedOrders.Clear();
                CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                u.GatherTool = VillagerTool.None;
                u.GuardPos = new Vec2(tx, tz);
                u.HasGuardPos = true;
                u.HasFinalFacing = hasRot;
                u.FinalFacing = hasRot ? rot : 0f;
                u.FormationMoveSpeedCap = speedCap;
                u.Order = moveOrder;
                u.DevourTargetUnitId = -1;
                if (u.Kind == UnitKind.Villager)
                {
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                }
                AssignUnitPath(u, tx, tz, true);
            }
        }

        public void IssueMove(IReadOnlyList<int> unitIds, float x, float z, bool attackMove = false) =>
            IssueMove(unitIds, x, z, attackMove, false);

        public void IssueMove(IReadOnlyList<int> unitIds, float x, float z, bool attackMove, bool queued)
        {
            int count = unitIds.Count;
            if (count == 0) return;
            float gx = Math.Clamp(x, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float gz = Math.Clamp(z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);

            // Compute centroid for shared group pathing & detect persistent custom drawn formation
            float sumX = 0f, sumZ = 0f;
            int valid = 0;
            FormationKind form = FormationKind.Line;
            int customTotal = 0;
            for (int i = 0; i < count; i++)
            {
                if (_unitById.TryGetValue(unitIds[i], out var u) && u.Hp > 0f && u.GarrisonedInId < 0)
                {
                    if (valid == 0) form = u.Formation;
                    if (u.HasCustomFormation) customTotal++;
                    sumX += u.X; sumZ += u.Z; valid++;
                }
            }
            if (valid == 0) return;

            // Check if >= 2 valid units belong to a drawn custom formation (use majority CustomFormationId)
            int majorityShapeId = -1;
            int majorityShapeCount = 0;
            if (valid >= 2 && customTotal >= 2)
            {
                var shapeCounts = new Dictionary<int, int>(4);
                for (int i = 0; i < count; i++)
                {
                    if (_unitById.TryGetValue(unitIds[i], out var u) && u.Hp > 0f && u.GarrisonedInId < 0 && u.HasCustomFormation)
                    {
                        int c = shapeCounts.TryGetValue(u.CustomFormationId, out int prev) ? prev + 1 : 1;
                        shapeCounts[u.CustomFormationId] = c;
                        if (c > majorityShapeCount)
                        {
                            majorityShapeCount = c;
                            majorityShapeId = u.CustomFormationId;
                        }
                    }
                }
            }

            if (majorityShapeCount >= 2)
            {
                float shapeSumX = 0f, shapeSumZ = 0f;
                float shapeRotSin = 0f, shapeRotCos = 0f;
                float minSpeed = float.PositiveInfinity;
                for (int i = 0; i < count; i++)
                {
                    if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    float effSpd = GetEffectiveUnitSpeed(u, GameData.GetUnit(u.Kind), ignoreFormationCap: true);
                    if (effSpd < minSpeed) minSpeed = effSpd;
                    if (u.HasCustomFormation && u.CustomFormationId == majorityShapeId)
                    {
                        shapeSumX += u.X;
                        shapeSumZ += u.Z;
                        shapeRotSin += MathF.Sin(u.Rotation);
                        shapeRotCos += MathF.Cos(u.Rotation);
                    }
                }

                float curX = shapeSumX / majorityShapeCount;
                float curZ = shapeSumZ / majorityShapeCount;
                float marchRot = Hypot(gx - curX, gz - curZ) > 0.5f
                    ? MathF.Atan2(gx - curX, gz - curZ)
                    : (Hypot(shapeRotSin, shapeRotCos) > 1e-3f ? MathF.Atan2(shapeRotSin, shapeRotCos) : 0f);
                float cosM = MathF.Cos(marchRot);
                float sinM = MathF.Sin(marchRot);
                float speedCap = float.IsFinite(minSpeed) ? minSpeed : 0f;

                int extraIdx = 0;
                for (int i = 0; i < count; i++)
                {
                    if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    float destX, destZ;
                    if (u.HasCustomFormation && u.CustomFormationId == majorityShapeId)
                    {
                        destX = gx + u.CustomOffsetX * cosM + u.CustomOffsetZ * sinM;
                        destZ = gz - u.CustomOffsetX * sinM + u.CustomOffsetZ * cosM;
                    }
                    else
                    {
                        float colOff = (extraIdx % 4 - 1.5f) * 1.6f;
                        float rowOff = -(3.5f + (extraIdx / 4) * 1.6f);
                        destX = gx + colOff * cosM + rowOff * sinM;
                        destZ = gz - colOff * sinM + rowOff * cosM;
                        extraIdx++;
                    }
                    ClampToWalkableTarget(u, ref destX, ref destZ);

                    var moveOrder = new UnitOrder
                    {
                        Kind = attackMove ? OrderKind.AttackMove : OrderKind.Move,
                        HasTargetPos = true,
                        TargetPos = new Vec2(destX, destZ),
                        TargetId = -1,
                        HasFinalFacing = true,
                        FinalFacing = marchRot,
                    };

                    if (queued && IsUnitBusyForQueue(u))
                    {
                        EnqueueUnitOrder(u, in moveOrder);
                        continue;
                    }

                    if (!queued) u.QueuedOrders.Clear();
                    CancelPendingAttack(u);
                    u.IsAutoAcquireOrder = false;
                    u.GatherTool = VillagerTool.None;
                    u.GuardPos = new Vec2(destX, destZ);
                    u.HasGuardPos = true;
                    u.HasFinalFacing = true;
                    u.FinalFacing = marchRot;
                    u.FormationMoveSpeedCap = speedCap;
                    u.Order = moveOrder;
                    u.DevourTargetUnitId = -1;
                    if (u.Kind == UnitKind.Villager)
                    {
                        u.ManualOrderGraceTimer = 2.2f;
                        u.FleeTimer = 0f;
                        u.PreFleeGatherNodeId = -1;
                        u.PreFleeEnterpriseId = -1;
                    }
                    AssignUnitPath(u, destX, destZ, true);
                }
                return;
            }

            float cx = sumX / valid, cz = sumZ / valid;
            float moveAng = MathF.Atan2(gx - cx, gz - cz);
            float rightX = MathF.Cos(moveAng), rightZ = -MathF.Sin(moveAng);
            float fwdX = MathF.Sin(moveAng), fwdZ = MathF.Cos(moveAng);

            // Compute shared trunk path once for large non-queued groups!
            _sharedPathBuf.Clear();
            if (!queued && valid >= 3)
                Nav.FindPath(cx, cz, gx, gz, _sharedPathBuf, 5000);

            int cols = form == FormationKind.Box ? Math.Max(2, (int)MathF.Ceiling(MathF.Sqrt(valid)))
                : form == FormationKind.Staggered ? Math.Max(3, (int)MathF.Ceiling(MathF.Sqrt(valid) * 1.4f))
                : Math.Min(valid, 8);
            float spacing = form == FormationKind.Staggered ? 2.15f : 1.55f;

            int idx = 0;
            for (int i = 0; i < count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                int row = idx / cols;
                int col = idx % cols;
                float colOff = (col - (Math.Min(cols, valid - row * cols) - 1) * 0.5f) * spacing;
                float rowOff = -row * spacing;
                if (form == FormationKind.Staggered && (row % 2 == 1)) colOff += spacing * 0.5f;

                float tx = Math.Clamp(gx + rightX * colOff + fwdX * rowOff, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float tz = Math.Clamp(gz + rightZ * colOff + fwdZ * rowOff, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);

                var moveOrder = new UnitOrder
                {
                    Kind = attackMove ? OrderKind.AttackMove : OrderKind.Move,
                    HasTargetPos = true,
                    TargetPos = new Vec2(tx, tz),
                    TargetId = -1
                };

                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in moveOrder);
                    idx++;
                    continue;
                }

                // SC2 Stutter-Step: issuing Move cancels any unfinished attack windup cleanly
                // without burning the full attack cooldown!
                if (!queued) u.QueuedOrders.Clear();
                CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                u.GatherTool = VillagerTool.None;
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                u.GuardPos = new Vec2(tx, tz);
                u.HasGuardPos = true;
                u.Order = moveOrder;
                u.DevourTargetUnitId = -1;
                if (u.Kind == UnitKind.Villager)
                {
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                }

                if (IsUnitFlying(u))
                {
                    u.Waypoints.Clear();
                    u.Waypoints.Add(new Vec2(tx, tz));
                }
                else if (_sharedPathBuf.Count > 0 && valid >= 3 &&
                         Nav.HasWalkableLine(u.X, u.Z, _sharedPathBuf[0].X, _sharedPathBuf[0].Z) &&
                         Nav.HasWalkableLine(_sharedPathBuf[_sharedPathBuf.Count - 1].X, _sharedPathBuf[_sharedPathBuf.Count - 1].Z, tx, tz))
                {
                    u.Waypoints.Clear();
                    for (int w = 0; w < _sharedPathBuf.Count - 1; w++)
                        u.Waypoints.Add(_sharedPathBuf[w]);
                    u.Waypoints.Add(new Vec2(tx, tz));
                }
                else
                {
                    AssignUnitPath(u, tx, tz, true);
                }
                idx++;
            }
        }

        public void IssueAttackUnit(IReadOnlyList<int> unitIds, int targetId) =>
            IssueAttackUnit(unitIds, targetId, false);

        public void IssueAttackUnit(IReadOnlyList<int> unitIds, int targetId, bool queued)
        {
            if (!_unitById.TryGetValue(targetId, out var target) || target.Hp <= 0f) return;
            bool isDisguisedCart = IsTrojanDisguised(target);
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.Id == targetId || u.GarrisonedInId >= 0) continue;
                if (target.StealthTimer > 0f && target.Team != u.Team) continue;

                bool isAlliedTarget = target.Team != u.Team && AreTeamsAllied(u.Team, target.Team);
                bool allowPartnerManual = false;
                if (isAlliedTarget)
                {
                    if (!Config.DiplomacyMode || !_humanTeams.Contains(u.Team))
                        continue;
                    allowPartnerManual = true;
                }

                if (isDisguisedCart)
                {
                    bool suuibaCanHunt = u.Kind == UnitKind.DemonSuuiba && (AreTeamsHostile(u.Team, target.Team) || allowPartnerManual);
                    bool cartRamSelfOrEnemy = u.Kind == UnitKind.RamBombCart && !isAlliedTarget &&
                        target.Team != TeamConstants.NeutralEdoia && target.Team != TeamConstants.NeutralQuest;
                    if (!suuibaCanHunt && !cartRamSelfOrEnemy) continue;
                }

                bool cartCanTarget = u.Kind == UnitKind.RamBombCart && !isAlliedTarget &&
                    target.Team != TeamConstants.NeutralEdoia && target.Team != TeamConstants.NeutralQuest;
                if (!cartCanTarget && !allowPartnerManual && !AreTeamsHostile(u.Team, target.Team)) continue;

                bool sameTargetRepeat = !queued && u.Order.Kind == OrderKind.AttackUnit && u.Order.TargetId == targetId;
                if (sameTargetRepeat)
                {
                    // Spam-clicking the SAME target must NEVER disrupt an active swing, windup, or pursuit path!
                    u.QueuedOrders.Clear();
                    u.IsAutoAcquireOrder = false;
                    u.HasGuardPos = false;
                    u.HasFinalFacing = false;
                    u.FormationMoveSpeedCap = 0f;
                    u.Order.TargetPos = new Vec2(target.X, target.Z);
                    u.Order.AllowPartnerAttack |= allowPartnerManual;
                    float curDist = Hypot(target.X - u.X, target.Z - u.Z);
                    float effRng = GetEffectiveUnitRange(u) + target.Radius + (IsMeleeOnlyAttacker(u.Kind) ? (u.Radius + 0.45f) : 0f);
                    if (curDist <= effRng)
                    {
                        u.Waypoints.Clear();
                    }
                    else if (u.Waypoints.Count == 0 && u.PendingAttackTimer <= 0f)
                    {
                        AssignUnitPath(u, target.X, target.Z, false);
                    }
                    continue;
                }

                var atkOrder = new UnitOrder
                {
                    Kind = OrderKind.AttackUnit,
                    TargetId = targetId,
                    HasTargetPos = true,
                    TargetPos = new Vec2(target.X, target.Z),
                    AllowPartnerAttack = allowPartnerManual,
                };
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in atkOrder);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                if (u.PendingAttackTimer > 0f && (u.PendingAttackTargetType != PendingTargetType.Unit || u.PendingAttackTargetId != targetId))
                    CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                u.HasGuardPos = false;
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                u.Order = atkOrder;
                if (u.Kind == UnitKind.Villager)
                {
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                }
                float dToTgt = Hypot(target.X - u.X, target.Z - u.Z);
                float rngToTgt = GetEffectiveUnitRange(u) + target.Radius + (IsMeleeOnlyAttacker(u.Kind) ? (u.Radius + 0.45f) : 0f);
                if (dToTgt <= rngToTgt && dToTgt >= GameData.GetUnit(u.Kind).MinRange)
                    u.Waypoints.Clear();
                else
                    AssignUnitPath(u, target.X, target.Z, false);
            }
        }

        public void IssueAttackBuilding(IReadOnlyList<int> unitIds, int targetId) =>
            IssueAttackBuilding(unitIds, targetId, false);

        public void IssueAttackBuilding(IReadOnlyList<int> unitIds, int targetId, bool queued)
        {
            if (!_buildingById.TryGetValue(targetId, out var b) || b.Hp <= 0f) return;
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                bool isAlliedBldg = b.Team != u.Team && AreTeamsAllied(u.Team, b.Team);
                bool allowPartnerManual = false;
                if (isAlliedBldg)
                {
                    if (!Config.DiplomacyMode || !_humanTeams.Contains(u.Team))
                        continue;
                    allowPartnerManual = true;
                }
                bool cartCanTarget = u.Kind == UnitKind.RamBombCart && !isAlliedBldg &&
                    b.Team != TeamConstants.NeutralEdoia && b.Team != TeamConstants.NeutralQuest;
                if (!cartCanTarget && !allowPartnerManual && !AreTeamsHostile(u.Team, b.Team)) continue;
                if (b.Team == TeamConstants.NeutralPeasants && u.Kind == UnitKind.Villager && b.IsStormDamaged)
                {
                    // Villagers never attack a storm-damaged repair-quest peasant building; repair it instead!
                    IssueRepair(new[] { u.Id }, targetId, queued);
                    continue;
                }
                bool sameBldgRepeat = !queued && u.Order.Kind == OrderKind.AttackBuilding && u.Order.TargetId == targetId;
                if (sameBldgRepeat)
                {
                    u.QueuedOrders.Clear();
                    u.IsAutoAcquireOrder = false;
                    u.HasGuardPos = false;
                    u.HasFinalFacing = false;
                    u.FormationMoveSpeedCap = 0f;
                    u.Order.TargetPos = new Vec2(b.X, b.Z);
                    u.Order.AllowPartnerAttack |= allowPartnerManual;
                    float effRngB = GetEffectiveUnitRange(u);
                    bool inRngB = IsMeleeOnlyAttacker(u.Kind)
                        ? (ComputeDistanceToBuildingSurface(b, u.X, u.Z) <= effRngB + u.Radius + 0.45f || Hypot(b.X - u.X, b.Z - u.Z) <= effRngB + b.Radius)
                        : (Hypot(b.X - u.X, b.Z - u.Z) <= effRngB + b.Radius);
                    if (inRngB)
                        u.Waypoints.Clear();
                    else if (u.Waypoints.Count == 0 && u.PendingAttackTimer <= 0f)
                        AssignApproachPath(u, b.X, b.Z, b.Radius * 1.15f + u.Radius + 0.65f, false);
                    continue;
                }
                var atkOrder = new UnitOrder
                {
                    Kind = OrderKind.AttackBuilding,
                    TargetId = targetId,
                    HasTargetPos = true,
                    TargetPos = new Vec2(b.X, b.Z),
                    AllowPartnerAttack = allowPartnerManual,
                };
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in atkOrder);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                if (u.PendingAttackTimer > 0f && (u.PendingAttackTargetType != PendingTargetType.Building || u.PendingAttackTargetId != targetId))
                    CancelPendingAttack(u);
                u.IsAutoAcquireOrder = false;
                u.HasGuardPos = false;
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                u.Order = atkOrder;
                if (u.Kind == UnitKind.Villager)
                {
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                }
                AssignApproachPath(u, b.X, b.Z, b.Radius * 1.15f + u.Radius + 0.65f, false);
            }
        }

        public void IssueHuntAnimal(IReadOnlyList<int> unitIds, int animalId) =>
            IssueHuntAnimal(unitIds, animalId, false);

        public void IssueHuntAnimal(IReadOnlyList<int> unitIds, int animalId, bool queued)
        {
            if (!_animalById.TryGetValue(animalId, out var a) || a.IsSacred) return;
            if (a.Dead)
            {
                if (a.Kind == NatureKind.Deer && a.CarcassNodeId >= 0 &&
                    _resourceById.TryGetValue(a.CarcassNodeId, out var cNode) && !cNode.Depleted && cNode.Amount > 0.05f)
                {
                    var gatherOrder = new UnitOrder { Kind = OrderKind.Gather, TargetId = cNode.Id, HasTargetPos = true, TargetPos = new Vec2(cNode.X, cNode.Z) };
                    for (int i = 0; i < unitIds.Count; i++)
                    {
                        if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0 || !GameData.GetUnit(u.Kind).CanGather)
                            continue;
                        if (queued && IsUnitBusyForQueue(u))
                        {
                            EnqueueUnitOrder(u, in gatherOrder);
                            continue;
                        }
                        if (!queued) u.QueuedOrders.Clear();
                        AssignGatherNode(u, cNode);
                    }
                }
                return;
            }
            var huntOrder = new UnitOrder { Kind = OrderKind.AttackAnimal, TargetId = animalId, HasTargetPos = true, TargetPos = new Vec2(a.X, a.Z) };
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in huntOrder);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                u.IsAutoAcquireOrder = false;
                u.HasGuardPos = false;
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                if (u.Kind == UnitKind.Villager)
                {
                    if (a.Kind == NatureKind.Deer) u.GatherTool = VillagerTool.Spear;
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                }
                u.Order = huntOrder;
                AssignUnitPath(u, a.X, a.Z, false);
            }
        }

        public void IssueGather(IReadOnlyList<int> unitIds, int resourceId) =>
            IssueGather(unitIds, resourceId, false);

        public void IssueGather(IReadOnlyList<int> unitIds, int resourceId, bool queued)
        {
            if (!_resourceById.TryGetValue(resourceId, out var node) || node.Depleted) return;
            var gatherOrder = new UnitOrder { Kind = OrderKind.Gather, TargetId = node.Id, HasTargetPos = true, TargetPos = new Vec2(node.X, node.Z) };
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || !GameData.GetUnit(u.Kind).CanGather) continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in gatherOrder);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                AssignGatherNode(u, node);
            }
        }

        private void AssignGatherNode(UnitEntity u, ResourceNode node)
        {
            u.HasTargetGatherKind = true;
            u.TargetGatherKind = node.ResourceKind;
            u.LastGatherNodeId = node.Id;
            u.HasFinalFacing = false;
            u.FormationMoveSpeedCap = 0f;
            u.GatherTool = VillagerTool.None;
            u.FleeTimer = 0f;
            u.PreFleeGatherNodeId = -1;
            u.PreFleeEnterpriseId = -1;
            u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = node.Id, HasTargetPos = true, TargetPos = new Vec2(node.X, node.Z) };
            if (node.Kind == NatureKind.BerryBush || node.Kind == NatureKind.Deer)
            {
                float standRad = node.Kind == NatureKind.BerryBush ? 0.82f : 1.02f;
                float angle = (u.Id * 2.39996f) % (MathF.PI * 2f);
                float sx = Math.Clamp(node.X + MathF.Cos(angle) * standRad, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float sz = Math.Clamp(node.Z + MathF.Sin(angle) * standRad, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                if (Nav.IsWorldWalkable(sx, sz) && IsSpotClearOfSolidBuildings(sx, sz, u.Radius + 0.15f))
                    AssignUnitPath(u, sx, sz, false);
                else
                    AssignApproachPath(u, node.X, node.Z, standRad, false);
            }
            else
            {
                float standRad = node.Radius + u.Radius + 0.45f;
                AssignApproachPath(u, node.X, node.Z, standRad, false);
            }
        }

        internal bool IsFarmOccupiedByAnother(int farmId, int excludeUnitId)
        {
            for (int j = 0; j < Units.Count; j++)
            {
                var o = Units[j];
                if (o.Id == excludeUnitId || o.Hp <= 0f || o.GarrisonedInId >= 0) continue;
                if (o.Order.Kind == OrderKind.Gather && o.Order.TargetId == farmId)
                    return true;
                if (o.Order.Kind == OrderKind.ReturnResource && o.LastGatherNodeId == farmId)
                    return true;
            }
            return false;
        }

        internal BuildingEntity? FindNearestFreeFarm(int team, float x, float z, float maxDist, int excludeFarmId, int excludeUnitId)
        {
            BuildingEntity? best = null;
            float bestD = maxDist;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Id == excludeFarmId || b.Team != team || b.Kind != BuildingKind.Farm ||
                    b.Hp <= 0f || !b.IsConstructed || b.FoodRemaining <= 0.05f)
                    continue;
                if (IsFarmOccupiedByAnother(b.Id, excludeUnitId)) continue;
                float d = Hypot(b.X - x, b.Z - z);
                if (d < bestD)
                {
                    bestD = d;
                    best = b;
                }
            }
            return best;
        }

        public void IssueGatherFarm(IReadOnlyList<int> unitIds, int farmId) =>
            IssueGatherFarm(unitIds, farmId, false);

        public void IssueGatherFarm(IReadOnlyList<int> unitIds, int farmId, bool queued)
        {
            if (!_buildingById.TryGetValue(farmId, out var farm) || farm.Hp <= 0f) return;
            if (farm.EnterpriseId > 0)
            {
                IssueGatherEnterprise(unitIds, farm.EnterpriseId, queued);
                return;
            }
            if (farm.Kind != BuildingKind.Farm || farm.FoodRemaining <= 0.05f) return;

            var farmOrder = new UnitOrder { Kind = OrderKind.Gather, TargetId = farm.Id, HasTargetPos = true, TargetPos = new Vec2(farm.X, farm.Z) };
            bool assignedClickedFarm = false;
            bool emittedWarning = false;

            // Strictly 1 villager per Rice Farm (checked across Gather AND ReturnResource)!
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || !GameData.GetUnit(u.Kind).CanGather) continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    if (!assignedClickedFarm && !IsFarmOccupiedByAnother(farm.Id, u.Id))
                    {
                        EnqueueUnitOrder(u, in farmOrder);
                        assignedClickedFarm = true;
                        continue;
                    }
                    var freeQueuedFarm = assignedClickedFarm ? FindNearestFreeFarm(u.Team, farm.X, farm.Z, 12.0f, farm.Id, u.Id) : null;
                    if (freeQueuedFarm != null)
                    {
                        var altOrder = new UnitOrder { Kind = OrderKind.Gather, TargetId = freeQueuedFarm.Id, HasTargetPos = true, TargetPos = new Vec2(freeQueuedFarm.X, freeQueuedFarm.Z) };
                        EnqueueUnitOrder(u, in altOrder);
                        continue;
                    }
                    if (!emittedWarning)
                    {
                        emittedWarning = true;
                        EmitEvent(SimEventType.FarmOccupied, u.Team, farm.X, farm.Y + 1f, farm.Z, farm.Id);
                        EmitEvent(SimEventType.ToastNotice, u.Team, farm.X, farm.Y + 1.3f, farm.Z, farm.Id,
                            "На одном рисовом поле может работать только 1 крестьянин! Постройте ещё поле.");
                    }
                    continue;
                }

                bool occupied = assignedClickedFarm || IsFarmOccupiedByAnother(farm.Id, u.Id);
                if (!occupied)
                {
                    if (!queued) u.QueuedOrders.Clear();
                    u.HasTargetGatherKind = true;
                    u.TargetGatherKind = ResourceKind.Food;
                    u.LastGatherNodeId = farm.Id;
                    u.Order = farmOrder;
                    AssignApproachPath(u, farm.X, farm.Z, 1.15f, false);
                    assignedClickedFarm = true;
                    continue;
                }

                // If a group of villagers was ordered onto 1 farm, auto-spread overflow villagers to adjacent free farms within 12m
                if (assignedClickedFarm)
                {
                    var freeFarm = FindNearestFreeFarm(u.Team, farm.X, farm.Z, 12.0f, farm.Id, u.Id);
                    if (freeFarm != null)
                    {
                        if (!queued) u.QueuedOrders.Clear();
                        u.HasTargetGatherKind = true;
                        u.TargetGatherKind = ResourceKind.Food;
                        u.LastGatherNodeId = freeFarm.Id;
                        u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = freeFarm.Id, HasTargetPos = true, TargetPos = new Vec2(freeFarm.X, freeFarm.Z) };
                        AssignApproachPath(u, freeFarm.X, freeFarm.Z, 1.15f, false);
                        continue;
                    }
                }

                if (!emittedWarning)
                {
                    emittedWarning = true;
                    EmitEvent(SimEventType.FarmOccupied, u.Team, farm.X, farm.Y + 1f, farm.Z, farm.Id);
                    EmitEvent(SimEventType.ToastNotice, u.Team, farm.X, farm.Y + 1.3f, farm.Z, farm.Id,
                        "На одном рисовом поле может работать только 1 крестьянин! Постройте ещё поле.");
                }
            }
        }

        public int CountEnterpriseWorkers(int enterpriseId, int excludeUnitId = -1)
        {
            if (!_enterpriseById.TryGetValue(enterpriseId, out var ent) || ent.Status != 2)
                return 0;
            int count = 0;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Id == excludeUnitId || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                if (u.Team != ent.AlliedTeam || u.Order.Kind != OrderKind.Gather) continue;
                if (u.Order.TargetId >= 0 && _buildingById.TryGetValue(u.Order.TargetId, out var tb) && tb.EnterpriseId == enterpriseId)
                    count++;
            }
            return count;
        }

        private int GetEnterpriseWorkerSlot(NeutralEnterpriseEntity ent, int unitId)
        {
            int slot = 0;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Hp <= 0f || u.GarrisonedInId >= 0 || u.Team != ent.AlliedTeam) continue;
                if (u.Order.Kind != OrderKind.Gather) continue;
                if (u.Order.TargetId < 0 || !_buildingById.TryGetValue(u.Order.TargetId, out var tb) || tb.EnterpriseId != ent.Id) continue;
                if (u.Id == unitId) return slot;
                slot++;
            }
            return slot;
        }

        private Vec2 GetEnterpriseWorkPos(NeutralEnterpriseEntity ent, BuildingEntity mainB, int slotIndex)
        {
            if (ent.HasWorkSpots)
                return (slotIndex <= 0) ? ent.WorkSlot0 : ent.WorkSlot1;
            float ang = (slotIndex <= 0) ? 0.35f : -0.35f;
            float r = mainB.Radius + 1.05f;
            return new Vec2(mainB.X + MathF.Cos(ang) * r, mainB.Z + MathF.Sin(ang) * r);
        }

        public void IssueGatherEnterprise(IReadOnlyList<int> unitIds, int enterpriseIdOrBuildingId, bool queued = false)
        {
            NeutralEnterpriseEntity? ent = null;
            if (!_enterpriseById.TryGetValue(enterpriseIdOrBuildingId, out ent))
            {
                if (_buildingById.TryGetValue(enterpriseIdOrBuildingId, out var bld) && bld.EnterpriseId > 0)
                    _enterpriseById.TryGetValue(bld.EnterpriseId, out ent);
            }
            if (ent == null || ent.Status != 2 || ent.ResourceRemaining <= 0.05f) return;
            if (!_buildingById.TryGetValue(ent.MainBuildingId, out var mainB) || mainB.Hp <= 0f) return;

            var entOrder = new UnitOrder { Kind = OrderKind.Gather, TargetId = mainB.Id, HasTargetPos = true, TargetPos = new Vec2(mainB.X, mainB.Z) };
            int queuedAssigned = 0;
            bool emittedFullToast = false;
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.Team != ent.AlliedTeam || !GameData.GetUnit(u.Kind).CanGather)
                    continue;

                int currentOthers = CountEnterpriseWorkers(ent.Id, u.Id);
                if (queued && IsUnitBusyForQueue(u))
                {
                    if (currentOthers + queuedAssigned >= NeutralEnterpriseEntity.MaxWorkersPerEnterprise)
                    {
                        if (!emittedFullToast)
                        {
                            emittedFullToast = true;
                            EmitEvent(SimEventType.ToastNotice, u.Team, mainB.X, mainB.Y + 1.5f, mainB.Z, mainB.Id,
                                $"На предприятии «{ent.Name}» заняты все места (макс. 2 крестьянина).");
                        }
                        continue;
                    }
                    EnqueueUnitOrder(u, in entOrder);
                    queuedAssigned++;
                    continue;
                }

                if (currentOthers >= NeutralEnterpriseEntity.MaxWorkersPerEnterprise)
                {
                    if (!emittedFullToast)
                    {
                        emittedFullToast = true;
                        EmitEvent(SimEventType.ToastNotice, u.Team, mainB.X, mainB.Y + 1.5f, mainB.Z, mainB.Id,
                            $"На предприятии «{ent.Name}» заняты все места (макс. 2 крестьянина).");
                    }
                    continue;
                }

                if (!queued) u.QueuedOrders.Clear();
                u.HasTargetGatherKind = true;
                u.TargetGatherKind = ent.YieldKind;
                u.LastGatherNodeId = mainB.Id;
                u.ManualOrderGraceTimer = 2.2f;
                u.FleeTimer = 0f;
                u.PreFleeGatherNodeId = -1;
                u.PreFleeEnterpriseId = -1;
                u.Order = entOrder;
                int slot = GetEnterpriseWorkerSlot(ent, u.Id);
                if (ent.HasWorkSpots)
                {
                    Vec2 wp = GetEnterpriseWorkPos(ent, mainB, slot);
                    AssignUnitPath(u, wp.X, wp.Z, false);
                }
                else
                {
                    AssignApproachPath(u, mainB.X, mainB.Z, mainB.Radius + u.Radius + 0.65f, false);
                }
            }
            ent.WorkersCount = CountEnterpriseWorkers(ent.Id);
        }

        public void IssueGarrison(IReadOnlyList<int> unitIds, int buildingId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f || !b.IsConstructed) return;
            var bStats = GameData.GetBuilding(b.Kind);
            if (bStats.GarrisonCap <= 0) return;
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Team != b.Team || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                u.QueuedOrders.Clear();
                if (u.Kind == UnitKind.Villager)
                {
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                }
                u.Order = new UnitOrder { Kind = OrderKind.Garrison, TargetId = buildingId, HasTargetPos = true, TargetPos = new Vec2(b.X, b.Z) };
                AssignApproachPath(u, b.X, b.Z, b.Radius + u.Radius + 0.45f, true);
            }
        }

        private void PlaceUnitOutsideBuilding(UnitEntity u, BuildingEntity b, float angle)
        {
            u.GarrisonedInId = -1;
            float rx = Math.Clamp(b.X + MathF.Cos(angle) * (b.Radius + u.Radius + 1.1f), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float rz = Math.Clamp(b.Z + MathF.Sin(angle) * (b.Radius + u.Radius + 1.1f), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            if (TryFindClearNonBuildingSpot(rx, rz, u.Radius, 0.6f, out float cx, out float cz))
            {
                u.X = cx;
                u.Z = cz;
            }
            else
            {
                u.X = rx;
                u.Z = rz;
            }
            u.Y = Map.SampleHeight(u.X, u.Z);
            u.Waypoints.Clear();
            u.Order = new UnitOrder { Kind = OrderKind.Idle };
        }

        private void SaveVillagerPreFleeWork(UnitEntity u)
        {
            if (u.Kind != UnitKind.Villager) return;
            if (u.Order.Kind == OrderKind.Gather || u.Order.Kind == OrderKind.ReturnResource)
            {
                int tgtId = (u.Order.Kind == OrderKind.Gather) ? u.Order.TargetId : u.LastGatherNodeId;
                if (tgtId >= 0 && _buildingById.TryGetValue(tgtId, out var tb))
                {
                    if (tb.EnterpriseId > 0)
                    {
                        u.PreFleeEnterpriseId = tb.EnterpriseId;
                        u.PreFleeGatherNodeId = -1;
                        return;
                    }
                    if (tb.Kind == BuildingKind.Farm)
                    {
                        u.PreFleeGatherNodeId = tb.Id;
                        u.PreFleeEnterpriseId = -1;
                        return;
                    }
                }
                if (tgtId >= 0 && _resourceById.ContainsKey(tgtId))
                {
                    u.PreFleeGatherNodeId = tgtId;
                    u.PreFleeEnterpriseId = -1;
                }
            }
        }

        private bool ResumeVillagerPreFleeWork(UnitEntity u)
        {
            if (u.Kind != UnitKind.Villager || u.Hp <= 0f || u.GarrisonedInId >= 0) return false;
            if (u.PreFleeEnterpriseId > 0)
            {
                int entId = u.PreFleeEnterpriseId;
                u.PreFleeEnterpriseId = -1;
                if (_enterpriseById.TryGetValue(entId, out var ent) &&
                    ent.Status == 2 && ent.AlliedTeam == u.Team && ent.ResourceRemaining > 0.05f &&
                    CountEnterpriseWorkers(ent.Id, u.Id) < NeutralEnterpriseEntity.MaxWorkersPerEnterprise &&
                    _buildingById.TryGetValue(ent.MainBuildingId, out var mainB) && mainB.Hp > 0f)
                {
                    u.HasTargetGatherKind = true;
                    u.TargetGatherKind = ent.YieldKind;
                    u.LastGatherNodeId = mainB.Id;
                    u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = mainB.Id, HasTargetPos = true, TargetPos = new Vec2(mainB.X, mainB.Z) };
                    int slot = GetEnterpriseWorkerSlot(ent, u.Id);
                    if (ent.HasWorkSpots)
                    {
                        Vec2 wp = GetEnterpriseWorkPos(ent, mainB, slot);
                        AssignUnitPath(u, wp.X, wp.Z, false);
                    }
                    else
                    {
                        AssignApproachPath(u, mainB.X, mainB.Z, mainB.Radius + u.Radius + 0.65f, false);
                    }
                    return true;
                }
            }
            if (u.PreFleeGatherNodeId >= 0)
            {
                int nid = u.PreFleeGatherNodeId;
                u.PreFleeGatherNodeId = -1;
                if (_resourceById.TryGetValue(nid, out var rn) && !rn.Depleted && rn.Amount > 0.05f)
                {
                    AssignGatherNode(u, rn);
                    return true;
                }
                if (_buildingById.TryGetValue(nid, out var farm) && farm.Kind == BuildingKind.Farm &&
                    farm.Team == u.Team && farm.Hp > 0f && farm.IsConstructed && farm.FoodRemaining > 0.05f &&
                    !IsFarmOccupiedByAnother(farm.Id, u.Id))
                {
                    u.HasTargetGatherKind = true;
                    u.TargetGatherKind = ResourceKind.Food;
                    u.LastGatherNodeId = farm.Id;
                    u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = farm.Id, HasTargetPos = true, TargetPos = new Vec2(farm.X, farm.Z) };
                    AssignApproachPath(u, farm.X, farm.Z, 1.15f, false);
                    return true;
                }
            }
            return false;
        }

        public void UngarrisonAll(int buildingId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b)) return;
            b.TownBellActive = false;
            int total = Math.Max(1, b.GarrisonedUnitIds.Count);
            for (int i = 0; i < b.GarrisonedUnitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(b.GarrisonedUnitIds[i], out var u)) continue;
                float ang = (i / (float)total) * MathF.PI * 2f;
                PlaceUnitOutsideBuilding(u, b, ang);
            }
            b.GarrisonedUnitIds.Clear();
        }

        public bool UngarrisonSingleUnit(int team, int buildingId, int unitId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f) return false;
            if (TeamConstants.IsPlayableTeam(team) && b.Team != team) return false;
            int idx = b.GarrisonedUnitIds.IndexOf(unitId);
            if (idx < 0) return false;
            b.GarrisonedUnitIds.RemoveAt(idx);
            if (b.GarrisonedUnitIds.Count == 0) b.TownBellActive = false;
            if (_unitById.TryGetValue(unitId, out var u))
            {
                float ang = b.HasRallyPoint
                    ? MathF.Atan2(b.RallyPoint.Z - b.Z, b.RallyPoint.X - b.X)
                    : (b.Rotation + MathF.PI * 0.5f);
                PlaceUnitOutsideBuilding(u, b, ang);
                if (u.Kind == UnitKind.Villager)
                    u.ManualOrderGraceTimer = 1.5f;
            }
            return true;
        }

        public bool ToggleTownBell(int team, int buildingId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f || !b.IsConstructed) return false;
            if (b.Kind != BuildingKind.TownCenter) return false;
            if (TeamConstants.IsPlayableTeam(team) && b.Team != team) return false;

            if (b.TownBellActive || b.GarrisonedUnitIds.Count > 0)
            {
                // Release everyone and resume previous work
                b.TownBellActive = false;
                int total = Math.Max(1, b.GarrisonedUnitIds.Count);
                for (int i = 0; i < b.GarrisonedUnitIds.Count; i++)
                {
                    if (!_unitById.TryGetValue(b.GarrisonedUnitIds[i], out var u)) continue;
                    float ang = (i / (float)total) * MathF.PI * 2f;
                    PlaceUnitOutsideBuilding(u, b, ang);
                    if (u.Kind == UnitKind.Villager)
                    {
                        u.ManualOrderGraceTimer = 1.5f;
                        ResumeVillagerPreFleeWork(u);
                    }
                }
                b.GarrisonedUnitIds.Clear();

                // Cancel villagers still running toward this TC for the bell & restore their work
                for (int i = 0; i < Units.Count; i++)
                {
                    var u = Units[i];
                    if (u.Team != b.Team || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    if (u.Order.Kind == OrderKind.Garrison && u.Order.TargetId == b.Id)
                    {
                        u.Order = new UnitOrder { Kind = OrderKind.Idle };
                        u.Waypoints.Clear();
                        if (u.Kind == UnitKind.Villager)
                            ResumeVillagerPreFleeWork(u);
                    }
                }

                EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 2.0f, b.Z, b.Id,
                    "Отбой тревоги! Крестьяне возвращаются к работе.");
                return false;
            }
            else
            {
                // Sound the Town Bell — summon nearest friendly villagers within 48m up to GarrisonCap
                b.TownBellActive = true;
                var bStats = GameData.GetBuilding(b.Kind);
                int freeSlots = Math.Max(0, bStats.GarrisonCap - b.GarrisonedUnitIds.Count);
                var candidates = new List<(UnitEntity u, float d2)>(24);
                for (int i = 0; i < Units.Count; i++)
                {
                    var u = Units[i];
                    if (u.Team != b.Team || u.Kind != UnitKind.Villager || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                    float dx = u.X - b.X, dz = u.Z - b.Z;
                    float d2 = dx * dx + dz * dz;
                    if (d2 <= 48f * 48f)
                        candidates.Add((u, d2));
                }
                candidates.Sort((a, c) => a.d2.CompareTo(c.d2));

                int called = 0;
                for (int i = 0; i < candidates.Count && called < freeSlots; i++)
                {
                    var u = candidates[i].u;
                    SaveVillagerPreFleeWork(u);
                    u.QueuedOrders.Clear();
                    u.ManualOrderGraceTimer = 2.5f;
                    u.FleeTimer = 0f;
                    u.Order = new UnitOrder { Kind = OrderKind.Garrison, TargetId = b.Id, HasTargetPos = true, TargetPos = new Vec2(b.X, b.Z) };
                    AssignApproachPath(u, b.X, b.Z, b.Radius + u.Radius + 0.45f, true);
                    called++;
                }

                EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 2.0f, b.Z, b.Id,
                    "Колокол тревоги! Крестьяне укрываются в Главной усадьбе.");
                return true;
            }
        }

        public void SetStance(IReadOnlyList<int> unitIds, Stance stance)
        {
            for (int i = 0; i < unitIds.Count; i++)
                if (_unitById.TryGetValue(unitIds[i], out var u)) u.Stance = stance;
        }

        public void SetFormation(IReadOnlyList<int> unitIds, FormationKind form)
        {
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (_unitById.TryGetValue(unitIds[i], out var u))
                {
                    u.Formation = form;
                    u.HasCustomFormation = false;
                    u.FormationMoveSpeedCap = 0f;
                }
            }
        }

        public void IssueStop(IReadOnlyList<int> unitIds)
        {
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                CancelPendingAttack(u);
                u.QueuedOrders.Clear();
                u.Waypoints.Clear();
                u.Vx = 0f;
                u.Vz = 0f;
                u.IsAutoAcquireOrder = false;
                u.GatherTool = VillagerTool.None;
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                u.DevourTargetUnitId = -1;
                u.GuardPos = new Vec2(u.X, u.Z);
                u.HasGuardPos = true;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
                if (u.Kind == UnitKind.Villager)
                {
                    u.ManualOrderGraceTimer = 2.2f;
                    u.FleeTimer = 0f;
                    u.PreFleeGatherNodeId = -1;
                    u.PreFleeEnterpriseId = -1;
                }
                if (!IsUnitFlying(u)) u.AnimState = UnitAnimState.Idle;
            }
        }

        public void IssuePatrol(IReadOnlyList<int> unitIds, float x, float z)
        {
            float gx = Math.Clamp(x, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float gz = Math.Clamp(z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                u.QueuedOrders.Clear();
                u.IsAutoAcquireOrder = false;
                u.GatherTool = VillagerTool.None;
                u.HasFinalFacing = false;
                u.FormationMoveSpeedCap = 0f;
                u.DevourTargetUnitId = -1;
                var startPos = new Vec2(u.X, u.Z);
                var endPos = new Vec2(gx, gz);
                u.GuardPos = endPos;
                u.HasGuardPos = true;
                u.Order = new UnitOrder
                {
                    Kind = OrderKind.Patrol,
                    HasTargetPos = true,
                    TargetPos = endPos,
                    TargetId = -1,
                    HasPatrol = true,
                    PatrolStart = startPos,
                    PatrolEnd = endPos,
                    PatrolForward = true,
                };
                AssignUnitPath(u, gx, gz, true);
            }
        }

        public bool SetBuildingRallyPoint(int team, int buildingId, float x, float z, int targetKind = 0, int targetId = -1)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Team != team || b.Hp <= 0f)
                return false;
            float gx = Math.Clamp(x, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
            float gz = Math.Clamp(z, -MapData.MapHalf + 3f, MapData.MapHalf - 3f);
            var tk = (targetKind >= 0 && targetKind <= (int)RallyTargetKind.Unit)
                ? (RallyTargetKind)targetKind
                : RallyTargetKind.Ground;

            if (tk == RallyTargetKind.Resource && _resourceById.TryGetValue(targetId, out var rNode) && !rNode.Depleted)
            {
                gx = rNode.X; gz = rNode.Z;
            }
            else if (tk == RallyTargetKind.Building && _buildingById.TryGetValue(targetId, out var tBldg) && tBldg.Hp > 0f)
            {
                gx = tBldg.X; gz = tBldg.Z;
            }
            else if (tk == RallyTargetKind.Animal && _animalById.TryGetValue(targetId, out var tAnim) && (!tAnim.Dead || tAnim.CarcassNodeId >= 0))
            {
                gx = tAnim.X; gz = tAnim.Z;
            }
            else if (tk == RallyTargetKind.Unit && _unitById.TryGetValue(targetId, out var tUnit) && tUnit.Hp > 0f)
            {
                gx = tUnit.X; gz = tUnit.Z;
            }
            else if (tk != RallyTargetKind.Ground && targetId < 0)
            {
                tk = RallyTargetKind.Ground;
            }

            b.HasRallyPoint = true;
            b.RallyPoint = new Vec2(gx, gz);
            b.RallyTargetKind = tk;
            b.RallyTargetId = tk == RallyTargetKind.Ground ? -1 : targetId;
            return true;
        }

        public bool DemolishBuilding(int team, int buildingId)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return false;
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Team != team || b.Hp <= 0f)
                return false;

            var player = Players[team];

            // 1. Refund 50% of the building's base cost
            var baseCost = GameData.GetBuilding(b.Kind).Cost;
            var refund = new Resources(
                MathF.Round(baseCost.Wood * 0.5f),
                MathF.Round(baseCost.Food * 0.5f),
                MathF.Round(baseCost.Gold * 0.5f),
                MathF.Round(baseCost.Stone * 0.5f));
            player.Resources.AddAll(refund);

            // 2. Refund 100% of any queued items in this building
            for (int q = 0; q < b.Queue.Count; q++)
            {
                var qItem = b.Queue[q];
                if (qItem.Kind == ProductionKind.Unit)
                {
                    player.Resources.AddAll(ComputeEffectiveUnitCost(team, (UnitKind)qItem.ItemId));
                }
                else if (qItem.Kind == ProductionKind.Tech)
                {
                    var tid = (TechId)qItem.ItemId;
                    player.Resources.AddAll(GameData.GetTech(tid).Cost);
                    player.TechsInProgress.Remove(tid);
                }
                else if (qItem.Kind == ProductionKind.Age)
                {
                    var aid = (AgeTechId)qItem.ItemId;
                    player.Resources.AddAll(GameData.AgeTechs[(int)aid].Cost);
                    player.AgeUpInProgress = 0;
                }
            }
            b.Queue.Clear();

            // 3. Eject any garrisoned units safely onto walkable ground
            if (b.GarrisonedUnitIds.Count > 0)
                UngarrisonAll(b.Id);

            // 4. Destroy & remove building cleanly, freeing NavGrid footprint immediately
            float bx = b.X, by = b.Y, bz = b.Z;
            int bid = b.Id;
            b.Hp = 0f;
            _buildingById.Remove(bid);
            Buildings.Remove(b);
            Nav.RebuildObstacles(Buildings, Resources);
            _navDirty = false;
            RecomputePopulation(team);

            EmitEvent(SimEventType.BuildingDestroyed, team, bx, by, bz, bid, "demolish");
            EmitEvent(SimEventType.ToastNotice, team, bx, by + 1.4f, bz, bid,
                "Постройка снесена — возвращено 50% ресурсов");
            return true;
        }

        public bool ToggleGateLock(int team, int buildingId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Team != team || b.Kind != BuildingKind.Gate || b.Hp <= 0f)
                return false;
            b.GateLocked = !b.GateLocked;
            if (b.GateLocked) b.GateOpenProgress = 0f;
            _navDirty = true;
            return true;
        }

        private Resources ComputeEffectiveUnitCost(int team, UnitKind unitKind)
        {
            var uStats = GameData.GetUnit(unitKind);
            var cost = uStats.Cost;
            var mods = GameData.GetCiv(Players[team].Civ).Modifiers;
            if (unitKind == UnitKind.Ashigaru)
                cost = new Resources(
                    MathF.Round(cost.Wood * mods.AshigaruCostMultiplier),
                    MathF.Round(cost.Food * mods.AshigaruCostMultiplier),
                    MathF.Round(cost.Gold * mods.AshigaruCostMultiplier),
                    MathF.Round(cost.Stone * mods.AshigaruCostMultiplier));
            if (unitKind == UnitKind.Shinobi || unitKind == UnitKind.IgaJonin)
                cost.Gold = MathF.Round(cost.Gold * mods.ShinobiCostMultiplier);
            return cost;
        }

        public bool QueueUnit(int buildingId, UnitKind unitKind)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f || !b.IsConstructed || b.Queue.Count >= 5)
                return false;
            var player = Players[b.Team];
            var uStats = GameData.GetUnit(unitKind);
            var bStats = GameData.GetBuilding(b.Kind);

            bool isTrainingSandbox = Config.Mode == GameMode.Training && b.Team == 0;
            bool isHuman = _humanTeams.Contains(b.Team);

            bool trainable = false;
            for (int i = 0; i < bStats.TrainableUnits.Length; i++)
                if (bStats.TrainableUnits[i] == unitKind) { trainable = true; break; }
            if (!trainable) return false;
            if (!isTrainingSandbox && uStats.CivOnly.HasValue && uStats.CivOnly.Value != player.Civ) return false;
            if (!isTrainingSandbox && player.Age < uStats.AgeReq) return false;

            if (!IsCountedDemonUnit(unitKind) && uStats.PopCost > 0 && player.Population + uStats.PopCost > player.PopCap)
            {
                if (isHuman)
                {
                    EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        $"Недостаточно места для населения ({player.Population}/{player.PopCap})! Постройте Дом (Минка).");
                }
                return false;
            }

            if (!isTrainingSandbox && HasDemonBarracks(b.Team) && (unitKind == UnitKind.Sohei || unitKind == UnitKind.UesugiYamabushi ||
                unitKind == UnitKind.HeroDzumamoto || unitKind == UnitKind.HeroShiro))
                return false;

            if (uStats.IsAltarHero && CountActiveOrQueuedAltarHeroes(b.Team) >= MaxAltarHeroesPerClan)
            {
                if (isHuman)
                {
                    EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        $"Достигнут лимит героев клана ({MaxAltarHeroesPerClan}/{MaxAltarHeroesPerClan})! Клан может иметь до {MaxAltarHeroesPerClan} разных героев.");
                }
                return false;
            }
            if (uStats.IsAltarHero && CountUnitsOfKind(b.Team, unitKind, true) >= 1)
            {
                if (isHuman)
                {
                    EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        $"Герой «{uStats.Name}» уже призван! Второй герой клана должен быть другим.");
                }
                return false;
            }
            int effectiveMaxCount = uStats.MaxCount;
            if (effectiveMaxCount > 0 && uStats.HasClass(ArmorClass.Demon) && !uStats.IsAltarHero &&
                (player.Alignment <= -500f || player.OniGrantedTiers.Contains(500)))
                effectiveMaxCount += 2;
            if (!isTrainingSandbox && effectiveMaxCount > 0 && CountUnitsOfKind(b.Team, unitKind, true) >= effectiveMaxCount) return false;
            if (IsCountedDemonUnit(unitKind) && !isTrainingSandbox && player.DemonCount + 1 > GetDemonCap(b.Team))
            {
                if (isHuman)
                {
                    EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        $"Достигнут лимит демонов ({player.DemonCount}/{GetDemonCap(b.Team)})!");
                }
                return false;
            }

            var cost = ComputeEffectiveUnitCost(b.Team, unitKind);
            if (!player.Resources.CanAfford(cost))
            {
                if (isHuman)
                {
                    EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                        $"Недостаточно ресурсов для найма ({uStats.Name})!");
                }
                return false;
            }
            player.Resources.Deduct(cost);

            float trainSpeed = 1f;
            if (player.Civ == CivId.Oda && (unitKind == UnitKind.Ashigaru || b.Kind == BuildingKind.Dojo)) trainSpeed *= 1.15f;
            foreach (var tid in player.ResearchedTechs) trainSpeed *= GameData.GetTech(tid).Effects.TrainSpeedMultiplier;

            b.Queue.Add(new ProductionQueueItem
            {
                Kind = ProductionKind.Unit,
                ItemId = (int)unitKind,
                Progress = 0f,
                TotalTime = MathF.Max(1f, uStats.TrainTime / trainSpeed),
            });
            RecomputePopulation(b.Team);
            if (isHuman && !IsCountedDemonUnit(unitKind) && uStats.PopCost > 0 &&
                player.Population >= player.PopCap && player.PopCap < player.MaxPopCap)
            {
                EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                    $"Лимит населения заполнен ({player.Population}/{player.PopCap})! Постройте Дом (Минка).");
            }
            return true;
        }

        public bool QueueTech(int buildingId, TechId techId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f || !b.IsConstructed || b.Queue.Count >= 5)
                return false;
            var player = Players[b.Team];
            if (player.ResearchedTechs.Contains(techId) || player.TechsInProgress.Contains(techId)) return false;
            var def = GameData.GetTech(techId);
            bool isTrainingSandbox = Config.Mode == GameMode.Training && b.Team == 0;
            if (def.ResearchedAt != b.Kind || (!isTrainingSandbox && player.Age < def.AgeReq)) return false;
            if (!isTrainingSandbox && def.Prereq.HasValue && !player.ResearchedTechs.Contains(def.Prereq.Value)) return false;
            if (!player.Resources.CanAfford(def.Cost)) return false;

            player.Resources.Deduct(def.Cost);
            player.TechsInProgress.Add(techId);
            float spd = (player.Civ == CivId.Oda && (b.Kind == BuildingKind.Forge || b.Kind == BuildingKind.Dojo)) ? 1.15f : 1f;
            b.Queue.Add(new ProductionQueueItem
            {
                Kind = ProductionKind.Tech,
                ItemId = (int)techId,
                Progress = 0f,
                TotalTime = MathF.Max(1f, def.ResearchTime / spd),
            });
            return true;
        }

        public bool QueueAgeUp(int buildingId, AgeTechId ageTechId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f || !b.IsConstructed || b.Kind != BuildingKind.TownCenter || b.Queue.Count >= 5)
                return false;
            var player = Players[b.Team];
            var def = GameData.AgeTechs[(int)ageTechId];
            if (player.Age != def.ReqAge || player.AgeUpInProgress != 0) return false;
            if (player.Population < def.MinPopulation && Config.Mode != GameMode.Training) return false;
            if (!player.Resources.CanAfford(def.Cost)) return false;

            player.Resources.Deduct(def.Cost);
            player.AgeUpInProgress = def.TargetAge;
            b.Queue.Add(new ProductionQueueItem
            {
                Kind = ProductionKind.Age,
                ItemId = (int)ageTechId,
                Progress = 0f,
                TotalTime = Config.Mode == GameMode.Tutorial
                    ? MathF.Min(16f, def.ResearchTime * 0.32f)
                    : def.ResearchTime,
            });
            return true;
        }

        public static float ComputePlayerMarketFee(PlayerState player)
        {
            if (player.Age >= 4) return 0f;
            float reduction = 0f;
            foreach (var tid in player.ResearchedTechs)
                reduction += GameData.GetTech(tid).Effects.MarketCommissionReduction;
            return Math.Clamp(BaseMarketCommission - reduction, 0f, BaseMarketCommission);
        }

        public static (float basePrice, int buyGold, int sellGold, float feePct) ComputeMarketQuote(float basePrice, float fee)
        {
            float bp = Math.Clamp(basePrice, MarketBasePriceMin, MarketBasePriceMax);
            float f = Math.Clamp(fee, 0f, BaseMarketCommission);
            int buyGold = Math.Max(10, (int)MathF.Round(bp * (1f + f)));
            int sellGold = Math.Max(10, (int)MathF.Round(bp * (1f - f)));
            float feePct = MathF.Round(f * 1000f) * 0.1f;
            return (bp, buyGold, sellGold, feePct);
        }

        public (float basePrice, int buyGold, int sellGold, float feePct) GetMarketQuote(int team, ResourceKind kind)
        {
            float bp = kind == ResourceKind.Gold ? MarketBasePriceInitial : MarketBasePrices[(int)kind];
            float fee = TeamConstants.IsPlayableTeam(team) ? ComputePlayerMarketFee(Players[team]) : BaseMarketCommission;
            return ComputeMarketQuote(bp, fee);
        }

        public static (float basePrice, int buyGold, int sellGold, float feePct) GetMarketQuote(RenderSnapshot snap, int team, ResourceKind kind)
        {
            float bp = kind switch
            {
                ResourceKind.Wood => snap.MarketWoodPrice,
                ResourceKind.Food => snap.MarketFoodPrice,
                ResourceKind.Stone => snap.MarketStonePrice,
                _ => MarketBasePriceInitial,
            };
            float fee = (team >= 0 && team < snap.Players.Length) ? snap.Players[team].MarketFee : BaseMarketCommission;
            return ComputeMarketQuote(bp, fee);
        }

        private void UpdateMarketEconomy(float dt)
        {
            float step = MarketPriceDriftPerSec * dt;
            int[] kinds = { (int)ResourceKind.Wood, (int)ResourceKind.Food, (int)ResourceKind.Stone };
            for (int i = 0; i < kinds.Length; i++)
            {
                int k = kinds[i];
                float cur = MarketBasePrices[k];
                if (cur > MarketBasePriceInitial)
                    MarketBasePrices[k] = MathF.Max(MarketBasePriceInitial, cur - step);
                else if (cur < MarketBasePriceInitial)
                    MarketBasePrices[k] = MathF.Min(MarketBasePriceInitial, cur + step);
            }
        }

        public bool MarketTrade(int team, bool buy, ResourceKind kind)
        {
            if (kind == ResourceKind.Gold || !TeamConstants.IsPlayableTeam(team)) return false;
            var player = Players[team];
            bool hasMarket = false;
            for (int i = 0; i < Buildings.Count; i++)
                if (Buildings[i].Team == team && Buildings[i].Kind == BuildingKind.Market && Buildings[i].IsConstructed && Buildings[i].Hp > 0f)
                { hasMarket = true; break; }
            if (!hasMarket) return false;

            var quote = GetMarketQuote(team, kind);
            int idx = (int)kind;

            if (buy)
            {
                if (player.Resources.Gold < quote.buyGold) return false;
                player.Resources.Gold -= quote.buyGold;
                player.Resources.Add(kind, 100f);
                MarketBasePrices[idx] = Math.Clamp(MarketBasePrices[idx] + MarketBuyPriceStep, MarketBasePriceMin, MarketBasePriceMax);
                return true;
            }
            else
            {
                if (player.Resources.Get(kind) < 100f) return false;
                player.Resources.Add(kind, -100f);
                player.Resources.Gold += quote.sellGold;
                MarketBasePrices[idx] = Math.Clamp(MarketBasePrices[idx] - MarketSellPriceStep, MarketBasePriceMin, MarketBasePriceMax);
                return true;
            }
        }

        public bool HasConstructedMarket(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return false;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team == team && b.Kind == BuildingKind.Market && b.IsConstructed && b.Hp > 0f)
                    return true;
            }
            return false;
        }

        public bool SendMarketTribute(int fromTeam, int toTeam, ResourceKind kind, float amount, out string errorReason)
        {
            errorReason = "";
            if (!TeamConstants.IsPlayableTeam(fromTeam) || !TeamConstants.IsPlayableTeam(toTeam) || fromTeam == toTeam)
            {
                errorReason = "Неверный получатель дани.";
                return false;
            }
            var sender = Players[fromTeam];
            var recipient = Players[toTeam];
            if (sender.Defeated || recipient.Defeated)
            {
                errorReason = "Клан уже потерпел поражение.";
                return false;
            }
            if (!AreTeamsAllied(fromTeam, toTeam))
            {
                errorReason = "Передавать ресурсы можно только союзнику!";
                return false;
            }
            if (!HasConstructedMarket(fromTeam))
            {
                errorReason = "У вас должен быть построен Рынок Итиба.";
                return false;
            }
            if (!HasConstructedMarket(toTeam))
            {
                errorReason = $"У союзника ({recipient.Name}) должен быть построен свой Рынок Итиба!";
                return false;
            }
            float clampedAmt = MathF.Round(Math.Clamp(amount, 0f, 10000f));
            if (clampedAmt <= 0f)
            {
                errorReason = "Некорректное количество ресурса.";
                return false;
            }
            if (sender.Resources.Get(kind) < clampedAmt)
            {
                errorReason = "Недостаточно ресурсов для отправки.";
                return false;
            }

            sender.Resources.Add(kind, -clampedAmt);
            recipient.Resources.Add(kind, clampedAmt);
            string resRu = kind switch
            {
                ResourceKind.Wood => "дерева",
                ResourceKind.Food => "риса",
                ResourceKind.Gold => "золота",
                ResourceKind.Stone => "камня",
                _ => "ресурсов",
            };
            EmitEvent(SimEventType.ToastNotice, fromTeam, 0f, 0f, 0f, toTeam,
                $"Отправлено {(int)clampedAmt} {resRu} союзнику {recipient.Name}.");
            EmitEvent(SimEventType.ToastNotice, toTeam, 0f, 0f, 0f, fromTeam,
                $"Союзник {sender.Name} прислал +{(int)clampedAmt} {resRu} через Рынок!");
            return true;
        }

        public byte GetAlliedMask(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return 0;
            byte mask = 0;
            for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
                if (_alliedMatrix[team, t]) mask |= (byte)(1 << t);
            return mask;
        }

        public byte GetPendingProposalFromMask(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return 0;
            byte mask = 0;
            for (int from = 0; from < TeamConstants.MaxPlayableTeams; from++)
                if (_pendingProposalMatrix[from, team]) mask |= (byte)(1 << from);
            return mask;
        }

        private byte[] ComputeAlliedMasks()
        {
            for (int t = 0; t < TeamConstants.MaxPlayableTeams; t++)
                _alliedMasksScratch[t] = GetAlliedMask(t);
            return _alliedMasksScratch;
        }

        public bool ProposeDiplomacy(int fromTeam, int toTeam)
        {
            if (!Config.DiplomacyMode || !TeamConstants.IsPlayableTeam(fromTeam) || !TeamConstants.IsPlayableTeam(toTeam) || fromTeam == toTeam)
                return false;
            if (Players[fromTeam].Defeated || Players[toTeam].Defeated || AreTeamsAllied(fromTeam, toTeam))
                return false;

            if (_pendingProposalMatrix[toTeam, fromTeam])
            {
                FormDiplomacyAlliance(fromTeam, toTeam);
                return true;
            }

            _pendingProposalMatrix[fromTeam, toTeam] = true;
            EmitEvent(SimEventType.DiplomacyProposalReceived, toTeam, 0f, 0f, 0f, fromTeam,
                $"{fromTeam}:{Players[fromTeam].Name}");

            if (!_humanTeams.Contains(toTeam))
            {
                bool hasGrudge = _aiBetrayedGrudge[toTeam, fromTeam] > 0f;
                bool wouldLeaveNoEnemy = true;
                int aliveCount = 0;
                for (int i = 0; i < _activeTeams.Length; i++)
                {
                    int a = _activeTeams[i];
                    if (!Players[a].Defeated) aliveCount++;
                }
                if (aliveCount > 2)
                {
                    for (int i = 0; i < _activeTeams.Length && wouldLeaveNoEnemy; i++)
                    {
                        int a = _activeTeams[i];
                        if (Players[a].Defeated) continue;
                        for (int j = i + 1; j < _activeTeams.Length; j++)
                        {
                            int b = _activeTeams[j];
                            if (Players[b].Defeated) continue;
                            bool alliedAfter = AreTeamsAllied(a, b) || (a == fromTeam && b == toTeam) || (a == toTeam && b == fromTeam);
                            if (!alliedAfter) { wouldLeaveNoEnemy = false; break; }
                        }
                    }
                }
                else
                {
                    wouldLeaveNoEnemy = false;
                }

                if (hasGrudge || wouldLeaveNoEnemy)
                {
                    _pendingProposalMatrix[fromTeam, toTeam] = false;
                    EmitEvent(SimEventType.ToastNotice, fromTeam, 0f, 0f, 0f, toTeam,
                        hasGrudge
                            ? $"{Players[toTeam].Name} помнит ваше предательство и отверг союз!"
                            : $"{Players[toTeam].Name} отказался от союза: битве нужны соперники.");
                    return true;
                }

                FormDiplomacyAlliance(fromTeam, toTeam);
            }
            return true;
        }

        public bool RespondDiplomacy(int team, int proposerTeam, bool accept)
        {
            if (!Config.DiplomacyMode || !TeamConstants.IsPlayableTeam(team) || !TeamConstants.IsPlayableTeam(proposerTeam) || team == proposerTeam)
                return false;
            if (!_pendingProposalMatrix[proposerTeam, team]) return false;
            _pendingProposalMatrix[proposerTeam, team] = false;
            if (Players[team].Defeated || Players[proposerTeam].Defeated) return false;

            if (accept)
                FormDiplomacyAlliance(proposerTeam, team);
            else
                EmitEvent(SimEventType.ToastNotice, proposerTeam, 0f, 0f, 0f, team,
                    $"{Players[team].Name} отклонил предложение о союзе.");
            return true;
        }

        private void FormDiplomacyAlliance(int a, int b)
        {
            _alliedMatrix[a, b] = true;
            _alliedMatrix[b, a] = true;
            _pendingProposalMatrix[a, b] = false;
            _pendingProposalMatrix[b, a] = false;
            CancelUnitsFightingBetween(a, b);
            Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());
            string detail = $"{a}:{b}:{Players[a].Name}:{Players[b].Name}";
            EmitEvent(SimEventType.DiplomacyAllianceFormed, a, 0f, 0f, 0f, b, detail);
            EmitEvent(SimEventType.DiplomacyAllianceFormed, b, 0f, 0f, 0f, a, detail);
        }

        public bool BreakDiplomacy(int breakerTeam, int partnerTeam)
        {
            if (!Config.DiplomacyMode || !TeamConstants.IsPlayableTeam(breakerTeam) || !TeamConstants.IsPlayableTeam(partnerTeam) || breakerTeam == partnerTeam)
                return false;
            if (!AreTeamsAllied(breakerTeam, partnerTeam)) return false;

            _alliedMatrix[breakerTeam, partnerTeam] = false;
            _alliedMatrix[partnerTeam, breakerTeam] = false;
            _pendingProposalMatrix[breakerTeam, partnerTeam] = false;
            _pendingProposalMatrix[partnerTeam, breakerTeam] = false;
            _aiBetrayedGrudge[partnerTeam, breakerTeam] = 90f;

            Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());
            string detail = $"{breakerTeam}:{partnerTeam}:{Players[breakerTeam].Name}:{Players[partnerTeam].Name}";
            EmitEvent(SimEventType.DiplomacyAllianceBroken, breakerTeam, 0f, 0f, 0f, partnerTeam, detail);
            EmitEvent(SimEventType.DiplomacyAllianceBroken, partnerTeam, 0f, 0f, 0f, breakerTeam, detail);
            return true;
        }

        public void CancelManualPartnerAttackOrders(int team, int partnerTeam)
        {
            if (!TeamConstants.IsPlayableTeam(team) || !TeamConstants.IsPlayableTeam(partnerTeam)) return;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f) continue;
                bool hittingPartner = false;
                if (u.Order.Kind == OrderKind.AttackUnit && _unitById.TryGetValue(u.Order.TargetId, out var tu) && tu.Team == partnerTeam)
                    hittingPartner = true;
                else if (u.Order.Kind == OrderKind.AttackBuilding && _buildingById.TryGetValue(u.Order.TargetId, out var tb) && tb.Team == partnerTeam)
                    hittingPartner = true;
                if (hittingPartner)
                {
                    CancelPendingAttack(u);
                    u.IsAutoAcquireOrder = false;
                    u.Order = new UnitOrder { Kind = OrderKind.Idle };
                    u.Waypoints.Clear();
                }
            }
        }

        private void CancelUnitsFightingBetween(int a, int b)
        {
            CancelManualPartnerAttackOrders(a, b);
            CancelManualPartnerAttackOrders(b, a);
        }

        // =========================================================================
        // PLAYERS, BUILDINGS & RESOURCES UPDATE
        // =========================================================================

        private void UpdatePlayersAndPassiveIncome(float dt)
        {
            UpdateMarketEconomy(dt);

            for (int i = 0; i < _activeTeams.Length; i++)
            {
                int t = _activeTeams[i];
                var p = Players[t];
                if (p.Defeated) continue;

                for (int c = 0; c < p.BrushCooldowns.Length; c++)
                    if (p.BrushCooldowns[c] > 0f) p.BrushCooldowns[c] = MathF.Max(0f, p.BrushCooldowns[c] - dt);
                if (p.SunmoGiftCooldown > 0f) p.SunmoGiftCooldown = MathF.Max(0f, p.SunmoGiftCooldown - dt);
                if (p.AltarPrayerCooldown > 0f) p.AltarPrayerCooldown = MathF.Max(0f, p.AltarPrayerCooldown - dt);
                if (p.TownGuardCooldown > 0f) p.TownGuardCooldown = MathF.Max(0f, p.TownGuardCooldown - dt);
                if (p.CommanderCooldown > 0f) p.CommanderCooldown = MathF.Max(0f, p.CommanderCooldown - dt);

                float spiritMult = GameData.GetCiv(p.Civ).Modifiers.SpiritGenMultiplier;
                float marketGoldPerSec = 0f;
                foreach (var tid in p.ResearchedTechs)
                {
                    var ef = GameData.GetTech(tid).Effects;
                    spiritMult *= ef.SpiritGenMultiplier;
                    marketGoldPerSec += ef.MarketGoldPerSec;
                }
                if (p.Alignment >= 200f) spiritMult *= 1.30f;

                float spiritRate = BaseSpiritRegen;
                int marketCount = 0;
                for (int bi = 0; bi < Buildings.Count; bi++)
                {
                    var b = Buildings[bi];
                    if (b.Team != t || b.Hp <= 0f || !b.IsConstructed) continue;
                    spiritRate += GameData.GetBuilding(b.Kind).SpiritRate;
                    if (b.Kind == BuildingKind.Market) marketCount++;
                }
                for (int ui = 0; ui < Units.Count; ui++)
                {
                    var u = Units[ui];
                    if (u.Team == t && u.Hp > 0f && (u.Kind == UnitKind.Sohei || u.Kind == UnitKind.UesugiYamabushi))
                        spiritRate += SoheiSpiritRate;
                }
                p.Spirit = MathF.Min(p.MaxSpirit, p.Spirit + spiritRate * spiritMult * dt);
                if (marketGoldPerSec > 0f && marketCount > 0)
                    p.Resources.Gold += marketGoldPerSec * marketCount * dt;
            }
        }

        private void UpdateBuildings(float dt)
        {
            for (int i = Buildings.Count - 1; i >= 0; i--)
            {
                var b = Buildings[i];
                if (b.Hp <= 0f)
                {
                    _buildingById.Remove(b.Id);
                    Buildings.RemoveAt(i);
                    _navDirty = true;
                    continue;
                }

                // Demon Barracks Dark Covenant burns down Shrines
                if (b.DemonBurning)
                {
                    b.Hp -= 115f * dt;
                    if (b.Hp <= 0f)
                    {
                        b.Hp = 0f;
                        EmitEvent(SimEventType.BuildingDestroyed, b.Team, b.X, b.Y, b.Z, b.Id);
                        RecomputePopulation(b.Team);
                        continue;
                    }
                }

                if (!b.IsConstructed) continue;
                var bStats = GameData.GetBuilding(b.Kind);

                // Gate auto-open for nearby allies
                if (b.Kind == BuildingKind.Gate)
                {
                    bool allyNear = false;
                    if (!b.GateLocked)
                    {
                        _spatial.QueryRadius(b.X, b.Z, 4.2f, Units, _spatialScratch);
                        int unitCount = Units.Count;
                        for (int k = 0; k < _spatialScratch.Count; k++)
                        {
                            int idx = _spatialScratch[k];
                            if ((uint)idx >= (uint)unitCount) continue;
                            var u = Units[idx];
                            if (u.Hp > 0f && AreTeamsAllied(u.Team, b.Team)) { allyNear = true; break; }
                        }
                    }
                    float targetOpen = (!b.GateLocked && allyNear) ? 1f : 0f;
                    b.GateOpenProgress += Math.Clamp(targetOpen - b.GateOpenProgress, -dt * 3.5f, dt * 3.5f);
                }

                // Shrine & Hero Altar healing aura
                if (bStats.HealRadius > 0f && bStats.HealRate > 0f && IsValidTeam(b.Team))
                {
                    float healMult = 1f;
                    foreach (var tid in Players[b.Team].ResearchedTechs)
                        healMult *= GameData.GetTech(tid).Effects.ShrineHealMultiplier;
                    _spatial.QueryRadius(b.X, b.Z, bStats.HealRadius, Units, _spatialScratch);
                    int unitCount = Units.Count;
                    for (int k = 0; k < _spatialScratch.Count; k++)
                    {
                        int idx = _spatialScratch[k];
                        if ((uint)idx >= (uint)unitCount) continue;
                        var u = Units[idx];
                        if (u.Hp > 0f && u.Hp < u.MaxHp && AreTeamsAllied(u.Team, b.Team))
                            u.Hp = MathF.Min(u.MaxHp, u.Hp + bStats.HealRate * healMult * dt);
                    }
                }

                // Production queue
                if (b.Queue.Count > 0)
                {
                    var item = b.Queue[0];
                    item.Progress += dt;
                    if (item.Progress >= item.TotalTime)
                    {
                        bool popStalled = false;
                        if (item.Kind == ProductionKind.Unit && TeamConstants.IsPlayableTeam(b.Team))
                        {
                            var uk = (UnitKind)item.ItemId;
                            var uStats = GameData.GetUnit(uk);
                            var pl = Players[b.Team];
                            bool isSandbox = Config.Mode == GameMode.Training && b.Team == 0;
                            if (!isSandbox && !IsCountedDemonUnit(uk) && uStats.PopCost > 0 && pl.Population > pl.PopCap)
                            {
                                popStalled = true;
                                item.Progress = item.TotalTime;
                                b.Queue[0] = item;
                                if (_humanTeams.Contains(b.Team) && ElapsedSeconds - _lastPopCapWarnTime[b.Team] >= 8f)
                                {
                                    _lastPopCapWarnTime[b.Team] = ElapsedSeconds;
                                    EmitEvent(SimEventType.ToastNotice, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id,
                                        "Найм приостановлен: лимит населения исчерпан! Постройте Дом (Минка).");
                                }
                            }
                        }

                        if (!popStalled)
                        {
                            b.Queue.RemoveAt(0);
                            CompleteProductionItem(b, item);
                        }
                    }
                    else
                    {
                        b.Queue[0] = item;
                    }
                }

                if (b.Hp > 0f)
                    b.VisualUpgradeMask = ComputeBuildingVisualUpgradeMask(b.Team, b.Kind);

                // Defensive tower/castle/TC fire
                if (bStats.Attack > 0f && SunmoPeaceTimer <= 0f && IsValidTeam(b.Team))
                {
                    b.AttackCooldown = MathF.Max(0f, b.AttackCooldown - dt);
                    if (b.AttackCooldown <= 0f)
                    {
                        float range = bStats.Range;
                        float minRange = bStats.MinRange;
                        float atk = bStats.Attack;
                        int arrows = bStats.ArrowCount;
                        bool hasCannon = (b.VisualUpgradeMask & 4) != 0 && b.Kind == BuildingKind.WatchTower;
                        foreach (var tid in Players[b.Team].ResearchedTechs)
                        {
                            var ef = GameData.GetTech(tid).Effects;
                            if (ef.RemoveBuildingMinRange) minRange = 0f;
                            atk += ef.RangedAttackBonus;
                            range += ef.RangedRangeBonus;
                            if (b.Kind == BuildingKind.WatchTower) { atk += ef.TowerAttackBonus; range += ef.TowerRangeBonus; arrows += ef.TowerExtraArrows; }
                            if (b.Kind == BuildingKind.Castle) arrows += ef.CastleExtraArrows;
                            if (b.Kind == BuildingKind.TownCenter) arrows += ef.TcExtraArrows;
                        }
                        arrows += Math.Min(4, b.GarrisonedUnitIds.Count / 3);
                        if (hasCannon) range += 2.0f;

                        var target = FindNearestHostileUnit(b.X, b.Z, b.Team, range, minRange, true);
                        if (target != null)
                        {
                            if (hasCannon)
                            {
                                // Final-Level Sengoku Cannon WatchTower: fires explosive splash cannonballs!
                                b.AttackCooldown = MathF.Max(2.2f, bStats.AttackRate * 1.45f);
                                float cannonDmg = MathF.Round(atk * 1.65f + 18f);
                                float dirX = target.X - b.X, dirZ = target.Z - b.Z;
                                float dLen = MathF.Max(0.1f, Hypot(dirX, dirZ));
                                float muzX = b.X + (dirX / dLen) * 1.15f;
                                float muzZ = b.Z + (dirZ / dLen) * 1.15f;
                                SpawnProjectile(ProjectileKind.Boulder, b.Team, cannonDmg, DamageType.Gunpowder,
                                    bonusVsBldg: 20f, splashRadius: 2.75f,
                                    startPos: new Vec3(muzX, b.Y + 4.55f, muzZ),
                                    targetPos: new Vec3(target.X, target.Y + 0.55f, target.Z),
                                    targetId: target.Id, targetType: PendingTargetType.Unit,
                                    speed: 26f, arcHeight: 1.65f, isFlaming: true,
                                    effectBurn: 2.5f, knockback: 2.2f);
                                EmitEvent(SimEventType.OzutsuFired, b.Team, muzX, b.Y + 4.55f, muzZ, b.Id, "tower_cannon");
                            }
                            else
                            {
                                b.AttackCooldown = bStats.AttackRate;
                                for (int a = 0; a < arrows; a++)
                                {
                                    SpawnProjectile(ProjectileKind.Arrow, b.Team, atk, DamageType.Pierce, 0f, 0f,
                                        new Vec3(b.X + (a - arrows * 0.5f) * 0.35f, b.Y + 4.2f, b.Z),
                                        new Vec3(target.X, target.Y + 0.9f, target.Z),
                                        target.Id, PendingTargetType.Unit, 30f, 2.0f, Players[b.Team].Age >= 3);
                                }
                                EmitEvent(SimEventType.ArrowFired, b.Team, b.X, b.Y + 4.0f, b.Z, b.Id);
                            }
                        }
                    }
                }

                // NeutralPeasants village/enterprise light self-defense when provoked ("но не сильно")
                if (b.Team == TeamConstants.NeutralPeasants && b.HostileToTeamsMask != 0 &&
                    b.Kind != BuildingKind.Farm && SunmoPeaceTimer <= 0f)
                {
                    b.SelfDefenseCooldown = MathF.Max(0f, b.SelfDefenseCooldown - dt);
                    if (b.SelfDefenseCooldown <= 0f)
                    {
                        const float selfDefRange = 11.5f;
                        UnitEntity? defTarget = null;
                        float bestD2 = selfDefRange * selfDefRange;
                        _spatial.QueryRadius(b.X, b.Z, selfDefRange, Units, _spatialScratch);
                        int unitCount = Units.Count;
                        for (int k = 0; k < _spatialScratch.Count; k++)
                        {
                            int idx = _spatialScratch[k];
                            if ((uint)idx >= (uint)unitCount) continue;
                            var cand = Units[idx];
                            if (cand.Hp <= 0f || cand.GarrisonedInId >= 0 || cand.StealthTimer > 0f || IsTrojanDisguised(cand)) continue;
                            if (!TeamConstants.IsPlayableTeam(cand.Team)) continue;
                            if ((b.HostileToTeamsMask & (1 << cand.Team)) == 0) continue;
                            float dx = cand.X - b.X, dz = cand.Z - b.Z;
                            float d2 = dx * dx + dz * dz;
                            if (d2 < bestD2)
                            {
                                bestD2 = d2;
                                defTarget = cand;
                            }
                        }
                        if (defTarget != null)
                        {
                            b.SelfDefenseCooldown = 2.4f;
                            SpawnProjectile(ProjectileKind.Arrow, b.Team, 4.0f, DamageType.Pierce, 0f, 0f,
                                new Vec3(b.X, b.Y + 3.2f, b.Z),
                                new Vec3(defTarget.X, defTarget.Y + 0.9f, defTarget.Z),
                                defTarget.Id, PendingTargetType.Unit, 24f, 1.8f, false);
                            EmitEvent(SimEventType.ArrowFired, b.Team, b.X, b.Y + 3.2f, b.Z, b.Id, "village_defense");
                        }
                    }
                }
            }
        }

        private byte ComputeBuildingVisualUpgradeMask(int team, BuildingKind kind)
        {
            if (!IsValidTeam(team)) return 0;
            var player = Players[team];
            byte mask = 0;
            bool hasDurability = false;
            bool hasDamage = false;
            bool hasGunpowder = player.Age >= 4;

            foreach (var tid in player.ResearchedTechs)
            {
                var ef = GameData.GetTech(tid).Effects;
                if (ef.BuildingHpMultiplier > 1.001f || ef.BuildingMeleeArmorBonus > 0f || ef.BuildingPierceArmorBonus > 0f ||
                    (kind == BuildingKind.Wall && (ef.WallHpMultiplier > 1.001f || ef.WallMeleeArmorBonus > 0f)) ||
                    (kind == BuildingKind.WatchTower && ef.TowerHpMultiplier > 1.001f) ||
                    (kind == BuildingKind.House && (ef.HouseHpMultiplier > 1.001f || ef.HouseMeleeArmorBonus > 0f)))
                    hasDurability = true;
                if (ef.RangedAttackBonus > 0f || ef.RemoveBuildingMinRange ||
                    (kind == BuildingKind.WatchTower && (ef.TowerAttackBonus > 0f || ef.TowerExtraArrows > 0)) ||
                    (kind == BuildingKind.Castle && ef.CastleExtraArrows > 0) ||
                    (kind == BuildingKind.TownCenter && ef.TcExtraArrows > 0))
                    hasDamage = true;
                if (tid == TechId.CastleSiegeEngineers || ef.SiegeAttackBonus > 0f)
                    hasGunpowder = true;
            }
            if (player.Age >= 3 && (kind == BuildingKind.Wall || kind == BuildingKind.Gate || kind == BuildingKind.WatchTower || kind == BuildingKind.Castle))
                hasDurability = true;

            if (hasDurability) mask |= 1; // Fortified stone/iron durability plating
            if (hasDamage) mask |= 2;     // Defensive spikes / war braziers / fire embrasures
            if ((kind == BuildingKind.WatchTower || kind == BuildingKind.Castle) && hasGunpowder)
                mask |= 4;                // Final-level Sengoku Cannon Emplacements (splash cannonballs!)
            return mask;
        }

        private void RefreshAllBuildingVisualUpgradeMasks()
        {
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp > 0f)
                    b.VisualUpgradeMask = ComputeBuildingVisualUpgradeMask(b.Team, b.Kind);
            }
        }

        private void CompleteProductionItem(BuildingEntity b, ProductionQueueItem item)
        {
            if (!IsValidTeam(b.Team)) return;
            var player = Players[b.Team];
            if (item.Kind == ProductionKind.Unit)
            {
                var uk = (UnitKind)item.ItemId;
                float uRad = GameData.GetUnit(uk).Radius;
                float baseAng = b.HasRallyPoint
                    ? MathF.Atan2(b.RallyPoint.Z - b.Z, b.RallyPoint.X - b.X)
                    : _rng.NextFloat() * MathF.PI * 2f;
                float baseDist = b.Radius + uRad + 0.85f;
                float sx = Math.Clamp(b.X + MathF.Cos(baseAng) * baseDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                float sz = Math.Clamp(b.Z + MathF.Sin(baseAng) * baseDist, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                bool foundSpawn = false;
                for (int pass = 0; pass < 2 && !foundSpawn; pass++)
                {
                    bool checkUnits = pass == 0;
                    float maxROff = checkUnits ? 3.2f : 2.4f;
                    for (float rOff = 0f; rOff <= maxROff && !foundSpawn; rOff += 0.8f)
                    {
                        float r = baseDist + rOff;
                        for (int s = 0; s < 16; s++)
                        {
                            float a = baseAng + (s == 0 ? 0f : (s % 2 == 1 ? 1f : -1f) * ((s + 1) / 2) * (MathF.PI / 8f));
                            float cx = Math.Clamp(b.X + MathF.Cos(a) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            float cz = Math.Clamp(b.Z + MathF.Sin(a) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                            if (Nav.IsWorldWalkable(cx, cz) &&
                                IsSpotClearOfSolidBuildings(cx, cz, uRad + 0.25f) &&
                                (!checkUnits || IsSpotClearOfUnits(cx, cz, uRad)))
                            {
                                sx = cx;
                                sz = cz;
                                foundSpawn = true;
                                break;
                            }
                        }
                    }
                }
                if (!foundSpawn)
                {
                    var cell = Map.WorldToCell(sx, sz);
                    if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 12))
                    {
                        var w = Map.CellToWorld(wcx, wcz);
                        sx = Math.Clamp(w.X, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        sz = Math.Clamp(w.Z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                    }
                }
                var spawned = SpawnUnitEntity(b.Team, uk, sx, sz, baseAng);
                player.Stats.UnitsTrained++;
                EmitEvent(SimEventType.UnitTrained, b.Team, sx, spawned.Y, sz, spawned.Id, EnumCodec.ToKey(uk));
                if (b.HasRallyPoint)
                    AssignSpawnedUnitRallyOrder(spawned, b);
                RecomputePopulation(b.Team);
            }
            else if (item.Kind == ProductionKind.Tech)
            {
                var tid = (TechId)item.ItemId;
                player.TechsInProgress.Remove(tid);
                player.ResearchedTechs.Add(tid);
                ApplyTechRetroactiveEffects(b.Team, tid);
                EmitEvent(SimEventType.TechResearched, b.Team, b.X, b.Y + 1.5f, b.Z, b.Id, EnumCodec.ToKey(tid));
            }
            else if (item.Kind == ProductionKind.Age)
            {
                var aid = (AgeTechId)item.ItemId;
                var def = GameData.AgeTechs[(int)aid];
                player.Age = def.TargetAge;
                player.AgeUpInProgress = 0;
                // Update building max HP for Tokugawa scaling
                for (int i = 0; i < Buildings.Count; i++)
                {
                    var bb = Buildings[i];
                    if (bb.Team != b.Team || bb.Hp <= 0f) continue;
                    float oldMax = bb.MaxHp;
                    float newMax = ComputeBuildingMaxHp(b.Team, bb.Kind);
                    if (newMax > oldMax) { bb.MaxHp = newMax; bb.Hp += (newMax - oldMax); }
                }
                EmitEvent(SimEventType.AgeUp, b.Team, b.X, b.Y + 2f, b.Z, b.Id, player.Age.ToString());
            }
        }

        private void AssignSpawnedUnitRallyOrder(UnitEntity spawned, BuildingEntity b)
        {
            var uStats = GameData.GetUnit(spawned.Kind);
            spawned.IsAutoAcquireOrder = false;

            if (b.RallyTargetKind == RallyTargetKind.Resource && uStats.CanGather)
            {
                ResourceNode? node = null;
                if (b.RallyTargetId >= 0 && _resourceById.TryGetValue(b.RallyTargetId, out var exactNode) &&
                    !exactNode.Depleted && exactNode.Amount > 0.05f)
                {
                    node = exactNode;
                }
                else
                {
                    // Original rallied tree/mine depleted — pick nearest live resource within 14m of rally point
                    float bestD = 14.0f;
                    for (int i = 0; i < Resources.Count; i++)
                    {
                        var rn = Resources[i];
                        if (rn.Depleted || rn.Amount <= 0.05f) continue;
                        float d = Hypot(rn.X - b.RallyPoint.X, rn.Z - b.RallyPoint.Z);
                        if (d < bestD) { bestD = d; node = rn; }
                    }
                }
                if (node != null)
                {
                    AssignGatherNode(spawned, node);
                    return;
                }
            }
            else if (b.RallyTargetKind == RallyTargetKind.Animal && b.RallyTargetId >= 0 &&
                     _animalById.TryGetValue(b.RallyTargetId, out var anim) && !anim.IsSacred)
            {
                if (!anim.Dead)
                {
                    spawned.HasGuardPos = false;
                    if (spawned.Kind == UnitKind.Villager && anim.Kind == NatureKind.Deer)
                        spawned.GatherTool = VillagerTool.Spear;
                    spawned.Order = new UnitOrder { Kind = OrderKind.AttackAnimal, TargetId = anim.Id, HasTargetPos = true, TargetPos = new Vec2(anim.X, anim.Z) };
                    AssignUnitPath(spawned, anim.X, anim.Z, false);
                    return;
                }
                if (uStats.CanGather && anim.Kind == NatureKind.Deer && anim.CarcassNodeId >= 0 &&
                    _resourceById.TryGetValue(anim.CarcassNodeId, out var cNode) && !cNode.Depleted && cNode.Amount > 0.05f)
                {
                    AssignGatherNode(spawned, cNode);
                    return;
                }
            }
            else if (b.RallyTargetKind == RallyTargetKind.Building && b.RallyTargetId >= 0 &&
                     _buildingById.TryGetValue(b.RallyTargetId, out var tBldg) && tBldg.Hp > 0f)
            {
                if (uStats.CanGather && tBldg.EnterpriseId > 0 && IsAlliedEnterpriseForTeam(tBldg.EnterpriseId, spawned.Team) &&
                    _enterpriseById.TryGetValue(tBldg.EnterpriseId, out var ent) && ent.Status == 2 && ent.ResourceRemaining > 0.05f &&
                    CountEnterpriseWorkers(ent.Id, spawned.Id) < NeutralEnterpriseEntity.MaxWorkersPerEnterprise)
                {
                    spawned.HasTargetGatherKind = true;
                    spawned.TargetGatherKind = ent.YieldKind;
                    spawned.LastGatherNodeId = ent.MainBuildingId;
                    var entMain = _buildingById.TryGetValue(ent.MainBuildingId, out var mb) ? mb : tBldg;
                    spawned.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = entMain.Id, HasTargetPos = true, TargetPos = new Vec2(entMain.X, entMain.Z) };
                    int slot = GetEnterpriseWorkerSlot(ent, spawned.Id);
                    if (ent.HasWorkSpots)
                    {
                        Vec2 wp = GetEnterpriseWorkPos(ent, entMain, slot);
                        AssignUnitPath(spawned, wp.X, wp.Z, false);
                    }
                    else
                    {
                        AssignApproachPath(spawned, entMain.X, entMain.Z, entMain.Radius + spawned.Radius + 0.65f, false);
                    }
                    return;
                }
                if (uStats.CanGather && tBldg.Kind == BuildingKind.Farm && tBldg.Team == spawned.Team &&
                    tBldg.IsConstructed && tBldg.FoodRemaining > 0.05f)
                {
                    BuildingEntity? chosenFarm = !IsFarmOccupiedByAnother(tBldg.Id, spawned.Id)
                        ? tBldg
                        : FindNearestFreeFarm(spawned.Team, tBldg.X, tBldg.Z, 12.0f, tBldg.Id, spawned.Id);
                    if (chosenFarm != null)
                    {
                        spawned.HasTargetGatherKind = true;
                        spawned.TargetGatherKind = ResourceKind.Food;
                        spawned.LastGatherNodeId = chosenFarm.Id;
                        spawned.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = chosenFarm.Id, HasTargetPos = true, TargetPos = new Vec2(chosenFarm.X, chosenFarm.Z) };
                        AssignApproachPath(spawned, chosenFarm.X, chosenFarm.Z, 1.15f, false);
                        return;
                    }
                }
                if (uStats.CanBuild && ((tBldg.Team == spawned.Team && (!tBldg.IsConstructed || tBldg.Hp < tBldg.MaxHp)) ||
                    (tBldg.Team == TeamConstants.NeutralPeasants && tBldg.IsStormDamaged && tBldg.Hp < tBldg.MaxHp)))
                {
                    spawned.Order = new UnitOrder
                    {
                        Kind = tBldg.IsConstructed ? OrderKind.Repair : OrderKind.Build,
                        TargetId = tBldg.Id,
                        HasTargetPos = true,
                        TargetPos = new Vec2(tBldg.X, tBldg.Z),
                    };
                    AssignApproachPath(spawned, tBldg.X, tBldg.Z, tBldg.Radius + spawned.Radius + 0.65f, true);
                    return;
                }
                if (AreTeamsHostile(spawned.Team, tBldg.Team))
                {
                    spawned.HasGuardPos = false;
                    spawned.Order = new UnitOrder { Kind = OrderKind.AttackBuilding, TargetId = tBldg.Id, HasTargetPos = true, TargetPos = new Vec2(tBldg.X, tBldg.Z) };
                    AssignUnitPath(spawned, tBldg.X, tBldg.Z, false);
                    return;
                }
            }
            else if (b.RallyTargetKind == RallyTargetKind.Unit && b.RallyTargetId >= 0 &&
                     _unitById.TryGetValue(b.RallyTargetId, out var tUnit) && tUnit.Hp > 0f &&
                     AreTeamsHostile(spawned.Team, tUnit.Team))
            {
                spawned.HasGuardPos = false;
                spawned.Order = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = tUnit.Id, HasTargetPos = true, TargetPos = new Vec2(tUnit.X, tUnit.Z) };
                AssignUnitPath(spawned, tUnit.X, tUnit.Z, false);
                return;
            }

            // Default Ground rally: uniform formation grid around b.RallyPoint facing outward along (RallyPoint - Building)
            float fdx = b.RallyPoint.X - b.X;
            float fdz = b.RallyPoint.Z - b.Z;
            float fLen = Hypot(fdx, fdz);
            float fwdX = fLen > 0.1f ? fdx / fLen : 0f;
            float fwdZ = fLen > 0.1f ? fdz / fLen : 1f;
            float rightX = -fwdZ;
            float rightZ = fwdX;

            int cols = uStats.Radius >= 0.72f ? 4 : 5;
            float colStep = MathF.Max(2.25f, uStats.Radius * 3.15f);
            float rowStep = MathF.Max(2.25f, uStats.Radius * 3.15f);
            float occDist = colStep * 0.62f;
            float occDistSq = occDist * occDist;

            Vec2 chosenSlot = b.RallyPoint;
            for (int slot = 0; slot < 48; slot++)
            {
                int row = slot / cols;
                int c = slot % cols;
                int colSigned = (c == 0) ? 0 : ((c % 2 == 1) ? ((c + 1) / 2) : -(c / 2));
                float sx = Math.Clamp(b.RallyPoint.X + rightX * (colSigned * colStep) - fwdX * (row * rowStep), -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);
                float sz = Math.Clamp(b.RallyPoint.Z + rightZ * (colSigned * colStep) - fwdZ * (row * rowStep), -MapData.MapHalf + 2.5f, MapData.MapHalf - 2.5f);

                if (Map.IsWater(sx, sz) || !Nav.IsWorldWalkable(sx, sz)) continue;
                if (!IsSpotClearOfSolidBuildings(sx, sz, uStats.Radius + 0.25f)) continue;
                if (!IsSpotClearOfSolidResources(sx, sz, uStats.Radius + 0.18f)) continue;

                bool occupied = false;
                for (int ui = 0; ui < Units.Count; ui++)
                {
                    var o = Units[ui];
                    if (o.Id == spawned.Id || o.Team != spawned.Team || o.Hp <= 0f || o.GarrisonedInId >= 0) continue;
                    float odx = o.X - sx, odz = o.Z - sz;
                    if (odx * odx + odz * odz < occDistSq) { occupied = true; break; }
                    if (o.HasGuardPos)
                    {
                        float gdx = o.GuardPos.X - sx, gdz = o.GuardPos.Z - sz;
                        if (gdx * gdx + gdz * gdz < occDistSq) { occupied = true; break; }
                    }
                    if (o.Order.HasTargetPos)
                    {
                        float tdx = o.Order.TargetPos.X - sx, tdz = o.Order.TargetPos.Z - sz;
                        if (tdx * tdx + tdz * tdz < occDistSq) { occupied = true; break; }
                    }
                }
                if (!occupied)
                {
                    chosenSlot = new Vec2(sx, sz);
                    break;
                }
            }

            float rallyFacing = MathF.Atan2(fwdX, fwdZ);
            spawned.GuardPos = chosenSlot;
            spawned.HasGuardPos = true;
            spawned.FinalFacing = rallyFacing;
            spawned.HasFinalFacing = true;
            spawned.Order = new UnitOrder
            {
                Kind = OrderKind.Move,
                HasTargetPos = true,
                TargetPos = chosenSlot,
                HasFinalFacing = true,
                FinalFacing = rallyFacing,
            };
            AssignUnitPath(spawned, chosenSlot.X, chosenSlot.Z, false);
        }

        private void ApplyTechRetroactiveEffects(int team, TechId tid)
        {
            var ef = GameData.GetTech(tid).Effects;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f) continue;
                float newMax = ComputeUnitMaxHp(team, u.Kind);
                if (GameData.GetUnit(u.Kind).IsAltarHero && u.HeroLevel > 1)
                    newMax += (u.HeroLevel - 1) * 55f;
                if (newMax > u.MaxHp) { u.Hp += (newMax - u.MaxHp); u.MaxHp = newMax; }
            }
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f) continue;
                float newMax = ComputeBuildingMaxHp(team, b.Kind);
                if (newMax > b.MaxHp) { b.Hp += (newMax - b.MaxHp); b.MaxHp = newMax; }
                if (b.Kind == BuildingKind.Farm && ef.FarmFoodBonus > 0f)
                {
                    b.FoodRemaining += ef.FarmFoodBonus;
                    b.MaxFood = MathF.Max(b.FoodRemaining, b.MaxFood + ef.FarmFoodBonus);
                }
            }
            if (ef.HousePopBonus > 0) RecomputePopulation(team);
        }

        private void UpdateResources(float dt)
        {
            for (int i = Resources.Count - 1; i >= 0; i--)
            {
                var r = Resources[i];
                if (!r.Depleted) continue;
                if (IsTreeKind(r.Kind))
                {
                    r.FallProgress += dt / TreeFallSeconds;
                    if (r.FallProgress >= 1f)
                    {
                        _resourceById.Remove(r.Id);
                        Resources.RemoveAt(i);
                    }
                }
                else
                {
                    _resourceById.Remove(r.Id);
                    Resources.RemoveAt(i);
                }
            }
        }

        private void CheckVictoryCondition()
        {
            if (Winner >= 0 || Config.Mode == GameMode.Training || Config.Mode == GameMode.StressTest400) return;
            var aliveTeams = new List<int>(TeamConstants.MaxPlayableTeams);
            for (int i = 0; i < _activeTeams.Length; i++)
            {
                int t = _activeTeams[i];
                if (Players[t].Defeated) continue;
                bool hasTownCenterOrUnit = false;
                for (int bi = 0; bi < Buildings.Count; bi++)
                {
                    var b = Buildings[bi];
                    if (b.Team == t && b.Hp > 0f && b.Kind == BuildingKind.TownCenter)
                    {
                        hasTownCenterOrUnit = true;
                        break;
                    }
                }
                if (!hasTownCenterOrUnit)
                {
                    for (int ui = 0; ui < Units.Count; ui++)
                    {
                        if (Units[ui].Team == t && Units[ui].Hp > 0f)
                        {
                            hasTownCenterOrUnit = true;
                            break;
                        }
                    }
                }
                if (!hasTownCenterOrUnit)
                {
                    Players[t].Defeated = true;
                    EmitEvent(SimEventType.ToastNotice, Config.LocalTeam, 0f, 0f, 0f, t, $"Клан {Players[t].Name} пал!");
                }
                else
                {
                    aliveTeams.Add(t);
                }
            }
            if (_activeTeams.Length <= 1) return;

            bool anyHostileAlive = false;
            for (int i = 0; i < aliveTeams.Count && !anyHostileAlive; i++)
            {
                for (int j = i + 1; j < aliveTeams.Count; j++)
                {
                    if (!AreTeamsAllied(aliveTeams[i], aliveTeams[j]))
                    {
                        anyHostileAlive = true;
                        break;
                    }
                }
            }
            if (!anyHostileAlive && aliveTeams.Count > 0)
            {
                int rep = aliveTeams.Contains(Config.LocalTeam) ? Config.LocalTeam : aliveTeams[0];
                byte mask = 0;
                for (int i = 0; i < _activeTeams.Length; i++)
                {
                    int t = _activeTeams[i];
                    bool winMember = (!Players[t].Defeated) || (!Config.DiplomacyMode && Players[t].AllianceId > 0 && Players[t].AllianceId == Players[rep].AllianceId);
                    if (winMember && AreTeamsAllied(rep, t))
                        mask |= (byte)(1 << t);
                }
                WinningTeamsMask = mask;
                WinningAllianceId = Players[rep].AllianceId;
                Winner = (mask & (1 << Math.Clamp(Config.LocalTeam, 0, TeamConstants.MaxPlayableTeams - 1))) != 0 ? Config.LocalTeam : rep;
                VictoryReason = Config.DiplomacyMode && aliveTeams.Count > 1 ? "diplomacy_conquest" : "conquest";
            }
        }

        // =========================================================================
        // TRAINING SANDBOX COMMANDS
        // =========================================================================

        private bool IsSandboxSpawnSpotClear(float cx, float cz, float uRadius, bool checkUnits)
        {
            const float margin = 2.5f;
            if (MathF.Abs(cx) > MapData.MapHalf - margin || MathF.Abs(cz) > MapData.MapHalf - margin)
                return false;
            if (!Nav.IsWorldWalkable(cx, cz))
                return false;

            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Hp <= 0f) continue;
                float minD = b.Radius + uRadius + 1.1f;
                float dx = b.X - cx, dz = b.Z - cz;
                if (dx * dx + dz * dz <= minD * minD)
                    return false;
            }

            for (int i = 0; i < Resources.Count; i++)
            {
                var res = Resources[i];
                if (res.Depleted || res.Amount <= 0f) continue;
                float minD = res.Radius + uRadius + 0.95f;
                float dx = res.X - cx, dz = res.Z - cz;
                if (dx * dx + dz * dz <= minD * minD)
                    return false;
            }

            if (checkUnits)
            {
                for (int i = 0; i < Units.Count; i++)
                {
                    var other = Units[i];
                    if (other.Hp <= 0f || other.GarrisonedInId >= 0 || IsUnitFlying(other)) continue;
                    float minD = other.Radius + uRadius + 0.45f;
                    float dx = other.X - cx, dz = other.Z - cz;
                    if (dx * dx + dz * dz < minD * minD)
                        return false;
                }
            }
            return true;
        }

        private bool TryFindClearSandboxSpawn(float originX, float originZ, float uRadius, out float outX, out float outZ)
        {
            const float margin = 2.5f;
            float ox = Math.Clamp(originX, -MapData.MapHalf + margin, MapData.MapHalf - margin);
            float oz = Math.Clamp(originZ, -MapData.MapHalf + margin, MapData.MapHalf - margin);
            float angOffset = _rng.NextFloat() * MathF.PI * 2f;

            // Pass 1: clean spiral r = 0..14m (16 angles/ring) avoiding buildings, rocks/trees AND unit stacking
            // Pass 2: relax unit-overlap check if crowd is dense, still strictly enforcing NavMesh + building + resource clearance
            for (int pass = 0; pass < 2; pass++)
            {
                bool checkUnits = pass == 0;
                if (IsSandboxSpawnSpotClear(ox, oz, uRadius, checkUnits))
                {
                    outX = ox;
                    outZ = oz;
                    return true;
                }

                for (float r = 1.25f; r <= 14.0f + 0.01f; r += 1.25f)
                {
                    for (int s = 0; s < 16; s++)
                    {
                        float ang = angOffset + (s / 16f) * MathF.PI * 2f;
                        float cx = ox + MathF.Cos(ang) * r;
                        float cz = oz + MathF.Sin(ang) * r;
                        if (IsSandboxSpawnSpotClear(cx, cz, uRadius, checkUnits))
                        {
                            outX = cx;
                            outZ = cz;
                            return true;
                        }
                    }
                }
            }

            // Extreme fallback (e.g., focus directly over wide water body >14m)
            var cell = Map.WorldToCell(ox, oz);
            if (Nav.TryFindNearestWalkableCell(cell.cx, cell.cz, out int wcx, out int wcz, 24))
            {
                var w = Map.CellToWorld(wcx, wcz);
                outX = Math.Clamp(w.X, -MapData.MapHalf + margin, MapData.MapHalf - margin);
                outZ = Math.Clamp(w.Z, -MapData.MapHalf + margin, MapData.MapHalf - margin);
                return true;
            }

            outX = ox;
            outZ = oz;
            return false;
        }

        public int SandboxSpawnUnit(string unitKey, float x, float z, int team = 0, bool asCommander = false)
        {
            if (!GameData.TryParseUnitKind(unitKey, out var uk)) return -1;
            if (!TeamConstants.IsPlayableTeam(team)) team = 0;

            var uStats = GameData.GetUnit(uk);
            const float margin = 2.5f;
            float sx, sz;

            if (uk == UnitKind.KansaiDragon)
            {
                sx = Math.Clamp(x + (_rng.NextFloat() - 0.5f) * 2.2f, -MapData.MapHalf + margin, MapData.MapHalf - margin);
                sz = Math.Clamp(z + (_rng.NextFloat() - 0.5f) * 2.2f, -MapData.MapHalf + margin, MapData.MapHalf - margin);
            }
            else
            {
                TryFindClearSandboxSpawn(x, z, uStats.Radius, out sx, out sz);
            }

            float yaw = team == 0 ? 0.75f : -2.35f;
            var spawned = SpawnUnitEntity(team, uk, sx, sz, yaw);
            spawned.Hp = spawned.MaxHp;
            if (uStats.IsAltarHero)
                spawned.HeroMana = spawned.HeroMaxMana;
            if (uk == UnitKind.KansaiDragon)
            {
                spawned.FlyingTimer = 9999f;
                spawned.FireImmune = true;
                spawned.AnimState = UnitAnimState.Fly;
                spawned.Y = Map.SampleHeight(spawned.X, spawned.Z) + 3.2f;
            }
            else if (uk == UnitKind.TerracottaWarrior)
            {
                spawned.EyesAwakened = true;
            }
            if (asCommander && IsSquadCommanderEligible(uk))
            {
                spawned.IsSquadCommander = true;
                spawned.CommanderAuraTimer = 1.5f;
                spawned.MaxHp = MathF.Round(spawned.MaxHp * 1.30f);
                spawned.Hp = spawned.MaxHp;
            }
            spawned.GuardPos = new Vec2(spawned.X, spawned.Z);
            spawned.HasGuardPos = true;
            spawned.IsAutoAcquireOrder = false;

            Players[team].Stats.UnitsTrained++;
            RecomputePopulation(team);
            Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());
            if (spawned.IsSquadCommander)
                EmitEvent(SimEventType.WarCry, team, spawned.X, spawned.Y + 1.5f, spawned.Z, spawned.Id, "squad_commander");
            EmitEvent(SimEventType.UnitTrained, team, spawned.X, spawned.Y, spawned.Z, spawned.Id, EnumCodec.ToKey(uk));
            return spawned.Id;
        }

        public int SandboxPlaceBuilding(string buildingKey, float x, float z, int team = 0, float rotation = 0f)
        {
            string normKey = (buildingKey ?? "").Trim().ToLowerInvariant();
            if (normKey == "tc") normKey = "town_center";
            else if (normKey == "tower") normKey = "watch_tower";
            if (!EnumCodec.TryParseBuilding(normKey, out var bk)) return -1;
            if (!TeamConstants.IsPlayableTeam(team)) team = 0;

            var bStats = GameData.GetBuilding(bk);
            float margin = MathF.Max(4.0f, bStats.FootprintRadius + 2.0f);
            float bx = Math.Clamp(x, -MapData.MapHalf + margin, MapData.MapHalf - margin);
            float bz = Math.Clamp(z, -MapData.MapHalf + margin, MapData.MapHalf - margin);

            // If clicked slightly into water, nudge to nearest dry ground within 6m
            if (Map.SampleHeight(bx, bz) < 0.08f)
            {
                bool found = false;
                for (float r = 1.5f; r <= 6.0f && !found; r += 1.5f)
                {
                    for (int s = 0; s < 12; s++)
                    {
                        float a = (s / 12f) * MathF.PI * 2f;
                        float tx = Math.Clamp(bx + MathF.Cos(a) * r, -MapData.MapHalf + margin, MapData.MapHalf - margin);
                        float tz = Math.Clamp(bz + MathF.Sin(a) * r, -MapData.MapHalf + margin, MapData.MapHalf - margin);
                        if (Map.SampleHeight(tx, tz) >= 0.12f)
                        {
                            bx = tx; bz = tz; found = true; break;
                        }
                    }
                }
            }

            var bldg = SpawnBuildingEntity(team, bk, bx, bz, rotation, true);
            bldg.Hp = bldg.MaxHp;
            bldg.BuildProgress = 1f;
            bldg.IsConstructed = true;
            RecomputePopulation(team);
            _navDirty = true;
            Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());
            EmitEvent(SimEventType.BuildingComplete, team, bldg.X, bldg.Y, bldg.Z, bldg.Id, EnumCodec.ToKey(bk));
            return bldg.Id;
        }

        public void SandboxAddResources(int amount = 5000)
        {
            var player = Players[0];
            player.Resources.Wood += amount;
            player.Resources.Food += amount;
            player.Resources.Gold += amount;
            player.Resources.Stone += amount;
            player.Spirit = player.MaxSpirit;
        }

        public void SandboxSetAge(int age = 4)
        {
            age = Math.Clamp(age, 1, 4);
            var player = Players[0];
            player.Age = age;
            player.AgeUpInProgress = 0;

            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != 0 || b.Hp <= 0f) continue;
                if (b.Kind == BuildingKind.TownCenter && b.Queue.Count > 0)
                {
                    for (int q = b.Queue.Count - 1; q >= 0; q--)
                        if (b.Queue[q].Kind == ProductionKind.Age) b.Queue.RemoveAt(q);
                }
                float newMax = ComputeBuildingMaxHp(0, b.Kind);
                float ratio = b.MaxHp > 0f ? (b.Hp / b.MaxHp) : 1f;
                b.MaxHp = newMax;
                b.Hp = Math.Clamp(MathF.Round(newMax * ratio), 1f, newMax);
            }

            Vec2 pos = Map.HasPlayerBase[0] ? Map.PlayerBases[0] : Map.PlayerBase;
            for (int i = 0; i < Buildings.Count; i++)
            {
                if (Buildings[i].Team == 0 && Buildings[i].Kind == BuildingKind.TownCenter && Buildings[i].Hp > 0f)
                {
                    pos = new Vec2(Buildings[i].X, Buildings[i].Z);
                    break;
                }
            }
            EmitEvent(SimEventType.AgeUp, 0, pos.X, Map.SampleHeight(pos.X, pos.Z) + 2f, pos.Z, -1, age.ToString());
        }

        public void SandboxAdjustKarma(float delta)
        {
            string reason = delta >= 0f
                ? $"Дар Кицунэ (+{MathF.Round(delta)})"
                : $"Гнев Они (+{MathF.Round(MathF.Abs(delta))})";
            AdjustAlignment(0, delta, reason);
        }

        public void SandboxRefillSpirit()
        {
            var player = Players[0];
            player.Spirit = player.MaxSpirit;
            for (int c = 0; c < player.BrushCooldowns.Length; c++)
                player.BrushCooldowns[c] = 0f;
            player.AltarPrayerCooldown = 0f;
            player.SunmoGiftCooldown = 0f;
            player.TownGuardCooldown = 0f;

            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != 0 || u.Hp <= 0f) continue;
                if (GameData.GetUnit(u.Kind).IsAltarHero)
                {
                    u.HeroMana = u.HeroMaxMana;
                    u.HeroSkillCooldowns[0] = 0f;
                    u.HeroSkillCooldowns[1] = 0f;
                    u.HeroSkillCooldowns[2] = 0f;
                    u.HeroSkillCooldowns[3] = 0f;
                }
            }
        }

        public void SandboxSetAiEnabled(bool enabled)
        {
            _aiEnabled = enabled;
        }

        public int SandboxDeleteSelected(int team, IReadOnlyList<int> unitIds)
        {
            if (Config.Mode != GameMode.Training || unitIds == null || unitIds.Count == 0) return 0;
            int removed = 0;
            var touchedTeams = new HashSet<int>();
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u)) continue;
                if (!TeamConstants.IsPlayableTeam(u.Team)) continue;
                if (team >= 0 && TeamConstants.IsPlayableTeam(team) && u.Team != team && Config.Mode != GameMode.Training)
                    continue;

                if (u.GarrisonedInId >= 0 && _buildingById.TryGetValue(u.GarrisonedInId, out var gb))
                    gb.GarrisonedUnitIds.Remove(u.Id);
                if (u.DevourVictimId >= 0 && _unitById.TryGetValue(u.DevourVictimId, out var vic))
                    vic.DevouredByHeroId = -1;
                u.FeastVictimId = -1;
                u.FeastProgress = 0f;
                u.FeastHealed = false;
                if (u.PossessingTargetId >= 0 && _unitById.TryGetValue(u.PossessingTargetId, out var pTgt) && pTgt.BeingPossessedById == u.Id)
                    pTgt.BeingPossessedById = -1;
                for (int k = 0; k < Units.Count; k++)
                {
                    var other = Units[k];
                    if (other.DevourVictimId == u.Id) { other.DevourVictimId = -1; other.DevourProgress = 0f; other.DevourChomped = false; }
                }

                int uTeam = u.Team;
                _unitById.Remove(u.Id);
                _peasantAmbientTimers.Remove(u.Id);
                _peasantIdleTask.Remove(u.Id);
                _unitStuckTimers.Remove(u.Id);
                _unitStuckCount.Remove(u.Id);
                _unitProgressCheck.Remove(u.Id);
                Units.Remove(u);
                touchedTeams.Add(uTeam);
                removed++;
            }

            if (removed > 0)
            {
                _spatial.Rebuild(Units);
                foreach (int t in touchedTeams) RecomputePopulation(t);
                Fog.Update(0f, Units, Buildings, true, SolarReveals, ComputeAlliedMasks());
            }
            return removed;
        }

        public void SandboxResetKarma(int team = 0)
        {
            if (Config.Mode != GameMode.Training) return;
            if (!TeamConstants.IsPlayableTeam(team)) team = 0;
            var player = Players[team];
            player.Alignment = 0f;
            player.KitsuneGrantedTiers.Clear();
            player.OniGrantedTiers.Clear();
            player.KitsuneBonusUnitIds.Clear();
            player.OniBonusUnitIds.Clear();
            Vec2 basePos = Map.HasPlayerBase[team] ? Map.PlayerBases[team] : Map.PlayerBase;
            EmitEvent(SimEventType.KarmaShift, team, basePos.X, Map.SampleHeight(basePos.X, basePos.Z) + 1.2f, basePos.Z, -1, "reset:0:Карма сброшена (0 / 0)");
        }

        public void SandboxResetCooldowns(int team = 0)
        {
            if (Config.Mode != GameMode.Training) return;
            if (!TeamConstants.IsPlayableTeam(team)) team = 0;
            var player = Players[team];
            player.Spirit = player.MaxSpirit;
            for (int c = 0; c < player.BrushCooldowns.Length; c++)
                player.BrushCooldowns[c] = 0f;
            player.AltarPrayerCooldown = 0f;
            player.SunmoGiftCooldown = 0f;
            player.TownGuardCooldown = 0f;
            player.CommanderCooldown = 0f;

            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f) continue;
                u.SmokeDashCooldown = 0f;
                u.WarCryCooldown = 0f;
                u.StealthCooldown = 0f;
                u.FireBombCooldown = 0f;
                u.SuuibaLeapCooldown = 0f;
                if (GameData.GetUnit(u.Kind).IsAltarHero)
                {
                    u.HeroMana = u.HeroMaxMana;
                    u.HeroSkillCooldowns[0] = 0f;
                    u.HeroSkillCooldowns[1] = 0f;
                    u.HeroSkillCooldowns[2] = 0f;
                    u.HeroSkillCooldowns[3] = 0f;
                }
            }
        }

        // =========================================================================
        // HELPERS
        // =========================================================================

        private void AssignUnitPath(UnitEntity u, float gx, float gz, bool forceNow)
        {
            if (IsUnitFlying(u))
            {
                u.Waypoints.Clear();
                u.Waypoints.Add(new Vec2(gx, gz));
                return;
            }
            // Fast 1-segment straight line ONLY when the entire straight ray is 100% clear of buildings & obstacles!
            if (Nav.HasWalkableLine(u.X, u.Z, gx, gz))
            {
                u.Waypoints.Clear();
                u.Waypoints.Add(new Vec2(gx, gz));
                return;
            }
            // Whenever ANY building or obstacle lies on the straight line (even at short distance), run real A*!
            // Keep a generous safety cap (48/tick) for non-forced paths during 450-unit StressTest400.
            if (!forceNow && _pathsComputedThisTick >= MaxPathsPerTick)
            {
                // Keep existing valid path if present; otherwise compute a short-budget A* around nearby building
                if (u.Waypoints.Count > 0) return;
                Nav.FindPath(u.X, u.Z, gx, gz, u.Waypoints, 1200);
                return;
            }
            _pathsComputedThisTick++;
            Nav.FindPath(u.X, u.Z, gx, gz, u.Waypoints, 4500);
        }

        private static bool IsTreeKind(NatureKind k) =>
            k == NatureKind.TreeSakura || k == NatureKind.TreeBamboo || k == NatureKind.TreeMaple || k == NatureKind.TreePine;

        private bool IsUnitFlying(UnitEntity u) => u.FlyingTimer > 0f || u.Kind == UnitKind.KansaiDragon;
        private bool IsAirborneUnit(UnitEntity u) => u.FlyingTimer > 0f || u.Kind == UnitKind.KansaiDragon;
        private static bool IsMeleeOnlyAttacker(UnitKind k) => GameData.GetUnit(k).ProjectileKind == ProjectileKind.None;

        public bool AreTeamsAllied(int a, int b) =>
            a == b || (TeamConstants.IsPlayableTeam(a) && TeamConstants.IsPlayableTeam(b) && _alliedMatrix[a, b]);

        public bool AreTeamsHostile(int a, int b)
        {
            if (a == b) return false;
            if (TeamConstants.IsPlayableTeam(a) && TeamConstants.IsPlayableTeam(b))
                return !_alliedMatrix[a, b];
            if (a == TeamConstants.NeutralEdoia || b == TeamConstants.NeutralEdoia) return false;
            if (a == TeamConstants.NeutralPeasants) return false;
            if (b == TeamConstants.NeutralPeasants) return a != TeamConstants.NeutralQuest;
            if (a == TeamConstants.NeutralQuest || b == TeamConstants.NeutralQuest) return false;
            return true;
        }

        private ResourceNode? FindNearestResourceNode(float x, float z, ResourceKind kind, bool fallbackAny)
        {
            ResourceNode? best = null;
            float bestDist = float.PositiveInfinity;
            for (int i = 0; i < Resources.Count; i++)
            {
                var r = Resources[i];
                if (r.Depleted || r.Amount <= 0f) continue;
                if (r.ResourceKind != kind) continue;
                float d = Hypot(r.X - x, r.Z - z);
                if (d < bestDist) { bestDist = d; best = r; }
            }
            if (best != null || !fallbackAny) return best;
            for (int i = 0; i < Resources.Count; i++)
            {
                var r = Resources[i];
                if (r.Depleted || r.Amount <= 0f) continue;
                float d = Hypot(r.X - x, r.Z - z);
                if (d < bestDist) { bestDist = d; best = r; }
            }
            return best;
        }

        private BuildingEntity? FindNearestDropoff(int team, ResourceKind kind, float x, float z)
        {
            BuildingEntity? best = null;
            float bestDist = float.PositiveInfinity;
            for (int i = 0; i < Buildings.Count; i++)
            {
                var b = Buildings[i];
                if (b.Team != team || b.Hp <= 0f || !b.IsConstructed) continue;
                if (!GameData.GetBuilding(b.Kind).AcceptsDropoff(kind)) continue;
                float d = Hypot(b.X - x, b.Z - z);
                if (d < bestDist) { bestDist = d; best = b; }
            }
            return best;
        }

        private int CountUnitsOfKind(int team, UnitKind kind, bool includeQueue)
        {
            int count = 0;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Hp <= 0f || u.IsDemonCopy) continue;
                if (u.Team == team && u.Kind == kind) count++;
                else if (kind == UnitKind.DemonAkuryo && u.PossessedByTeam == team) count++;
            }
            if (includeQueue)
            {
                for (int i = 0; i < Buildings.Count; i++)
                {
                    var b = Buildings[i];
                    if (b.Team != team || b.Hp <= 0f) continue;
                    for (int q = 0; q < b.Queue.Count; q++)
                        if (b.Queue[q].Kind == ProductionKind.Unit && (UnitKind)b.Queue[q].ItemId == kind) count++;
                }
            }
            return count;
        }

        private static float Hypot(float dx, float dz) => MathF.Sqrt(dx * dx + dz * dz);

        private static float LerpAngle(float current, float target, float t)
        {
            float diff = (target - current) % (MathF.PI * 2f);
            if (diff > MathF.PI) diff -= MathF.PI * 2f;
            if (diff < -MathF.PI) diff += MathF.PI * 2f;
            return current + diff * t;
        }
    }
}
