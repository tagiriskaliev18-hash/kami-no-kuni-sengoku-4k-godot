using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public interface ISimCommandHost
    {
        GameConfig Config { get; }
        MapData Map { get; }
        int Tick { get; }
        float ElapsedSeconds { get; }
        int Winner { get; }
        float SunmoPeaceTimer { get; }
        PlayerState[] Players { get; }
        List<UnitEntity> Units { get; }
        List<BuildingEntity> Buildings { get; }
        List<ResourceNode> Resources { get; }
        List<AnimalEntity> Animals { get; }
        List<TreasureEntity> Treasures { get; }
        List<SacredSiteEntity> SacredSites { get; }

        bool CanPlaceBuilding(int team, BuildingKind kind, float x, float z, out string reason);
        void IssueMove(IReadOnlyList<int> unitIds, float x, float z, bool attackMove = false);
        void IssueMove(IReadOnlyList<int> unitIds, float x, float z, bool attackMove, bool queued);
        void IssueGather(IReadOnlyList<int> unitIds, int resourceId);
        void IssueGatherFarm(IReadOnlyList<int> unitIds, int farmId);
        void IssueHuntAnimal(IReadOnlyList<int> unitIds, int animalId);
        void IssueAttackUnit(IReadOnlyList<int> unitIds, int targetId);
        void IssueAttackBuilding(IReadOnlyList<int> unitIds, int targetId);
        BuildingEntity? IssueBuild(IReadOnlyList<int> unitIds, BuildingKind kind, float x, float z, float rotation = 0f);
        void IssueRepair(IReadOnlyList<int> unitIds, int buildingId);
        bool QueueUnit(int buildingId, UnitKind unitKind);
        bool QueueTech(int buildingId, TechId techId);
        bool QueueAgeUp(int buildingId, AgeTechId ageTechId);
        bool MarketTrade(int team, bool buy, ResourceKind kind);
        bool CastBrushPower(int team, BrushPowerId powerId, float x, float z);
        bool AreTeamsAllied(int a, int b);
        bool AreTeamsHostile(int a, int b);
    }

    public sealed class StrategicAi
    {
        private readonly struct DifficultyProfile
        {
            public readonly int VillagerCap;
            public readonly float WaveInterval;
            public readonly int WaveSize;
            public readonly float EcoMultiplier;
            public readonly int MaxMilitaryCap;
            public readonly float FirstWaveDelay;
            public readonly bool UseMicro;
            public readonly bool UseKiting;
            public readonly bool UseFlanking;
            public readonly bool UseMarket;
            public readonly bool HuntTreasures;

            public DifficultyProfile(int vCap, float wInt, int wSize, float eco, int mCap, float firstW,
                bool micro, bool kite, bool flank, bool market, bool treas)
            {
                VillagerCap = vCap; WaveInterval = wInt; WaveSize = wSize; EcoMultiplier = eco;
                MaxMilitaryCap = mCap; FirstWaveDelay = firstW; UseMicro = micro; UseKiting = kite;
                UseFlanking = flank; UseMarket = market; HuntTreasures = treas;
            }
        }

        private static readonly DifficultyProfile[] Profiles =
        {
            new(12, 105f, 6, 0.85f, 16, 115f, false, false, false, false, false),
            new(18, 68f, 9, 1.00f, 28, 82f, true, true, true, true, true),
            new(24, 46f, 12, 1.20f, 42, 58f, true, true, true, true, true),
        };

        private static readonly TechId[] TechPriority =
        {
            TechId.LumberIronHatchet, TechId.MillIrrigation, TechId.MiningIronPicks, TechId.DojoYariDrills,
            TechId.StrawSandals, TechId.HouseHearth, TechId.FarmSeedSelection,
            TechId.BambooForestry, TechId.Tamahagane, TechId.OyoroiArmor, TechId.YumiArchery, TechId.HouseTatami,
            TechId.TakedaSteeds, TechId.MiningGoldSluice, TechId.MillTerracePaddy, TechId.DojoKendoStance,
            TechId.ArcheryBambooFletching, TechId.ShrinePurification, TechId.MarketCaravans, TechId.TowerWatchfire, TechId.TcVillageWatch,
            TechId.Bushido, TechId.ForgeFoldedSteel, TechId.ShintoBlessing, TechId.StableBarding, TechId.ArcheryFireArrows,
            TechId.LumberSawmill, TechId.MillWaterwheel, TechId.MiningQuarryChisels, TechId.StoneBase, TechId.CastleArchers,
            TechId.NinjaArts, TechId.MarketZaGuilds, TechId.TowerStoneBase, TechId.TcClanBanner,
            TechId.TeppoDrills, TechId.ForgeToseiGusoku, TechId.DojoMasterSwordsmen, TechId.StableShockCharge,
            TechId.CastleSiegeEngineers, TechId.ShrineCelestialGrace, TechId.MarketShogunMint, TechId.TowerMatchlockPosts,
            TechId.LumberCedarGuild, TechId.MiningDeepShafts, TechId.TcImperialEdict,
        };

        public static float GetDifficultyEcoMultiplier(DifficultyLevel diff) => Profiles[(int)diff].EcoMultiplier;

        private readonly int _team;
        private readonly DifficultyLevel _difficulty;
        private readonly DifficultyProfile _profile;
        private const float TickInterval = 1.05f;
        private float _accumTime;
        private float _lastWaveTime;
        private float _lastTreasureRaidTime;
        private int _waveCounter;
        private float _buildOffsetAngle;

        // Reusable zero-GC scratch lists
        private readonly List<UnitEntity> _myUnits = new(64);
        private readonly List<UnitEntity> _villagers = new(32);
        private readonly List<UnitEntity> _military = new(64);
        private readonly List<BuildingEntity> _myBuildings = new(32);
        private readonly List<UnitEntity> _hostileUnits = new(128);
        private readonly List<UnitEntity> _enemyUnits = new(128);
        private readonly List<BuildingEntity> _enemyBuildings = new(64);
        private readonly List<int> _idScratch = new(64);
        private readonly List<int> _flankIds = new(32);
        private readonly List<int> _mainIds = new(64);
        private readonly int[] _singleId = new int[1];

        public StrategicAi(int team, DifficultyLevel difficulty)
        {
            _team = team;
            _difficulty = difficulty;
            _profile = Profiles[(int)difficulty];
            _accumTime = (team % 4) * 0.26f;
        }

        public void Update(float dt, ISimCommandHost sim)
        {
            _accumTime += dt;
            if (_accumTime < TickInterval) return;
            _accumTime %= TickInterval;

            var player = sim.Players[_team];
            if (player == null || player.Defeated || sim.Winner >= 0) return;

            _myUnits.Clear();
            _villagers.Clear();
            _military.Clear();
            _hostileUnits.Clear();
            _enemyUnits.Clear();
            _myBuildings.Clear();
            _enemyBuildings.Clear();

            var allUnits = sim.Units;
            for (int i = 0; i < allUnits.Count; i++)
            {
                var u = allUnits[i];
                if (u.Hp <= 0f || u.GarrisonedInId >= 0) continue;
                if (u.Team == _team)
                {
                    _myUnits.Add(u);
                    if (u.Kind == UnitKind.Villager) _villagers.Add(u);
                    else _military.Add(u);
                }
                else if (sim.AreTeamsHostile(_team, u.Team))
                {
                    if (RtsSimulation.IsTrojanDisguised(u)) continue;
                    _hostileUnits.Add(u);
                    if (TeamConstants.IsPlayableTeam(u.Team)) _enemyUnits.Add(u);
                }
            }

            var allBldgs = sim.Buildings;
            BuildingEntity? tc = null;
            for (int i = 0; i < allBldgs.Count; i++)
            {
                var b = allBldgs[i];
                if (b.Hp <= 0f) continue;
                if (b.Team == _team)
                {
                    _myBuildings.Add(b);
                    if (b.Kind == BuildingKind.TownCenter && b.IsConstructed && tc == null) tc = b;
                }
                else if (TeamConstants.IsPlayableTeam(b.Team) && sim.AreTeamsHostile(_team, b.Team))
                {
                    _enemyBuildings.Add(b);
                }
            }
            if (tc == null && _myBuildings.Count > 0) tc = _myBuildings[0];

            var map = sim.Map;
            Vec2 basePos = tc != null
                ? new Vec2(tc.X, tc.Z)
                : (TeamConstants.IsPlayableTeam(_team) && map.HasPlayerBase[_team] ? map.PlayerBases[_team] : map.AiBase);

            Vec2 primaryEnemyBase = PickPrimaryEnemyTargetPos(basePos, map);
            bool inSunmoPeace = sim.SunmoPeaceTimer > 0f;

            bool underThreat = !inSunmoPeace && HandleDefense(sim, basePos);
            if (!inSunmoPeace && _profile.UseMicro) HandleTacticalMicro(sim, basePos);
            if (!inSunmoPeace) HandleBrushPowers(sim, player);
            if (_profile.UseMarket) HandleMarketBalancing(sim, player);
            HandleAgesAndTechs(sim, player);
            HandleVillagerTraining(sim, player);
            HandleBuildingConstruction(sim, player, basePos, primaryEnemyBase);
            HandleVillagers(sim, player, basePos);
            HandleMilitaryTraining(sim, player);
            if (!underThreat && !inSunmoPeace) HandleSacredToriiCapture(sim, basePos);
            if (!underThreat && _profile.HuntTreasures) HandleTreasureHunting(sim, basePos);
            if (!underThreat && !inSunmoPeace) HandleAttackWaves(sim, map, basePos, primaryEnemyBase);
        }

        private float _lastToriiRaidTime = -20f;
        private void HandleSacredToriiCapture(ISimCommandHost sim, Vec2 basePos)
        {
            if (sim.Config.Mode == GameMode.Training) return;
            var sites = sim.SacredSites;
            if (sites == null || sites.Count == 0) return;
            if (sim.ElapsedSeconds - _lastToriiRaidTime < 14f) return;

            SacredSiteEntity? targetSite = null;
            float bestScore = float.NegativeInfinity;
            for (int i = 0; i < sites.Count; i++)
            {
                var s = sites[i];
                if (s.OwnerTeam >= 0 && sim.AreTeamsAllied(_team, s.OwnerTeam) && !s.Contested) continue;
                float d = Hypot(s.X - basePos.X, s.Z - basePos.Z);
                // High priority to contest/recapture enemy-held Torii sites!
                float prio = (s.OwnerTeam >= 0 && !sim.AreTeamsAllied(_team, s.OwnerTeam)) ? 70f : (s.Contested ? 55f : 35f);
                float score = prio - d * 0.65f;
                if (score > bestScore) { bestScore = score; targetSite = s; }
            }
            if (targetSite == null) return;

            _idScratch.Clear();
            int want = targetSite.OwnerTeam >= 0 ? 5 : 3;
            for (int i = 0; i < _military.Count && _idScratch.Count < want; i++)
            {
                var u = _military[i];
                if (u.Order.Kind != OrderKind.Idle && u.Order.Kind != OrderKind.Patrol) continue;
                _idScratch.Add(u.Id);
            }
            if (_idScratch.Count >= 2)
            {
                _lastToriiRaidTime = sim.ElapsedSeconds;
                sim.IssueMove(_idScratch, targetSite.X, targetSite.Z, true);
            }
        }

        private Vec2 PickPrimaryEnemyTargetPos(Vec2 basePos, MapData map)
        {
            Vec2 best = map.PlayerBase;
            float bestDist = float.PositiveInfinity;
            bool foundTc = false;
            for (int i = 0; i < _enemyBuildings.Count; i++)
            {
                var eb = _enemyBuildings[i];
                if (eb.Kind != BuildingKind.TownCenter) continue;
                float d = Hypot(eb.X - basePos.X, eb.Z - basePos.Z);
                if (d < bestDist) { bestDist = d; best = new Vec2(eb.X, eb.Z); foundTc = true; }
            }
            if (foundTc) return best;
            for (int i = 0; i < _enemyBuildings.Count; i++)
            {
                var eb = _enemyBuildings[i];
                float d = Hypot(eb.X - basePos.X, eb.Z - basePos.Z);
                if (d < bestDist) { bestDist = d; best = new Vec2(eb.X, eb.Z); }
            }
            if (!float.IsInfinity(bestDist)) return best;
            if (_enemyUnits.Count > 0) return new Vec2(_enemyUnits[0].X, _enemyUnits[0].Z);
            return map.PlayerBase;
        }

        private bool HandleDefense(ISimCommandHost sim, Vec2 basePos)
        {
            UnitEntity? threatTarget = null;
            float bestScore = float.NegativeInfinity;

            for (int i = 0; i < _hostileUnits.Count; i++)
            {
                var eu = _hostileUnits[i];
                float minDist = Hypot(eu.X - basePos.X, eu.Z - basePos.Z);
                for (int j = 0; j < _myBuildings.Count; j++)
                {
                    float dB = Hypot(eu.X - _myBuildings[j].X, eu.Z - _myBuildings[j].Z);
                    if (dB < minDist) minDist = dB;
                }
                if (minDist < 24f)
                {
                    float baseVal = eu.Kind == UnitKind.Ozutsu ? 60f : eu.Kind == UnitKind.Daimyo ? 40f : eu.Kind == UnitKind.Cavalry ? 28f : 18f;
                    float score = baseVal + (1f - eu.Hp / MathF.Max(1f, eu.MaxHp)) * 20f - minDist * 1.4f;
                    if (score > bestScore) { bestScore = score; threatTarget = eu; }
                }
            }

            // Pull endangered villagers away
            for (int i = 0; i < _villagers.Count; i++)
            {
                var v = _villagers[i];
                if (v.Hp >= v.MaxHp * 0.85f) continue;
                UnitEntity? danger = null;
                for (int j = 0; j < _hostileUnits.Count; j++)
                {
                    var eu = _hostileUnits[j];
                    if (eu.Kind != UnitKind.Villager && Hypot(eu.X - v.X, eu.Z - v.Z) < 7.5f) { danger = eu; break; }
                }
                if (danger != null)
                {
                    float dx = basePos.X - danger.X;
                    float dz = basePos.Z - danger.Z;
                    float len = MathF.Max(1f, Hypot(dx, dz));
                    _singleId[0] = v.Id;
                    sim.IssueMove(_singleId, basePos.X + (dx / len) * 2.5f, basePos.Z + (dz / len) * 2.5f, false);
                }
            }

            if (threatTarget == null) return false;

            _idScratch.Clear();
            for (int i = 0; i < _military.Count; i++)
            {
                var m = _military[i];
                if (m.Order.Kind == OrderKind.Idle || m.Order.Kind == OrderKind.Patrol || Hypot(m.X - basePos.X, m.Z - basePos.Z) < 38f)
                    _idScratch.Add(m.Id);
            }
            if (_idScratch.Count > 0) sim.IssueAttackUnit(_idScratch, threatTarget.Id);
            return true;
        }

        private void HandleTacticalMicro(ISimCommandHost sim, Vec2 basePos)
        {
            if (_hostileUnits.Count == 0 && _enemyBuildings.Count == 0) return;

            Vec2 healAnchor = basePos;
            for (int i = 0; i < _myBuildings.Count; i++)
            {
                if (_myBuildings[i].Kind == BuildingKind.Shrine && _myBuildings[i].IsConstructed)
                {
                    healAnchor = new Vec2(_myBuildings[i].X, _myBuildings[i].Z);
                    break;
                }
            }

            for (int i = 0; i < _military.Count; i++)
            {
                var u = _military[i];
                var stats = GameData.GetUnit(u.Kind);

                // Retreat critically wounded elites
                if ((u.Kind == UnitKind.Daimyo || u.Kind == UnitKind.Sohei || u.Kind == UnitKind.Cavalry) && u.Hp < u.MaxHp * 0.26f)
                {
                    if (Hypot(u.X - healAnchor.X, u.Z - healAnchor.Z) > 9f && u.Order.Kind != OrderKind.Move)
                    {
                        _singleId[0] = u.Id;
                        sim.IssueMove(_singleId, healAnchor.X, healAnchor.Z, false);
                        continue;
                    }
                }

                // Ranged kiting
                if (_profile.UseKiting && (u.Kind == UnitKind.Yumi || u.Kind == UnitKind.Teppo) && u.AttackCooldown > 0.35f)
                {
                    UnitEntity? closeMelee = null;
                    for (int j = 0; j < _hostileUnits.Count; j++)
                    {
                        var eu = _hostileUnits[j];
                        if (GameData.GetUnit(eu.Kind).ProjectileKind == ProjectileKind.None && eu.Kind != UnitKind.Villager &&
                            Hypot(eu.X - u.X, eu.Z - u.Z) < 4.2f)
                        {
                            closeMelee = eu;
                            break;
                        }
                    }
                    if (closeMelee != null)
                    {
                        float ax = u.X - closeMelee.X;
                        float az = u.Z - closeMelee.Z;
                        float len = MathF.Max(1f, Hypot(ax, az));
                        _singleId[0] = u.Id;
                        sim.IssueMove(_singleId, u.X + (ax / len) * 5.2f, u.Z + (az / len) * 5.2f, false);
                        continue;
                    }
                }

                // Ozutsu prioritizes fortifications
                if (u.Kind == UnitKind.Ozutsu)
                {
                    BuildingEntity? bestBldg = null;
                    float bestScore = float.NegativeInfinity;
                    for (int j = 0; j < _enemyBuildings.Count; j++)
                    {
                        var eb = _enemyBuildings[j];
                        float d = Hypot(eb.X - u.X, eb.Z - u.Z);
                        if (d <= stats.Range + 7f)
                        {
                            float prio = eb.Kind == BuildingKind.Castle ? 95f : eb.Kind == BuildingKind.WatchTower ? 85f : eb.Kind == BuildingKind.TownCenter ? 75f : 40f;
                            float sc = prio - d * 1.6f;
                            if (sc > bestScore) { bestScore = sc; bestBldg = eb; }
                        }
                    }
                    if (bestBldg != null && (u.Order.Kind != OrderKind.AttackBuilding || u.Order.TargetId != bestBldg.Id))
                    {
                        _singleId[0] = u.Id;
                        sim.IssueAttackBuilding(_singleId, bestBldg.Id);
                        continue;
                    }
                }

                // Focus-fire high-value targets for ranged/skirmishers
                if ((u.Kind == UnitKind.Yumi || u.Kind == UnitKind.Teppo || u.Kind == UnitKind.Shinobi) &&
                    (u.Order.Kind == OrderKind.AttackMove || u.Order.Kind == OrderKind.AttackUnit))
                {
                    UnitEntity? bestEnemy = null;
                    float bestPrio = float.NegativeInfinity;
                    float scanRange = stats.Range + 4.0f;
                    for (int j = 0; j < _hostileUnits.Count; j++)
                    {
                        var eu = _hostileUnits[j];
                        float d = Hypot(eu.X - u.X, eu.Z - u.Z);
                        if (d > scanRange) continue;
                        float tv = eu.Kind == UnitKind.Ozutsu ? 48f : eu.Kind == UnitKind.Sohei ? 42f :
                            (eu.Kind == UnitKind.Teppo || eu.Kind == UnitKind.Yumi) ? 34f : eu.Kind == UnitKind.Daimyo ? 32f : 20f;
                        float prio = tv + (1f - eu.Hp / MathF.Max(1f, eu.MaxHp)) * 28f - d * 1.1f;
                        if (prio > bestPrio) { bestPrio = prio; bestEnemy = eu; }
                    }
                    if (bestEnemy != null && u.Order.TargetId != bestEnemy.Id)
                    {
                        _singleId[0] = u.Id;
                        sim.IssueAttackUnit(_singleId, bestEnemy.Id);
                    }
                }
            }
        }

        private void HandleMarketBalancing(ISimCommandHost sim, PlayerState player)
        {
            bool hasMarket = false;
            for (int i = 0; i < _myBuildings.Count; i++)
                if (_myBuildings[i].Kind == BuildingKind.Market && _myBuildings[i].IsConstructed) { hasMarket = true; break; }
            if (!hasMarket) return;

            // Emergency 0-villager recovery: buy Food or liquidate surplus Wood/Stone so TC can train a villager!
            if (_villagers.Count == 0 && player.Resources.Food < 50f)
            {
                if (sim.MarketTrade(_team, true, ResourceKind.Food)) return;
                if (player.Resources.Wood >= 100f && sim.MarketTrade(_team, false, ResourceKind.Wood)) return;
                if (player.Resources.Stone >= 100f && sim.MarketTrade(_team, false, ResourceKind.Stone)) return;
                return;
            }

            var nextAge = GameData.GetNextAgeTech(player.Age);
            float woodKeep = MathF.Max(950f, (nextAge?.Cost.Wood ?? 0f) + 250f);
            float foodKeep = MathF.Max(1050f, (nextAge?.Cost.Food ?? 0f) + 300f);
            float stoneKeep = MathF.Max(900f, (nextAge?.Cost.Stone ?? 0f) + 250f);
            float goldNeed = MathF.Max(350f, nextAge?.Cost.Gold ?? 350f);

            if (player.Resources.Wood > woodKeep && player.Resources.Gold < goldNeed) { sim.MarketTrade(_team, false, ResourceKind.Wood); return; }
            if (player.Resources.Food > foodKeep && player.Resources.Gold < goldNeed) { sim.MarketTrade(_team, false, ResourceKind.Food); return; }
            if (player.Resources.Stone > stoneKeep && player.Resources.Gold < goldNeed) { sim.MarketTrade(_team, false, ResourceKind.Stone); return; }

            if (player.Resources.Gold > goldNeed + 450f)
            {
                if (player.Resources.Wood < 180f) sim.MarketTrade(_team, true, ResourceKind.Wood);
                else if (player.Resources.Food < 220f) sim.MarketTrade(_team, true, ResourceKind.Food);
                else if (player.Age >= 2 && player.Resources.Stone < MathF.Max(200f, nextAge?.Cost.Stone ?? 200f))
                    sim.MarketTrade(_team, true, ResourceKind.Stone);
            }
        }

        private void HandleBrushPowers(ISimCommandHost sim, PlayerState player)
        {
            var thunder = GameData.GetBrush(BrushPowerId.Thunder);
            if (player.Spirit >= thunder.SpiritCost && player.BrushCooldowns[(int)BrushPowerId.Thunder] <= 0f)
            {
                float bestVal = 2.6f;
                float bestX = 0f, bestZ = 0f;
                bool found = false;
                for (int i = 0; i < _enemyUnits.Count; i++)
                {
                    var eu = _enemyUnits[i];
                    bool nearFriendly = false;
                    for (int f = 0; f < _myUnits.Count; f++)
                        if (Hypot(_myUnits[f].X - eu.X, _myUnits[f].Z - eu.Z) <= 20f) { nearFriendly = true; break; }
                    if (!nearFriendly) continue;

                    float val = 0f, sx = 0f, sz = 0f;
                    int cnt = 0;
                    for (int j = 0; j < _enemyUnits.Count; j++)
                    {
                        var o = _enemyUnits[j];
                        if (Hypot(o.X - eu.X, o.Z - eu.Z) <= 7.5f)
                        {
                            val += (o.Kind == UnitKind.Ozutsu || o.Kind == UnitKind.Daimyo) ? 2.0f : (o.Kind == UnitKind.Teppo || o.Kind == UnitKind.Yumi) ? 1.3f : 1.0f;
                            sx += o.X; sz += o.Z; cnt++;
                        }
                    }
                    if (val > bestVal && cnt > 0)
                    {
                        bestVal = val; bestX = sx / cnt; bestZ = sz / cnt; found = true;
                    }
                }
                if (found && sim.CastBrushPower(_team, BrushPowerId.Thunder, bestX, bestZ)) return;
            }

            var bloom = GameData.GetBrush(BrushPowerId.Bloom);
            if (player.Spirit >= bloom.SpiritCost && player.BrushCooldowns[(int)BrushPowerId.Bloom] <= 0f)
            {
                for (int i = 0; i < _myUnits.Count; i++)
                {
                    var wu = _myUnits[i];
                    if (wu.Hp >= wu.MaxHp * 0.72f) continue;
                    float sx = 0f, sz = 0f;
                    int cnt = 0;
                    for (int j = 0; j < _myUnits.Count; j++)
                    {
                        var o = _myUnits[j];
                        if (o.Hp < o.MaxHp * 0.72f && Hypot(o.X - wu.X, o.Z - wu.Z) <= 10f)
                        {
                            sx += o.X; sz += o.Z; cnt++;
                        }
                    }
                    if (cnt >= 3 && sim.CastBrushPower(_team, BrushPowerId.Bloom, sx / cnt, sz / cnt)) return;
                }
            }

            var gale = GameData.GetBrush(BrushPowerId.Gale);
            if (player.Spirit >= gale.SpiritCost && player.BrushCooldowns[(int)BrushPowerId.Gale] <= 0f)
            {
                float sx = 0f, sz = 0f;
                int cnt = 0;
                for (int i = 0; i < _military.Count; i++)
                {
                    var u = _military[i];
                    if (u.Order.Kind != OrderKind.AttackUnit && u.Order.Kind != OrderKind.AttackBuilding && u.Order.Kind != OrderKind.AttackMove) continue;
                    for (int j = 0; j < _enemyUnits.Count; j++)
                    {
                        if (Hypot(_enemyUnits[j].X - u.X, _enemyUnits[j].Z - u.Z) <= 11.5f)
                        {
                            sx += u.X; sz += u.Z; cnt++; break;
                        }
                    }
                }
                if (cnt >= 4) sim.CastBrushPower(_team, BrushPowerId.Gale, sx / cnt, sz / cnt);
            }
        }

        private void HandleAgesAndTechs(ISimCommandHost sim, PlayerState player)
        {
            BuildingEntity? tc = null;
            for (int i = 0; i < _myBuildings.Count; i++)
                if (_myBuildings[i].Kind == BuildingKind.TownCenter && _myBuildings[i].IsConstructed) { tc = _myBuildings[i]; break; }

            if (tc != null && tc.Queue.Count == 0 && player.AgeUpInProgress == 0)
            {
                var nextAge = GameData.GetNextAgeTech(player.Age);
                int minVills = player.Age == 1 ? 6 : 8;
                if (nextAge != null && _villagers.Count >= minVills && player.Population >= nextAge.MinPopulation &&
                    player.Resources.CanAfford(nextAge.Cost))
                {
                    sim.QueueAgeUp(tc.Id, nextAge.Id);
                }
            }

            for (int ti = 0; ti < TechPriority.Length; ti++)
            {
                var techId = TechPriority[ti];
                if (player.ResearchedTechs.Contains(techId) || player.TechsInProgress.Contains(techId)) continue;
                var def = GameData.GetTech(techId);
                if (player.Age < def.AgeReq) continue;
                if (def.Prereq.HasValue && !player.ResearchedTechs.Contains(def.Prereq.Value)) continue;
                if (techId == TechId.StrawSandals && player.Age == 1 && _villagers.Count < 7) continue;
                if (!player.Resources.CanAfford(def.Cost)) continue;

                for (int bi = 0; bi < _myBuildings.Count; bi++)
                {
                    var b = _myBuildings[bi];
                    if (b.Kind == def.ResearchedAt && b.IsConstructed && b.Queue.Count < 2)
                    {
                        sim.QueueTech(b.Id, techId);
                        return;
                    }
                }
            }
        }

        private void HandleVillagerTraining(ISimCommandHost sim, PlayerState player)
        {
            if (_villagers.Count >= _profile.VillagerCap || player.Population >= player.PopCap) return;
            if (player.Resources.Food < GameData.GetUnit(UnitKind.Villager).Cost.Food) return;

            var nextAge = GameData.GetNextAgeTech(player.Age);
            if (nextAge != null && player.AgeUpInProgress == 0 && _villagers.Count >= (player.Age == 1 ? 6 : 8) &&
                player.Population >= nextAge.MinPopulation && player.Resources.CanAfford(nextAge.Cost))
                return;

            for (int i = 0; i < _myBuildings.Count; i++)
            {
                var b = _myBuildings[i];
                if (b.Kind == BuildingKind.TownCenter && b.IsConstructed && b.Queue.Count < 2)
                {
                    sim.QueueUnit(b.Id, UnitKind.Villager);
                    return;
                }
            }
        }

        private int CountBuildings(BuildingKind kind)
        {
            int c = 0;
            for (int i = 0; i < _myBuildings.Count; i++)
                if (_myBuildings[i].Kind == kind) c++;
            return c;
        }

        private void HandleBuildingConstruction(ISimCommandHost sim, PlayerState player, Vec2 basePos, Vec2 primaryEnemyBase)
        {
            // Assign idle builders to unfinished structures
            for (int i = 0; i < _myBuildings.Count; i++)
            {
                var ub = _myBuildings[i];
                if (ub.IsConstructed) continue;
                bool hasBuilder = false;
                for (int v = 0; v < _villagers.Count; v++)
                {
                    var ord = _villagers[v].Order;
                    if ((ord.Kind == OrderKind.Build || ord.Kind == OrderKind.Repair) && ord.TargetId == ub.Id) { hasBuilder = true; break; }
                }
                if (!hasBuilder && _villagers.Count > 0)
                {
                    var builder = PickBestBuilder(ub.X, ub.Z);
                    if (builder != null) { _singleId[0] = builder.Id; sim.IssueRepair(_singleId, ub.Id); }
                }
            }

            if (_villagers.Count == 0) return;

            var nextAge = GameData.GetNextAgeTech(player.Age);
            bool housesUnderWay = false;
            for (int i = 0; i < _myBuildings.Count; i++)
                if (_myBuildings[i].Kind == BuildingKind.House && !_myBuildings[i].IsConstructed) { housesUnderWay = true; break; }
            bool needPopForAge = nextAge != null && player.PopCap < Math.Min(player.MaxPopCap, nextAge.MinPopulation + 3);

            if ((player.Population >= player.PopCap - 3 || needPopForAge) && player.PopCap < player.MaxPopCap &&
                !housesUnderWay && player.Resources.CanAfford(GameData.GetBuilding(BuildingKind.House).Cost))
            {
                if (TryBuildNear(sim, basePos, BuildingKind.House, 8f, 19f)) return;
            }

            int desiredLumber = player.Age >= 3 ? 2 : 1;
            if (CountBuildings(BuildingKind.LumberCamp) < desiredLumber && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.LumberCamp).Cost.Wood)
            {
                var tree = FindNearestResource(sim.Resources, basePos, ResourceKind.Wood, false);
                if (tree != null && TryBuildNear(sim, new Vec2(tree.X, tree.Z), BuildingKind.LumberCamp, 3.5f, 8.5f)) return;
            }

            if (CountBuildings(BuildingKind.Mill) == 0 && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Mill).Cost.Wood)
            {
                var berry = FindNearestResource(sim.Resources, basePos, ResourceKind.Food, false);
                Vec2 anchor = berry != null ? new Vec2(berry.X, berry.Z) : basePos;
                if (TryBuildNear(sim, anchor, BuildingKind.Mill, 3.5f, 9.5f)) return;
            }

            int desiredDojos = player.Age >= 3 && _difficulty != DifficultyLevel.Easy ? 2 : 1;
            if (CountBuildings(BuildingKind.Dojo) < desiredDojos && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Dojo).Cost.Wood)
            {
                if (TryBuildNear(sim, basePos, BuildingKind.Dojo, 10f, 19f)) return;
            }

            int desiredMining = player.Age >= 2 ? 2 : 1;
            if (CountBuildings(BuildingKind.MiningCamp) < desiredMining && _villagers.Count >= 6 &&
                player.Resources.Wood >= GameData.GetBuilding(BuildingKind.MiningCamp).Cost.Wood)
            {
                ResourceKind tk = CountBuildings(BuildingKind.MiningCamp) == 0 ? ResourceKind.Gold : ResourceKind.Stone;
                var mine = FindNearestResource(sim.Resources, basePos, tk, false);
                if (mine != null && TryBuildNear(sim, new Vec2(mine.X, mine.Z), BuildingKind.MiningCamp, 3.5f, 8.5f)) return;
            }

            int activeFarms = 0;
            BuildingEntity? mill = null;
            for (int i = 0; i < _myBuildings.Count; i++)
            {
                if (_myBuildings[i].Kind == BuildingKind.Farm && _myBuildings[i].FoodRemaining > 0f) activeFarms++;
                if (_myBuildings[i].Kind == BuildingKind.Mill && _myBuildings[i].IsConstructed && mill == null) mill = _myBuildings[i];
            }
            int nearbyBerries = 0;
            for (int i = 0; i < sim.Resources.Count; i++)
            {
                var r = sim.Resources[i];
                if (!r.Depleted && r.ResourceKind == ResourceKind.Food && Hypot(r.X - basePos.X, r.Z - basePos.Z) < 28f) nearbyBerries++;
            }
            int desiredFarms = nearbyBerries == 0 ? Math.Min(7, (int)MathF.Ceiling(_villagers.Count * 0.42f)) : 3;
            float farmWood = MathF.Round(GameData.GetBuilding(BuildingKind.Farm).Cost.Wood * GameData.GetCiv(player.Civ).Modifiers.FarmCostMultiplier);
            if (activeFarms < desiredFarms && _villagers.Count >= 6 && player.Resources.Wood >= farmWood + 25f)
            {
                Vec2 farmAnchor = mill != null ? new Vec2(mill.X, mill.Z) : basePos;
                if (TryBuildNear(sim, farmAnchor, BuildingKind.Farm, 4.5f, 11.5f)) return;
            }

            if (player.Age >= 2)
            {
                if (CountBuildings(BuildingKind.Archery) == 0 && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Archery).Cost.Wood)
                    if (TryBuildNear(sim, basePos, BuildingKind.Archery, 11f, 20f)) return;
                if (CountBuildings(BuildingKind.Forge) == 0 && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Forge).Cost.Wood)
                    if (TryBuildNear(sim, basePos, BuildingKind.Forge, 9f, 17f)) return;
                if (CountBuildings(BuildingKind.Stable) == 0 && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Stable).Cost.Wood)
                    if (TryBuildNear(sim, basePos, BuildingKind.Stable, 12f, 21f)) return;
                if (CountBuildings(BuildingKind.Shrine) == 0 && player.Resources.CanAfford(GameData.GetBuilding(BuildingKind.Shrine).Cost))
                    if (TryBuildNear(sim, basePos, BuildingKind.Shrine, 9f, 18f)) return;
                if (_profile.UseMarket && CountBuildings(BuildingKind.Market) == 0 && player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Market).Cost.Wood)
                    if (TryBuildNear(sim, basePos, BuildingKind.Market, 11f, 22f)) return;

                int desiredTowers = _difficulty == DifficultyLevel.Hard ? 3 : _difficulty == DifficultyLevel.Normal ? 2 : 1;
                int towerCount = CountBuildings(BuildingKind.WatchTower);
                if (towerCount < desiredTowers && player.Resources.CanAfford(GameData.GetBuilding(BuildingKind.WatchTower).Cost))
                {
                    float tf = 0.16f + towerCount * 0.05f;
                    var fwd = new Vec2(basePos.X + (primaryEnemyBase.X - basePos.X) * tf, basePos.Z + (primaryEnemyBase.Z - basePos.Z) * tf);
                    if (TryBuildNear(sim, fwd, BuildingKind.WatchTower, 3f, 12f)) return;
                }
            }

            if (player.Age >= 3)
            {
                if (CountBuildings(BuildingKind.SiegeWorkshop) == 0 && player.Resources.CanAfford(GameData.GetBuilding(BuildingKind.SiegeWorkshop).Cost))
                {
                    var swAnchor = new Vec2(basePos.X + (primaryEnemyBase.X - basePos.X) * 0.14f, basePos.Z + (primaryEnemyBase.Z - basePos.Z) * 0.14f);
                    if (TryBuildNear(sim, swAnchor, BuildingKind.SiegeWorkshop, 5f, 16f)) return;
                }
                if (CountBuildings(BuildingKind.Castle) == 0 && player.Resources.Stone >= GameData.GetBuilding(BuildingKind.Castle).Cost.Stone)
                {
                    var anchor = new Vec2(basePos.X + (primaryEnemyBase.X - basePos.X) * 0.16f, basePos.Z + (primaryEnemyBase.Z - basePos.Z) * 0.16f);
                    if (TryBuildNear(sim, anchor, BuildingKind.Castle, 4f, 14f)) return;
                }
                if (_difficulty == DifficultyLevel.Hard && CountBuildings(BuildingKind.Archery) < 2 &&
                    player.Resources.Wood >= GameData.GetBuilding(BuildingKind.Archery).Cost.Wood + 120f)
                {
                    TryBuildNear(sim, basePos, BuildingKind.Archery, 12f, 22f);
                }
            }
        }

        private void HandleVillagers(ISimCommandHost sim, PlayerState player, Vec2 basePos)
        {
            // Repair critical fortifications
            BuildingEntity? damaged = null;
            for (int i = 0; i < _myBuildings.Count; i++)
            {
                var b = _myBuildings[i];
                if (!b.IsConstructed) continue;
                if ((b.Kind == BuildingKind.TownCenter || b.Kind == BuildingKind.Castle || b.Kind == BuildingKind.WatchTower) && b.Hp < b.MaxHp * 0.85f)
                {
                    bool hasRep = false;
                    for (int v = 0; v < _villagers.Count; v++)
                    {
                        var o = _villagers[v].Order;
                        if ((o.Kind == OrderKind.Repair || o.Kind == OrderKind.Build) && o.TargetId == b.Id) { hasRep = true; break; }
                    }
                    if (!hasRep)
                    {
                        var helper = PickBestBuilder(b.X, b.Z);
                        if (helper != null && Hypot(helper.X - b.X, helper.Z - b.Z) < 26f)
                        {
                            _singleId[0] = helper.Id;
                            sim.IssueRepair(_singleId, b.Id);
                        }
                    }
                }
                if (damaged == null && b.Hp < b.MaxHp * 0.78f) damaged = b;
            }

            Span<int> counts = stackalloc int[4];
            int idleCount = 0;
            for (int i = 0; i < _villagers.Count; i++)
            {
                var v = _villagers[i];
                if (v.Order.Kind == OrderKind.Idle) { idleCount++; continue; }
                if (v.Order.Kind == OrderKind.Gather || v.Order.Kind == OrderKind.ReturnResource)
                {
                    if (v.HasCarryKind) counts[(int)v.CarryKind]++;
                    else if (v.HasTargetGatherKind) counts[(int)v.TargetGatherKind]++;
                    else counts[(int)ResourceKind.Food]++;
                }
            }
            if (idleCount == 0) return;

            float foodT = player.Age == 1 ? 0.46f : player.Age == 2 ? 0.36f : 0.30f;
            float woodT = player.Age == 1 ? 0.38f : player.Age == 2 ? 0.30f : 0.24f;
            float goldT = player.Age == 1 ? 0.10f : player.Age == 2 ? 0.22f : 0.30f;
            float stoneT = player.Age == 1 ? 0.06f : player.Age == 2 ? 0.12f : 0.16f;
            if (player.Resources.Food < 140f) foodT += 0.14f;
            if (player.Resources.Wood < 130f) woodT += 0.14f;
            if (player.Age >= 2 && player.Resources.Gold < 120f) goldT += 0.14f;
            if (player.Age >= 2 && player.Resources.Stone < 180f) stoneT += 0.10f;
            float sumW = foodT + woodT + goldT + stoneT;
            Span<float> targets = stackalloc float[4];
            targets[(int)ResourceKind.Wood] = woodT / sumW;
            targets[(int)ResourceKind.Food] = foodT / sumW;
            targets[(int)ResourceKind.Gold] = goldT / sumW;
            targets[(int)ResourceKind.Stone] = stoneT / sumW;

            Span<ResourceKind> order = stackalloc ResourceKind[4];
            for (int i = 0; i < _villagers.Count; i++)
            {
                var v = _villagers[i];
                if (v.Order.Kind != OrderKind.Idle) continue;
                if (damaged != null && v.Hp > 15f && Hypot(v.X - damaged.X, v.Z - damaged.Z) < 22f)
                {
                    _singleId[0] = v.Id;
                    sim.IssueRepair(_singleId, damaged.Id);
                    continue;
                }

                float totalAssigned = counts[0] + counts[1] + counts[2] + counts[3] + 1f;
                order[0] = ResourceKind.Food; order[1] = ResourceKind.Wood; order[2] = ResourceKind.Gold; order[3] = ResourceKind.Stone;
                // Insertion sort by gap descending (4 elements)
                for (int a = 1; a < 4; a++)
                {
                    var key = order[a];
                    float keyScore = targets[(int)key] - counts[(int)key] / totalAssigned;
                    int b = a - 1;
                    while (b >= 0 && (targets[(int)order[b]] - counts[(int)order[b]] / totalAssigned) < keyScore)
                    {
                        order[b + 1] = order[b];
                        b--;
                    }
                    order[b + 1] = key;
                }

                bool assigned = false;
                for (int g = 0; g < 4; g++)
                {
                    var rk = order[g];
                    if (rk == ResourceKind.Food)
                    {
                        BuildingEntity? freeFarm = null;
                        for (int bi = 0; bi < _myBuildings.Count; bi++)
                        {
                            var fb = _myBuildings[bi];
                            if (fb.Kind != BuildingKind.Farm || !fb.IsConstructed || fb.FoodRemaining <= 0f) continue;
                            bool busy = false;
                            for (int o = 0; o < _villagers.Count; o++)
                            {
                                var ov = _villagers[o];
                                if (ov.Id == v.Id) continue;
                                if ((ov.Order.Kind == OrderKind.Gather && ov.Order.TargetId == fb.Id) ||
                                    (ov.Order.Kind == OrderKind.ReturnResource && ov.LastGatherNodeId == fb.Id))
                                { busy = true; break; }
                            }
                            if (!busy) { freeFarm = fb; break; }
                        }
                        if (freeFarm != null)
                        {
                            _singleId[0] = v.Id;
                            sim.IssueGatherFarm(_singleId, freeFarm.Id);
                            counts[(int)ResourceKind.Food]++;
                            assigned = true;
                            break;
                        }
                    }

                    var node = FindNearestResource(sim.Resources, new Vec2(v.X, v.Z), rk, false);
                    if (node != null)
                    {
                        _singleId[0] = v.Id;
                        sim.IssueGather(_singleId, node.Id);
                        counts[(int)rk]++;
                        assigned = true;
                        break;
                    }
                }

                if (!assigned)
                {
                    var anyNode = FindNearestResource(sim.Resources, basePos, ResourceKind.Wood, true);
                    if (anyNode != null) { _singleId[0] = v.Id; sim.IssueGather(_singleId, anyNode.Id); }
                }
            }
        }

        private void HandleMilitaryTraining(ISimCommandHost sim, PlayerState player)
        {
            if (_military.Count >= _profile.MaxMilitaryCap || player.Population >= player.PopCap) return;

            var nextAge = GameData.GetNextAgeTech(player.Age);
            if (nextAge != null && player.AgeUpInProgress == 0 && player.Population >= nextAge.MinPopulation &&
                player.Resources.Food > nextAge.Cost.Food * 0.72f && _military.Count >= 6)
                return;

            BuildingEntity? castle = null, siegeWorkshop = null, stable = null, archery = null, shrine = null, dojo = null;
            for (int i = 0; i < _myBuildings.Count; i++)
            {
                var b = _myBuildings[i];
                if (!b.IsConstructed || b.Queue.Count >= 2) continue;
                switch (b.Kind)
                {
                    case BuildingKind.Castle: castle ??= b; break;
                    case BuildingKind.SiegeWorkshop: siegeWorkshop ??= b; break;
                    case BuildingKind.Stable: stable ??= b; break;
                    case BuildingKind.Archery: archery ??= b; break;
                    case BuildingKind.Shrine: shrine ??= b; break;
                    case BuildingKind.Dojo: dojo ??= b; break;
                }
            }

            bool CanQueue(BuildingEntity? b, UnitKind k)
            {
                if (b == null) return false;
                var u = GameData.GetUnit(k);
                if (player.Age < u.AgeReq || player.Population + u.PopCost > player.PopCap) return false;
                var cost = u.Cost;
                if (k == UnitKind.Ashigaru)
                {
                    float m = GameData.GetCiv(player.Civ).Modifiers.AshigaruCostMultiplier;
                    cost = new Resources(MathF.Round(cost.Wood * m), MathF.Round(cost.Food * m), MathF.Round(cost.Gold * m), MathF.Round(cost.Stone * m));
                }
                return player.Resources.CanAfford(cost) && sim.QueueUnit(b.Id, k);
            }

            int enemyCav = 0, enemyRanged = 0, enemyInf = 0;
            for (int i = 0; i < _enemyUnits.Count; i++)
            {
                var k = _enemyUnits[i].Kind;
                if (k == UnitKind.Cavalry || k == UnitKind.TakedaAkazonae) enemyCav++;
                else if (k == UnitKind.Yumi || k == UnitKind.Teppo || k == UnitKind.Ozutsu || k == UnitKind.OdaTanegashima) enemyRanged++;
                else if (k == UnitKind.Samurai || k == UnitKind.Ashigaru || k == UnitKind.TokugawaHatamoto) enemyInf++;
            }
            bool enemyHasFort = false;
            for (int i = 0; i < _enemyBuildings.Count; i++)
            {
                var k = _enemyBuildings[i].Kind;
                if (k == BuildingKind.Castle || k == BuildingKind.WatchTower || k == BuildingKind.Wall) { enemyHasFort = true; break; }
            }

            int myOzutsu = 0, myRamCart = 0, myDaimyo = 0, mySohei = 0, myUnique = 0;
            var clanUnique = GameData.GetCiv(player.Civ).UniqueUnit;
            for (int i = 0; i < _military.Count; i++)
            {
                var k = _military[i].Kind;
                if (k == UnitKind.Ozutsu) myOzutsu++;
                else if (k == UnitKind.RamBombCart) myRamCart++;
                else if (k == UnitKind.Daimyo) myDaimyo++;
                else if (k == UnitKind.Sohei) mySohei++;
                if (k == clanUnique) myUnique++;
            }

            var uniqueHome = GameData.GetUnit(clanUnique).TrainedAt switch
            {
                BuildingKind.Archery => archery,
                BuildingKind.Stable => stable,
                BuildingKind.Shrine => shrine,
                _ => dojo,
            };
            if (player.Age >= 3 && myUnique < 4)
            {
                if (CanQueue(uniqueHome, clanUnique)) return;
                if (CanQueue(castle, clanUnique)) return;
            }
            if (castle != null)
            {
                if (player.Age >= 3 && myDaimyo < 1 && CanQueue(castle, UnitKind.Daimyo)) return;
            }
            if (siegeWorkshop != null)
            {
                if (player.Age >= 4 && myOzutsu < (enemyHasFort ? 3 : 2) && CanQueue(siegeWorkshop, UnitKind.Ozutsu)) return;
                if (player.Age >= 3 && enemyHasFort && myRamCart < 1 && CanQueue(siegeWorkshop, UnitKind.RamBombCart)) return;
            }

            if (enemyCav >= 3 && CanQueue(dojo, UnitKind.Ashigaru)) return;
            if (enemyRanged >= 3 && CanQueue(stable, UnitKind.Cavalry)) return;
            if (enemyInf >= 4 && archery != null)
            {
                if (player.Age >= 4 && CanQueue(archery, UnitKind.Teppo)) return;
                if (CanQueue(archery, UnitKind.Yumi)) return;
            }
            if (player.Age >= 3 && mySohei < 2 && CanQueue(shrine, UnitKind.Sohei)) return;

            int roll = (sim.Tick + _waveCounter) % 6;
            if (roll == 0 && CanQueue(stable, UnitKind.Cavalry)) return;
            if (roll == 1 && archery != null)
            {
                if (player.Age >= 4 && CanQueue(archery, UnitKind.Teppo)) return;
                if (CanQueue(archery, UnitKind.Yumi)) return;
            }
            if (roll == 2 && player.Age >= 3 && CanQueue(shrine, UnitKind.Sohei)) return;
            if (roll == 3 && player.Age >= 3 && CanQueue(dojo, UnitKind.Shinobi)) return;

            if (dojo != null)
            {
                if (player.Age >= 4 && sim.Tick % 3 == 0 && CanQueue(dojo, UnitKind.Teppo)) return;
                if (player.Age >= 2 && CanQueue(dojo, UnitKind.Samurai)) return;
                if (CanQueue(dojo, UnitKind.Ashigaru)) return;
            }
            if (archery != null)
            {
                if (player.Age >= 4 && CanQueue(archery, UnitKind.Teppo)) return;
                if (CanQueue(archery, UnitKind.Yumi)) return;
            }
            CanQueue(stable, UnitKind.Cavalry);
        }

        private void HandleTreasureHunting(ISimCommandHost sim, Vec2 basePos)
        {
            if (sim.ElapsedSeconds - _lastTreasureRaidTime < 45f) return;
            _idScratch.Clear();
            for (int i = 0; i < _military.Count && _idScratch.Count < 5; i++)
            {
                var u = _military[i];
                if (u.Order.Kind == OrderKind.Idle && u.Kind != UnitKind.Ozutsu) _idScratch.Add(u.Id);
            }
            if (_idScratch.Count < 4) return;

            TreasureEntity? target = null;
            for (int i = 0; i < sim.Treasures.Count; i++)
            {
                var tr = sim.Treasures[i];
                if (!tr.Claimed && Hypot(tr.X - basePos.X, tr.Z - basePos.Z) < 58f) { target = tr; break; }
            }
            if (target == null) return;

            _lastTreasureRaidTime = sim.ElapsedSeconds;
            AnimalEntity? guardian = null;
            for (int i = 0; i < sim.Animals.Count; i++)
            {
                var a = sim.Animals[i];
                if (!a.Dead && a.Hp > 0f && target.GuardianIds.Contains(a.Id)) { guardian = a; break; }
            }
            if (guardian != null) sim.IssueHuntAnimal(_idScratch, guardian.Id);
            else sim.IssueMove(_idScratch, target.X, target.Z, false);
        }

        private void HandleAttackWaves(ISimCommandHost sim, MapData map, Vec2 basePos, Vec2 primaryEnemyBase)
        {
            float reqInterval = _waveCounter == 0 ? _profile.FirstWaveDelay : _profile.WaveInterval;
            if (sim.ElapsedSeconds - _lastWaveTime < reqInterval) return;

            _flankIds.Clear();
            _mainIds.Clear();
            int readyCount = 0;
            for (int i = 0; i < _military.Count; i++)
            {
                var u = _military[i];
                if (u.Order.Kind != OrderKind.Idle && u.Order.Kind != OrderKind.Patrol) continue;
                readyCount++;
                if (_profile.UseFlanking && (u.Kind == UnitKind.Cavalry || u.Kind == UnitKind.Shinobi || u.Kind == UnitKind.TakedaAkazonae || u.Kind == UnitKind.IgaJonin))
                    _flankIds.Add(u.Id);
                else
                    _mainIds.Add(u.Id);
            }
            if (readyCount < _profile.WaveSize) return;

            _lastWaveTime = sim.ElapsedSeconds;
            _waveCounter++;

            bool hasFords = map.Fords.Count > 0;
            FordInfo ford = hasFords ? map.Fords[_waveCounter % map.Fords.Count] : default;

            if (_flankIds.Count >= 2)
            {
                Vec2 raidTarget = primaryEnemyBase;
                for (int i = 0; i < _enemyUnits.Count; i++)
                    if (_enemyUnits[i].Kind == UnitKind.Villager) { raidTarget = new Vec2(_enemyUnits[i].X, _enemyUnits[i].Z); break; }
                if (hasFords && Hypot(basePos.X - raidTarget.X, basePos.Z - raidTarget.Z) > 40f)
                {
                    var altFord = map.Fords[(_waveCounter + 1) % map.Fords.Count];
                    sim.IssueMove(_flankIds, altFord.X, altFord.Z, true, false);
                    sim.IssueMove(_flankIds, raidTarget.X, raidTarget.Z, true, true);
                }
                else
                {
                    sim.IssueMove(_flankIds, raidTarget.X, raidTarget.Z, true, false);
                }
            }

            if (_mainIds.Count == 0) _mainIds.AddRange(_flankIds);
            if (hasFords && Hypot(basePos.X - primaryEnemyBase.X, basePos.Z - primaryEnemyBase.Z) > 45f)
            {
                sim.IssueMove(_mainIds, ford.X, ford.Z, true, false);
                sim.IssueMove(_mainIds, primaryEnemyBase.X, primaryEnemyBase.Z, true, true);
            }
            else
            {
                sim.IssueMove(_mainIds, primaryEnemyBase.X, primaryEnemyBase.Z, true, false);
            }
        }

        private bool TryBuildNear(ISimCommandHost sim, Vec2 anchor, BuildingKind kind, float minDist, float maxDist)
        {
            if (kind == BuildingKind.TownCenter)
            {
                int tcCount = 0;
                for (int i = 0; i < _myBuildings.Count; i++)
                    if (_myBuildings[i].Kind == BuildingKind.TownCenter && _myBuildings[i].Hp > 0f) tcCount++;
                var pl = sim.Players[_team];
                if (pl != null && tcCount >= GameData.GetTownCenterCap(pl.Age))
                    return false;
            }
            var builder = PickBestBuilder(anchor.X, anchor.Z);
            if (builder == null) return false;
            for (int attempt = 0; attempt < 24; attempt++)
            {
                _buildOffsetAngle += 0.85f;
                float r = attempt < 16
                    ? (minDist + ((attempt % 4) / 3f) * (maxDist - minDist))
                    : (maxDist + 2.0f + ((attempt - 16) / 7f) * 6.0f);
                float x = anchor.X + MathF.Cos(_buildOffsetAngle) * r;
                float z = anchor.Z + MathF.Sin(_buildOffsetAngle) * r;
                if (sim.CanPlaceBuilding(_team, kind, x, z, out _))
                {
                    _singleId[0] = builder.Id;
                    if (sim.IssueBuild(_singleId, kind, x, z) != null) return true;
                }
            }
            return false;
        }

        private UnitEntity? PickBestBuilder(float x, float z)
        {
            UnitEntity? best = null;
            float bestScore = float.PositiveInfinity;
            for (int i = 0; i < _villagers.Count; i++)
            {
                var v = _villagers[i];
                if (v.Order.Kind == OrderKind.Build || v.Order.Kind == OrderKind.Repair) continue;
                float d = Hypot(v.X - x, v.Z - z) + (v.Order.Kind == OrderKind.Idle ? 0f : 12f);
                if (d < bestScore) { bestScore = d; best = v; }
            }
            return best;
        }

        private static ResourceNode? FindNearestResource(List<ResourceNode> resources, Vec2 pos, ResourceKind kind, bool anyKind)
        {
            ResourceNode? best = null;
            float bestDist = float.PositiveInfinity;
            for (int i = 0; i < resources.Count; i++)
            {
                var r = resources[i];
                if (r.Depleted || r.Amount <= 0f || (!anyKind && r.ResourceKind != kind)) continue;
                float d = Hypot(r.X - pos.X, r.Z - pos.Z);
                if (d < bestDist) { bestDist = d; best = r; }
            }
            return best;
        }

        private static float Hypot(float dx, float dz) => MathF.Sqrt(dx * dx + dz * dz);
    }
}
