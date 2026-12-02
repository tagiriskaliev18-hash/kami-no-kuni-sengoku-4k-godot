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
    }

    public struct SimCommand
    {
        public SimCommandKind Kind;
        public int Team;
        public int[]? Ids;
        public int EntityId;
        public int SlotIndex;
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
        private const int MaxQueuedOrders = 16;
        private const float DeathDespawnSeconds = 3.5f;
        private const float TreeFallSeconds = 1.85f;
        private const float BaseSpiritRegen = 1.5f;
        private const float SoheiSpiritRate = 0.4f;
        private const float AmaterasuBlessingCooldown = 20.0f;
        private const float AmaterasuBlessingRadius = 9.0f;
        private const float AmaterasuHealAmount = 20f;
        private const float AmaterasuSpiritBonus = 12f;

        public GameConfig Config { get; }
        public MapData Map { get; }
        public NavGrid Nav { get; }
        public FogOfWar Fog { get; }
        public int Tick { get; private set; }
        public float ElapsedSeconds { get; private set; }
        public bool Paused { get; set; }
        public float GameSpeed { get; private set; } = 1.0f;
        public int Winner { get; private set; } = -1;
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
        public List<SacredSiteEntity> SacredSites { get; } = new List<SacredSiteEntity>(4);
        public List<SolarRevealBeacon> SolarReveals { get; } = new List<SolarRevealBeacon>(8);

        // O(1) lookup tables
        private readonly Dictionary<int, UnitEntity> _unitById = new(512);
        private readonly Dictionary<int, BuildingEntity> _buildingById = new(128);
        private readonly Dictionary<int, ResourceNode> _resourceById = new(512);
        private readonly Dictionary<int, AnimalEntity> _animalById = new(64);

        // O(1) spatial hash & dedicated non-overlapping scratch buffers (zero re-entrancy / zero GC)
        private readonly UnitSpatialHash _spatial = new();
        private readonly List<int> _spatialScratch = new(64);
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

        private readonly List<StrategicAi> _ais = new(5);
        private readonly HashSet<int> _humanTeams = new();
        private readonly int[] _activeTeams;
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
        private readonly int[] _marketTradesCount = new int[4];
        private float _amaterasuBlessingTimer;
        private float _questAccum;
        private float _shumonAiAccum;
        private QuestDialogPrompt? _activeDialog;
        private float _dialogClearTimer;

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

            Config.PlayerCount = Math.Clamp(Config.PlayerCount, 2, 5);
            Config.StartingAge = Math.Clamp(Config.StartingAge, 1, 4);
            _aiEnabled = Config.Mode != GameMode.Training;

            if (Config.ActiveTeams != null && Config.ActiveTeams.Length > 0)
            {
                _activeTeams = Config.ActiveTeams;
                int maxActive = 1;
                for (int i = 0; i < _activeTeams.Length; i++)
                {
                    if (_activeTeams[i] > maxActive && _activeTeams[i] <= 4)
                        maxActive = _activeTeams[i];
                }
                if (maxActive + 1 > Config.PlayerCount)
                    Config.PlayerCount = Math.Clamp(maxActive + 1, 2, 5);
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
            _rng = new Mulberry32(Config.Seed ^ unchecked((int)0x9E3779B9));
            Map = MapGenerator.Generate(Config.Seed, Config.PlayerCount);
            Nav = new NavGrid(Map);
            Fog = new FogOfWar(Map, Config.RevealMap || Config.Mode == GameMode.Training, Config.LocalTeam);

            CivId[] defaultCycle = { Config.PlayerCiv, Config.AiCiv, CivId.Tokugawa, CivId.Iga, CivId.Uesugi };
            var activeSet = new HashSet<int>(_activeTeams);

            for (int t = 0; t <= 4; t++)
            {
                CivId civ = (Config.SlotCivs != null && t < Config.SlotCivs.Length) ? Config.SlotCivs[t] : defaultCycle[t];
                string defaultName = _humanTeams.Contains(t) ? (t == 0 ? "Игрок" : $"Игрок {t + 1}") : $"Сёгунат ИИ {t + 1}";
                string name = (Config.PlayerNames != null && t < Config.PlayerNames.Length && !string.IsNullOrEmpty(Config.PlayerNames[t]))
                    ? Config.PlayerNames[t]! : defaultName;
                Players[t] = CreatePlayerState(t, civ, name);
                if (!activeSet.Contains(t)) Players[t].Defeated = true;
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
            _aiEnabled = Config.Mode != GameMode.Training && _ais.Count > 0;

            SpawnInitialWorld(activeSet);
            SpawnQuestSettlements();
            SpawnPeasantSettlements();
            SpawnSacredSites();

            if (Config.Mode == GameMode.StressTest400)
            {
                SpawnStressTest400World();
            }

            Nav.RebuildObstacles(Buildings, Resources);
            foreach (int t in _activeTeams) RecomputePopulation(t);
            AutoStartVillageLife();
            _spatial.Rebuild(Units);
            Fog.Update(0f, Units, Buildings, true, SolarReveals);
            _latestSnapshot = BuildRenderSnapshot();
        }

        private PlayerState CreatePlayerState(int team, CivId civ, string name)
        {
            Resources res = Config.StartingResources ?? (Config.Mode == GameMode.Training
                ? new Resources(2500, 2500, 2500, 2500)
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
                Spirit = (Config.Mode == GameMode.Training && team == 0) ? maxSpirit : 60f,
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
                float hp = isAma ? 999f : a.Kind == NatureKind.Deer ? 14f : 12f;
                var ent = new AnimalEntity
                {
                    Id = _nextId++, Kind = a.Kind, Team = a.Team,
                    X = a.X, Y = Map.SampleHeight(a.X, a.Z), Z = a.Z, Rotation = a.Rotation,
                    Hp = hp, MaxHp = hp, FoodRemaining = a.Kind == NatureKind.Deer ? 280f : 0f,
                    Radius = isAma ? 0.65f : a.Kind == NatureKind.Deer ? 0.55f : 0.4f,
                    IsSacred = isAma || a.IsSacred, HomePos = new Vec2(a.X, a.Z)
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

            SpawnTreasuresAndGuardians();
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
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Order.Kind != OrderKind.Idle || !TeamConstants.IsPlayableTeam(u.Team)) continue;
                if (u.Kind == UnitKind.Villager)
                {
                    var node = FindNearestResourceNode(u.X, u.Z, (i % 2 == 0) ? ResourceKind.Wood : ResourceKind.Food, true);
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
                if (hadCommands)
                    Volatile.Write(ref _latestSnapshot, BuildRenderSnapshot());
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
            if (_dialogClearTimer > 0f)
            {
                _dialogClearTimer = MathF.Max(0f, _dialogClearTimer - effDt);
                if (_dialogClearTimer <= 0f) _activeDialog = null;
            }

            if (_navDirty)
            {
                _navRebuildCooldown -= effDt;
                if (_navRebuildCooldown <= 0f)
                {
                    Nav.RebuildObstacles(Buildings, Resources);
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
            UpdateProjectiles(effDt);
            UpdateLavaFissures(effDt);
            UpdateSolarSuns(effDt);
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

            Fog.Update(effDt, Units, Buildings, false, SolarReveals);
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
            if (!cmd.EnforceTeamOwnership) return cmd.Ids;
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

        private bool IsAuthorizedBuilding(in SimCommand cmd, int buildingId)
        {
            if (!cmd.EnforceTeamOwnership) return true;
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
                        if (!IsAuthorizedBuilding(in cmd, cmd.EntityId)) break;
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null) { IssueGatherFarm(ids, cmd.EntityId, cmd.Queued); RecordAuthorizedExec(in cmd); }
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
                        if (!IsAuthorizedBuilding(in cmd, cmd.EntityId)) break;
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
                        if (cmd.EnforceTeamOwnership && (!_unitById.TryGetValue(cmd.EntityId, out var heroU) || heroU.Team != cmd.Team || heroU.Hp <= 0f))
                        {
                            Interlocked.Increment(ref _rejectedTeamCommands);
                            break;
                        }
                        if (CastHeroSkill(cmd.Team, cmd.EntityId, cmd.SlotIndex, cmd.X, cmd.Z, cmd.Flag ? (int)cmd.Rotation : -1))
                            RecordAuthorizedExec(in cmd);
                        break;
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
                    case SimCommandKind.ActivateStealth:
                    {
                        var ids = ResolveAuthorizedUnits(in cmd);
                        if (ids != null && ActivateShinobiStealth(cmd.Team, ids) > 0)
                            RecordAuthorizedExec(in cmd);
                        break;
                    }
                    case SimCommandKind.CastSunmoGift:
                        if (CastSunmoGift(cmd.Team))
                            RecordAuthorizedExec(in cmd);
                        break;
                    case SimCommandKind.CallTownGuards:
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
                    case SimCommandKind.AdjustKarma:
                        AdjustAlignment(cmd.Team, cmd.X, "Изменение кармы");
                        break;
                    case SimCommandKind.SetRevealMap:
                        Fog.SetRevealMap(cmd.Flag);
                        break;
                    case SimCommandKind.SandboxSpawnUnit:
                        if (!string.IsNullOrWhiteSpace(cmd.Text))
                            SandboxSpawnUnit(cmd.Text, cmd.X, cmd.Z, cmd.Team);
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
                        if (IsAuthorizedBuilding(in cmd, cmd.EntityId) && SetBuildingRallyPoint(cmd.Team, cmd.EntityId, cmd.X, cmd.Z))
                            RecordAuthorizedExec(in cmd);
                        break;
                }
            }
            return any;
        }

        private RenderSnapshot BuildRenderSnapshot()
        {
            var snap = new RenderSnapshot
            {
                Tick = Tick,
                ElapsedSeconds = ElapsedSeconds,
                Paused = Paused,
                GameSpeed = GameSpeed,
                AiEnabled = _aiEnabled,
                Winner = Winner,
                PlayerCount = Config.PlayerCount,
                FogVersion = Fog.FogVersion,
                SunmoPeaceTimer = SunmoPeaceTimer,
                SunmoPeaceCasterTeam = SunmoPeaceCasterTeam,
                SacredVictoryTeam = SacredVictoryTeam,
                SacredVictoryTimer = SacredVictoryTimer,
                VictoryReason = VictoryReason,
                SamuraiQuestPhase = _samuraiQuest.Phase,
                EdoiaQuestPhase = _edoiaQuest.Phase,
                ActiveDialogTitle = _activeDialog?.Title ?? "",
                ActiveDialogText = _activeDialog?.Text ?? "",
                Players = new PlayerSnap[TeamConstants.TotalTeams],
                Units = new UnitSnap[Units.Count],
                Buildings = new BuildingSnap[Buildings.Count],
                Resources = new ResourceSnap[Resources.Count],
                Animals = new AnimalSnap[Animals.Count],
                Projectiles = new ProjectileSnap[Projectiles.Count],
                LavaFissures = new LavaFissureSnap[LavaFissures.Count],
                SolarSuns = new SolarSunSnap[SolarSuns.Count],
                Treasures = new TreasureSnap[Treasures.Count],
                SacredSites = new SacredSiteSnap[SacredSites.Count],
                SolarReveals = new SolarRevealSnap[SolarReveals.Count],
            };

            for (int i = 0; i < TeamConstants.TotalTeams; i++) snap.Players[i] = new PlayerSnap(Players[i]);
            for (int i = 0; i < Units.Count; i++) snap.Units[i] = new UnitSnap(Units[i]);
            for (int i = 0; i < Buildings.Count; i++) snap.Buildings[i] = new BuildingSnap(Buildings[i]);
            for (int i = 0; i < Resources.Count; i++) snap.Resources[i] = new ResourceSnap(Resources[i]);
            for (int i = 0; i < Animals.Count; i++) snap.Animals[i] = new AnimalSnap(Animals[i]);
            for (int i = 0; i < Projectiles.Count; i++) snap.Projectiles[i] = new ProjectileSnap(Projectiles[i]);
            for (int i = 0; i < LavaFissures.Count; i++) snap.LavaFissures[i] = new LavaFissureSnap(LavaFissures[i]);
            for (int i = 0; i < SolarSuns.Count; i++) snap.SolarSuns[i] = new SolarSunSnap(SolarSuns[i]);
            for (int i = 0; i < Treasures.Count; i++) snap.Treasures[i] = new TreasureSnap(Treasures[i]);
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
                int startLvl = (player.HasHeroSaved && player.HeroSavedKind == kind) ? Math.Clamp(player.HeroSavedLevel, 1, 10) : 1;
                ApplyHeroLevelStats(u, startLvl, true);
                if (player.HasHeroSaved && player.HeroSavedKind == kind)
                    u.HeroXp = player.HeroSavedXp;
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

        private void RecomputePopulation(int team)
        {
            if (!TeamConstants.IsPlayableTeam(team)) return;
            var player = Players[team];
            int pop = 0;
            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f || u.IsTownGuard || u.IsDemonCopy) continue;
                pop += GameData.GetUnit(u.Kind).PopCost;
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
                        pop += GameData.GetUnit((UnitKind)b.Queue[q].ItemId).PopCost;
                }
            }
            player.Population = pop;
            player.PopCap = Math.Min(player.MaxPopCap, cap);
        }

        // =========================================================================
        // COMMAND IMPLEMENTATION (ISimCommandHost)
        // =========================================================================

        public bool CanPlaceBuilding(int team, BuildingKind kind, float x, float z, out string reason)
        {
            reason = "";
            if (!TeamConstants.IsPlayableTeam(team)) { reason = "Недопустимый клан"; return false; }
            var player = Players[team];
            var stats = GameData.GetBuilding(kind);
            bool isTrainingSandbox = Config.Mode == GameMode.Training && team == 0;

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
                if (kind == BuildingKind.Wall && (b.Kind == BuildingKind.Wall || b.Kind == BuildingKind.Gate)) minD = 2.0f;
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

        private bool IsUnitBusyForQueue(UnitEntity u)
        {
            if (u.Order.Kind == OrderKind.Idle) return false;
            if (u.Order.Kind == OrderKind.Build)
            {
                if (!_buildingById.TryGetValue(u.Order.TargetId, out var curB) || curB.Hp <= 0f || curB.IsConstructed)
                    return false;
            }
            return true;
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
            if (!CanPlaceBuilding(team, kind, x, z, out _)) return null;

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
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in buildOrder);
                }
                else
                {
                    if (!queued) u.QueuedOrders.Clear();
                    u.Order = buildOrder;
                    AssignUnitPath(u, x, z, true);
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
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.Team != b.Team || !GameData.GetUnit(u.Kind).CanBuild)
                    continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in repOrder);
                }
                else
                {
                    if (!queued) u.QueuedOrders.Clear();
                    u.Order = repOrder;
                    AssignUnitPath(u, b.X, b.Z, true);
                }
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

            // Compute centroid for shared group pathing & formation offsets
            float sumX = 0f, sumZ = 0f;
            int valid = 0;
            FormationKind form = FormationKind.Line;
            for (int i = 0; i < count; i++)
            {
                if (_unitById.TryGetValue(unitIds[i], out var u) && u.Hp > 0f && u.GarrisonedInId < 0)
                {
                    if (valid == 0) form = u.Formation;
                    sumX += u.X; sumZ += u.Z; valid++;
                }
            }
            if (valid == 0) return;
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
                u.GuardPos = new Vec2(tx, tz);
                u.HasGuardPos = true;
                u.Order = moveOrder;
                u.DevourTargetUnitId = -1;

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
            var atkOrder = new UnitOrder { Kind = OrderKind.AttackUnit, TargetId = targetId, HasTargetPos = true, TargetPos = new Vec2(target.X, target.Z) };
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.Id == targetId || u.GarrisonedInId >= 0) continue;
                if (!AreTeamsHostile(u.Team, target.Team)) continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in atkOrder);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                u.IsAutoAcquireOrder = false;
                u.HasGuardPos = false;
                u.Order = atkOrder;
                AssignUnitPath(u, target.X, target.Z, false);
            }
        }

        public void IssueAttackBuilding(IReadOnlyList<int> unitIds, int targetId) =>
            IssueAttackBuilding(unitIds, targetId, false);

        public void IssueAttackBuilding(IReadOnlyList<int> unitIds, int targetId, bool queued)
        {
            if (!_buildingById.TryGetValue(targetId, out var b) || b.Hp <= 0f) return;
            var atkOrder = new UnitOrder { Kind = OrderKind.AttackBuilding, TargetId = targetId, HasTargetPos = true, TargetPos = new Vec2(b.X, b.Z) };
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                if (!AreTeamsHostile(u.Team, b.Team)) continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in atkOrder);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                u.IsAutoAcquireOrder = false;
                u.HasGuardPos = false;
                u.Order = atkOrder;
                AssignUnitPath(u, b.X, b.Z, false);
            }
        }

        public void IssueHuntAnimal(IReadOnlyList<int> unitIds, int animalId) =>
            IssueHuntAnimal(unitIds, animalId, false);

        public void IssueHuntAnimal(IReadOnlyList<int> unitIds, int animalId, bool queued)
        {
            if (!_animalById.TryGetValue(animalId, out var a) || a.Dead || a.IsSacred) return;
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
            u.Order = new UnitOrder { Kind = OrderKind.Gather, TargetId = node.Id, HasTargetPos = true, TargetPos = new Vec2(node.X, node.Z) };
            AssignUnitPath(u, node.X, node.Z, false);
        }

        public void IssueGatherFarm(IReadOnlyList<int> unitIds, int farmId) =>
            IssueGatherFarm(unitIds, farmId, false);

        public void IssueGatherFarm(IReadOnlyList<int> unitIds, int farmId, bool queued)
        {
            if (!_buildingById.TryGetValue(farmId, out var farm) || farm.Hp <= 0f || farm.Kind != BuildingKind.Farm || farm.FoodRemaining <= 0.05f) return;
            var farmOrder = new UnitOrder { Kind = OrderKind.Gather, TargetId = farm.Id, HasTargetPos = true, TargetPos = new Vec2(farm.X, farm.Z) };
            // Strictly 1 villager per farm!
            for (int i = 0; i < unitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(unitIds[i], out var u) || u.Hp <= 0f || !GameData.GetUnit(u.Kind).CanGather) continue;
                if (queued && IsUnitBusyForQueue(u))
                {
                    EnqueueUnitOrder(u, in farmOrder);
                    break;
                }
                bool occupied = false;
                for (int j = 0; j < Units.Count; j++)
                {
                    var o = Units[j];
                    if (o.Id != u.Id && o.Hp > 0f && o.Order.Kind == OrderKind.Gather && o.Order.TargetId == farmId)
                    {
                        occupied = true; break;
                    }
                }
                if (occupied)
                {
                    EmitEvent(SimEventType.FarmOccupied, u.Team, farm.X, farm.Y + 1f, farm.Z, farm.Id);
                    continue;
                }
                if (!queued) u.QueuedOrders.Clear();
                u.HasTargetGatherKind = true;
                u.TargetGatherKind = ResourceKind.Food;
                u.LastGatherNodeId = farm.Id;
                u.Order = farmOrder;
                AssignUnitPath(u, farm.X, farm.Z, false);
                break;
            }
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
                u.Order = new UnitOrder { Kind = OrderKind.Garrison, TargetId = buildingId, HasTargetPos = true, TargetPos = new Vec2(b.X, b.Z) };
                AssignUnitPath(u, b.X, b.Z, false);
            }
        }

        public void UngarrisonAll(int buildingId)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b)) return;
            for (int i = 0; i < b.GarrisonedUnitIds.Count; i++)
            {
                if (!_unitById.TryGetValue(b.GarrisonedUnitIds[i], out var u)) continue;
                float ang = (i / (float)Math.Max(1, b.GarrisonedUnitIds.Count)) * MathF.PI * 2f;
                u.GarrisonedInId = -1;
                u.X = Math.Clamp(b.X + MathF.Cos(ang) * (b.Radius + 1.4f), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                u.Z = Math.Clamp(b.Z + MathF.Sin(ang) * (b.Radius + 1.4f), -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                u.Y = Map.SampleHeight(u.X, u.Z);
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
            }
            b.GarrisonedUnitIds.Clear();
        }

        public void SetStance(IReadOnlyList<int> unitIds, Stance stance)
        {
            for (int i = 0; i < unitIds.Count; i++)
                if (_unitById.TryGetValue(unitIds[i], out var u)) u.Stance = stance;
        }

        public void SetFormation(IReadOnlyList<int> unitIds, FormationKind form)
        {
            for (int i = 0; i < unitIds.Count; i++)
                if (_unitById.TryGetValue(unitIds[i], out var u)) u.Formation = form;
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
                u.DevourTargetUnitId = -1;
                u.GuardPos = new Vec2(u.X, u.Z);
                u.HasGuardPos = true;
                u.Order = new UnitOrder { Kind = OrderKind.Idle };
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

        public bool SetBuildingRallyPoint(int team, int buildingId, float x, float z)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Team != team || b.Hp <= 0f)
                return false;
            float gx = Math.Clamp(x, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            float gz = Math.Clamp(z, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
            b.HasRallyPoint = true;
            b.RallyPoint = new Vec2(gx, gz);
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

        public bool QueueUnit(int buildingId, UnitKind unitKind)
        {
            if (!_buildingById.TryGetValue(buildingId, out var b) || b.Hp <= 0f || !b.IsConstructed || b.Queue.Count >= 5)
                return false;
            var player = Players[b.Team];
            var uStats = GameData.GetUnit(unitKind);
            var bStats = GameData.GetBuilding(b.Kind);

            bool isTrainingSandbox = Config.Mode == GameMode.Training && b.Team == 0;

            bool trainable = false;
            for (int i = 0; i < bStats.TrainableUnits.Length; i++)
                if (bStats.TrainableUnits[i] == unitKind) { trainable = true; break; }
            if (!trainable) return false;
            if (!isTrainingSandbox && uStats.CivOnly.HasValue && uStats.CivOnly.Value != player.Civ) return false;
            if (!isTrainingSandbox && player.Age < uStats.AgeReq) return false;
            if (player.Population + uStats.PopCost > player.PopCap) return false;

            if (!isTrainingSandbox && HasDemonBarracks(b.Team) && (unitKind == UnitKind.Sohei || unitKind == UnitKind.UesugiYamabushi ||
                unitKind == UnitKind.HeroDzumamoto || unitKind == UnitKind.HeroShiro))
                return false;

            if (!isTrainingSandbox && uStats.IsAltarHero && HasActiveOrQueuedAltarHero(b.Team)) return false;
            if (!isTrainingSandbox && uStats.MaxCount > 0 && CountUnitsOfKind(b.Team, unitKind, true) >= uStats.MaxCount) return false;

            var cost = uStats.Cost;
            var mods = GameData.GetCiv(player.Civ).Modifiers;
            if (unitKind == UnitKind.Ashigaru)
                cost = new Resources(MathF.Round(cost.Wood * mods.AshigaruCostMultiplier), MathF.Round(cost.Food * mods.AshigaruCostMultiplier), MathF.Round(cost.Gold * mods.AshigaruCostMultiplier), MathF.Round(cost.Stone * mods.AshigaruCostMultiplier));
            if (unitKind == UnitKind.Shinobi || unitKind == UnitKind.IgaJonin)
                cost.Gold = MathF.Round(cost.Gold * mods.ShinobiCostMultiplier);

            if (!player.Resources.CanAfford(cost)) return false;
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
                TotalTime = def.ResearchTime,
            });
            return true;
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

            float bonus = 0f;
            foreach (var tid in player.ResearchedTechs) bonus += GameData.GetTech(tid).Effects.MarketRateBonus;
            float basePrice = kind == ResourceKind.Stone ? 130f : 100f;
            float shift = _marketTradesCount[(int)kind] * 3f;

            if (buy)
            {
                float goldCost = MathF.Max(25f, MathF.Round((basePrice * 1.25f + shift) * (1f - bonus)));
                if (player.Resources.Gold < goldCost) return false;
                player.Resources.Gold -= goldCost;
                player.Resources.Add(kind, 100f);
                _marketTradesCount[(int)kind] = Math.Min(30, _marketTradesCount[(int)kind] + 1);
                return true;
            }
            else
            {
                if (player.Resources.Get(kind) < 100f) return false;
                float goldGain = MathF.Max(20f, MathF.Round((basePrice * 0.72f - shift * 0.5f) * (1f + bonus)));
                player.Resources.Add(kind, -100f);
                player.Resources.Gold += goldGain;
                _marketTradesCount[(int)kind] = Math.Max(-20, _marketTradesCount[(int)kind] - 1);
                return true;
            }
        }

        // =========================================================================
        // PLAYERS, BUILDINGS & RESOURCES UPDATE
        // =========================================================================

        private void UpdatePlayersAndPassiveIncome(float dt)
        {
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

                float spiritMult = GameData.GetCiv(p.Civ).Modifiers.SpiritGenMultiplier;
                float marketGoldPerSec = 0f;
                foreach (var tid in p.ResearchedTechs)
                {
                    var ef = GameData.GetTech(tid).Effects;
                    spiritMult *= ef.SpiritGenMultiplier;
                    marketGoldPerSec += ef.MarketGoldPerSec;
                }
                if (p.Alignment >= 200f) spiritMult *= 1.25f;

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
                            if (u.Team == b.Team && u.Hp > 0f) { allyNear = true; break; }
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
                        if (u.Team == b.Team && u.Hp > 0f && u.Hp < u.MaxHp)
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
                        b.Queue.RemoveAt(0);
                        CompleteProductionItem(b, item);
                    }
                    else
                    {
                        b.Queue[0] = item;
                    }
                }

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

                        var target = FindNearestHostileUnit(b.X, b.Z, b.Team, range, minRange, true);
                        if (target != null)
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
                for (float rOff = 0f; rOff <= 2.4f && !foundSpawn; rOff += 0.8f)
                {
                    float r = baseDist + rOff;
                    for (int s = 0; s < 16; s++)
                    {
                        float a = baseAng + (s == 0 ? 0f : (s % 2 == 1 ? 1f : -1f) * ((s + 1) / 2) * (MathF.PI / 8f));
                        float cx = Math.Clamp(b.X + MathF.Cos(a) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        float cz = Math.Clamp(b.Z + MathF.Sin(a) * r, -MapData.MapHalf + 2f, MapData.MapHalf - 2f);
                        if (Nav.IsWorldWalkable(cx, cz) && IsSpotClearOfSolidBuildings(cx, cz, uRad + 0.25f))
                        {
                            sx = cx;
                            sz = cz;
                            foundSpawn = true;
                            break;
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
                {
                    spawned.IsAutoAcquireOrder = false;
                    spawned.GuardPos = b.RallyPoint;
                    spawned.HasGuardPos = true;
                    spawned.Order = new UnitOrder { Kind = OrderKind.Move, HasTargetPos = true, TargetPos = b.RallyPoint };
                    AssignUnitPath(spawned, b.RallyPoint.X, b.RallyPoint.Z, false);
                }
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
            int aliveCount = 0;
            int lastAlive = -1;
            for (int i = 0; i < _activeTeams.Length; i++)
            {
                int t = _activeTeams[i];
                if (Players[t].Defeated) continue;
                bool hasAny = false;
                for (int bi = 0; bi < Buildings.Count; bi++)
                    if (Buildings[bi].Team == t && Buildings[bi].Hp > 0f) { hasAny = true; break; }
                if (!hasAny)
                {
                    for (int ui = 0; ui < Units.Count; ui++)
                        if (Units[ui].Team == t && Units[ui].Hp > 0f) { hasAny = true; break; }
                }
                if (!hasAny) Players[t].Defeated = true;
                else { aliveCount++; lastAlive = t; }
            }
            if (aliveCount <= 1 && _activeTeams.Length > 1)
            {
                Winner = lastAlive;
                VictoryReason = "conquest";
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

        public int SandboxSpawnUnit(string unitKey, float x, float z, int team = 0)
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
            spawned.GuardPos = new Vec2(spawned.X, spawned.Z);
            spawned.HasGuardPos = true;
            spawned.IsAutoAcquireOrder = false;

            Players[team].Stats.UnitsTrained++;
            RecomputePopulation(team);
            Fog.Update(0f, Units, Buildings, true, SolarReveals);
            EmitEvent(SimEventType.UnitTrained, team, spawned.X, spawned.Y, spawned.Z, spawned.Id, EnumCodec.ToKey(uk));
            return spawned.Id;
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
                if (u.PossessingTargetId >= 0 && _unitById.TryGetValue(u.PossessingTargetId, out var pTgt) && pTgt.BeingPossessedById == u.Id)
                    pTgt.BeingPossessedById = -1;

                int uTeam = u.Team;
                _unitById.Remove(u.Id);
                _peasantAmbientTimers.Remove(u.Id);
                _peasantIdleTask.Remove(u.Id);
                Units.Remove(u);
                touchedTeams.Add(uTeam);
                removed++;
            }

            if (removed > 0)
            {
                _spatial.Rebuild(Units);
                foreach (int t in touchedTeams) RecomputePopulation(t);
                Fog.Update(0f, Units, Buildings, true, SolarReveals);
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

            for (int i = 0; i < Units.Count; i++)
            {
                var u = Units[i];
                if (u.Team != team || u.Hp <= 0f) continue;
                u.SmokeDashCooldown = 0f;
                u.WarCryCooldown = 0f;
                u.StealthCooldown = 0f;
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

        public bool AreTeamsHostile(int a, int b)
        {
            if (a == b) return false;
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
