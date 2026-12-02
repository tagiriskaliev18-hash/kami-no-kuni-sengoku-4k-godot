using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using Godot;
using GArray = Godot.Collections.Array;
using GDict = Godot.Collections.Dictionary;

namespace KamisOfSengoku.Sim
{
    /// <summary>
    /// Multithreaded Godot Node bridging the 20 Hz C# RTS Simulation worker thread
    /// to the 60-144 FPS Godot main thread via lock-free snapshots & packed arrays.
    /// </summary>
    [GlobalClass]
    public partial class SimBridge : Node
    {
        private RtsSimulation? _sim;
        private CancellationTokenSource? _cts;
        private Task? _workerTask;
        private readonly object _lifecycleLock = new();

        private volatile int _localTeam = 0;
        private volatile bool _running = false;
        private double _avgTickMs = 0.0;
        private long _tickMsBits = 0;

        private readonly List<SimEvent> _eventScratch = new(256);

        public override void _ExitTree()
        {
            StopMatch();
            base._ExitTree();
        }

        // =========================================================================
        // MATCH LIFECYCLE
        // =========================================================================

        public void StartMatch(
            string playerCiv = "oda",
            int playerCount = 2,
            string difficulty = "normal",
            string mode = "skirmish",
            int seed = 1337,
            bool revealMap = false)
        {
            lock (_lifecycleLock)
            {
                StopMatchInternal();

                EnumCodec.TryParseCiv(playerCiv, out var civ);
                EnumCodec.TryParseDifficulty(difficulty, out var diff);
                EnumCodec.TryParseGameMode(mode, out var gm);

                CivId aiCiv = civ == CivId.Takeda ? CivId.Oda : CivId.Takeda;
                var cfg = new GameConfig
                {
                    PlayerCiv = civ,
                    AiCiv = aiCiv,
                    PlayerCount = Math.Clamp(playerCount, 2, 5),
                    Difficulty = diff,
                    Mode = gm,
                    Seed = seed,
                    RevealMap = revealMap,
                    LocalTeam = 0,
                };

                _localTeam = 0;
                _sim = new RtsSimulation(cfg);
                _cts = new CancellationTokenSource();
                _running = true;
                var token = _cts.Token;
                var simRef = _sim;

                _workerTask = Task.Factory.StartNew(
                    () => WorkerLoop(simRef, token),
                    token,
                    TaskCreationOptions.LongRunning,
                    TaskScheduler.Default);
            }
        }

        public void StopMatch()
        {
            lock (_lifecycleLock)
            {
                StopMatchInternal();
            }
        }

        private void StopMatchInternal()
        {
            _running = false;
            if (_cts != null)
            {
                try { _cts.Cancel(); } catch { }
            }
            if (_workerTask != null)
            {
                try { _workerTask.Wait(TimeSpan.FromMilliseconds(500)); } catch { }
                _workerTask = null;
            }
            _cts?.Dispose();
            _cts = null;
        }

        private void WorkerLoop(RtsSimulation sim, CancellationToken token)
        {
            var sw = Stopwatch.StartNew();
            var tickSw = new Stopwatch();
            double lastSec = sw.Elapsed.TotalSeconds;
            double accum = 0.0;

            while (!token.IsCancellationRequested && _running)
            {
                double now = sw.Elapsed.TotalSeconds;
                double dt = now - lastSec;
                lastSec = now;
                if (dt > 0.25) dt = 0.25;
                accum += dt;

                int steps = 0;
                while (accum >= RtsSimulation.FixedTimestep && steps < 4 && !token.IsCancellationRequested)
                {
                    tickSw.Restart();
                    sim.Step(RtsSimulation.FixedTimestep);
                    tickSw.Stop();

                    double ms = tickSw.Elapsed.TotalMilliseconds;
                    _avgTickMs = _avgTickMs == 0.0 ? ms : (_avgTickMs * 0.9 + ms * 0.1);
                    Interlocked.Exchange(ref _tickMsBits, BitConverter.DoubleToInt64Bits(_avgTickMs));

                    accum -= RtsSimulation.FixedTimestep;
                    steps++;
                }

                double remainMs = (RtsSimulation.FixedTimestep - accum) * 1000.0;
                if (remainMs >= 2.0)
                    Thread.Sleep((int)Math.Min(12.0, remainMs - 1.0));
                else
                    Thread.Yield();
            }
        }

        public void SetPaused(bool paused)
        {
            if (_sim != null) _sim.Paused = paused;
        }

        public void SetGameSpeed(float speed)
        {
            _sim?.SetGameSpeed(speed);
        }

        public int GetSimTick() => _sim?.GetLatestSnapshot().Tick ?? 0;

        public float GetSimMs() => (float)BitConverter.Int64BitsToDouble(Interlocked.Read(ref _tickMsBits));

        public bool IsMatchRunning() => _running && _sim != null;

        /// <summary>Optional synchronous stepping for deterministic tests without background thread waiting.</summary>
        public void TickSync(float dt = RtsSimulation.FixedTimestep)
        {
            _sim?.Step(dt);
        }

        // =========================================================================
        // MAP, TERRAIN & FOG ACCESSORS
        // =========================================================================

        public float[] GetMapHeights()
        {
            var sim = _sim;
            if (sim == null) return Array.Empty<float>();
            var copy = new float[sim.Map.Heights.Length];
            Array.Copy(sim.Map.Heights, copy, copy.Length);
            return copy;
        }

        public byte[] GetBiomeWeights()
        {
            var sim = _sim;
            if (sim == null) return Array.Empty<byte>();
            var copy = new byte[sim.Map.BiomeWeights.Length];
            Array.Copy(sim.Map.BiomeWeights, copy, copy.Length);
            return copy;
        }

        public byte[] GetFogBytes(int team = 0)
        {
            var sim = _sim;
            return sim != null ? sim.Fog.GetTeamFogCopy(team) : Array.Empty<byte>();
        }

        public float GetWorldSize() => _sim?.Map.WorldSize ?? MapData.MapWorldSize;
        public int GetGridSize() => _sim?.Map.GridSize ?? MapData.MapGridSize;
        public float SampleHeight(float x, float z) => _sim?.Map.SampleHeight(x, z) ?? 0f;

        public Vector3 GetBasePosition(int team = 0)
        {
            var sim = _sim;
            if (sim == null) return Vector3.Zero;
            Vec2 pos = (team >= 0 && team < 5 && sim.Map.HasPlayerBase[team]) ? sim.Map.PlayerBases[team] : sim.Map.PlayerBase;
            return new Vector3(pos.X, sim.Map.SampleHeight(pos.X, pos.Z), pos.Z);
        }

        public GArray GetFords()
        {
            var arr = new GArray();
            var sim = _sim;
            if (sim == null) return arr;
            for (int i = 0; i < sim.Map.Fords.Count; i++)
            {
                var f = sim.Map.Fords[i];
                arr.Add(new GDict { ["x"] = f.X, ["y"] = sim.Map.SampleHeight(f.X, f.Z), ["z"] = f.Z, ["angle"] = f.Angle });
            }
            return arr;
        }

        public GArray GetToriiSpots()
        {
            var arr = new GArray();
            var sim = _sim;
            if (sim == null) return arr;
            for (int i = 0; i < sim.Map.ToriiSpots.Count; i++)
            {
                var t = sim.Map.ToriiSpots[i];
                arr.Add(new GDict { ["x"] = t.X, ["y"] = sim.Map.SampleHeight(t.X, t.Z), ["z"] = t.Z, ["angle"] = t.Angle });
            }
            return arr;
        }

        // =========================================================================
        // SNAPSHOT & EVENTS POLLING (LOCK-FREE)
        // =========================================================================

        public GDict PollSnapshot()
        {
            var result = new GDict();
            var sim = _sim;
            if (sim == null) return result;

            var snap = sim.GetLatestSnapshot();
            result["tick"] = snap.Tick;
            result["elapsed"] = snap.ElapsedSeconds;
            result["paused"] = snap.Paused;
            result["game_speed"] = snap.GameSpeed;
            result["ai_enabled"] = snap.AiEnabled;
            result["winner"] = snap.Winner;
            result["player_count"] = snap.PlayerCount;
            result["fog_version"] = snap.FogVersion;
            result["sunmo_peace_timer"] = snap.SunmoPeaceTimer;
            result["sim_ms"] = GetSimMs();
            result["dialog_title"] = snap.ActiveDialogTitle;
            result["dialog_text"] = snap.ActiveDialogText;

            // Units packed arrays (fast bulk transfer for 400+ units!)
            int uLen = snap.Units.Length;
            var uIds = new int[uLen];
            var uKinds = new int[uLen];
            var uTeams = new int[uLen];
            var uPos = new Vector3[uLen];
            var uRot = new float[uLen];
            var uHp = new float[uLen];
            var uMaxHp = new float[uLen];
            var uAnims = new int[uLen];
            var uAnimT = new float[uLen];
            var uFlags = new int[uLen];
            var uHeroLvl = new int[uLen];
            var uHeroMana = new float[uLen];
            var uHeroMaxMana = new float[uLen];
            var uPossessingIds = new int[uLen];
            var uPossessProg = new float[uLen];
            var uBeingPossessedBy = new int[uLen];
            var uStances = new int[uLen];
            var uFormations = new int[uLen];
            var uOrders = new int[uLen];
            for (int i = 0; i < uLen; i++)
            {
                ref readonly var u = ref snap.Units[i];
                uIds[i] = u.Id;
                uKinds[i] = (int)u.Kind;
                uTeams[i] = u.Team;
                uPos[i] = new Vector3(u.X, u.Y, u.Z);
                uRot[i] = u.Rotation;
                uHp[i] = u.Hp;
                uMaxHp[i] = u.MaxHp;
                uAnims[i] = (int)u.AnimState;
                uAnimT[i] = u.AnimTime;
                uFlags[i] = unchecked((int)u.StatusFlags);
                uHeroLvl[i] = u.HeroLevel;
                uHeroMana[i] = u.HeroMana;
                uHeroMaxMana[i] = u.HeroMaxMana;
                uPossessingIds[i] = u.PossessingTargetId;
                uPossessProg[i] = u.PossessProgress;
                uBeingPossessedBy[i] = u.BeingPossessedById;
                uStances[i] = (int)u.Stance;
                uFormations[i] = (int)u.Formation;
                uOrders[i] = (int)u.OrderKind;
            }
            result["unit_count"] = uLen;
            result["unit_ids"] = uIds;
            result["unit_kinds"] = uKinds;
            result["unit_teams"] = uTeams;
            result["unit_positions"] = uPos;
            result["unit_rotations"] = uRot;
            result["unit_hp"] = uHp;
            result["unit_max_hp"] = uMaxHp;
            result["unit_anims"] = uAnims;
            result["unit_anim_times"] = uAnimT;
            result["unit_flags"] = uFlags;
            result["unit_hero_levels"] = uHeroLvl;
            result["unit_hero_mana"] = uHeroMana;
            result["unit_hero_max_mana"] = uHeroMaxMana;
            result["unit_possessing_ids"] = uPossessingIds;
            result["unit_possess_progress"] = uPossessProg;
            result["unit_being_possessed_by"] = uBeingPossessedBy;
            result["unit_stances"] = uStances;
            result["unit_formations"] = uFormations;
            result["unit_orders"] = uOrders;

            // Buildings packed arrays
            int bLen = snap.Buildings.Length;
            var bIds = new int[bLen];
            var bKinds = new int[bLen];
            var bTeams = new int[bLen];
            var bPos = new Vector3[bLen];
            var bRot = new float[bLen];
            var bHp = new float[bLen];
            var bMaxHp = new float[bLen];
            var bProg = new float[bLen];
            var bFlags = new int[bLen];
            for (int i = 0; i < bLen; i++)
            {
                ref readonly var b = ref snap.Buildings[i];
                bIds[i] = b.Id;
                bKinds[i] = (int)b.Kind;
                bTeams[i] = b.Team;
                bPos[i] = new Vector3(b.X, b.Y, b.Z);
                bRot[i] = b.Rotation;
                bHp[i] = b.Hp;
                bMaxHp[i] = b.MaxHp;
                bProg[i] = b.BuildProgress;
                int fl = 0;
                if (b.IsConstructed) fl |= 1;
                if (b.DemonBurning) fl |= 2;
                if (b.GateLocked) fl |= 4;
                if (b.GateOpenProgress > 0.5f) fl |= 8;
                bFlags[i] = fl;
            }
            result["building_count"] = bLen;
            result["bldg_ids"] = bIds;
            result["bldg_kinds"] = bKinds;
            result["bldg_teams"] = bTeams;
            result["bldg_positions"] = bPos;
            result["bldg_rotations"] = bRot;
            result["bldg_hp"] = bHp;
            result["bldg_max_hp"] = bMaxHp;
            result["bldg_progress"] = bProg;
            result["bldg_flags"] = bFlags;

            // Resources packed arrays
            int rLen = snap.Resources.Length;
            var rIds = new int[rLen];
            var rKinds = new int[rLen];
            var rPos = new Vector3[rLen];
            var rRot = new float[rLen];
            var rScale = new float[rLen];
            var rAmt = new float[rLen];
            var rFall = new float[rLen];
            for (int i = 0; i < rLen; i++)
            {
                ref readonly var r = ref snap.Resources[i];
                rIds[i] = r.Id;
                rKinds[i] = (int)r.Kind;
                rPos[i] = new Vector3(r.X, r.Y, r.Z);
                rRot[i] = r.Rotation;
                rScale[i] = r.Scale;
                rAmt[i] = r.Amount;
                rFall[i] = r.FallProgress;
            }
            result["resource_count"] = rLen;
            result["res_ids"] = rIds;
            result["res_kinds"] = rKinds;
            result["res_positions"] = rPos;
            result["res_rotations"] = rRot;
            result["res_scales"] = rScale;
            result["res_amounts"] = rAmt;
            result["res_fall"] = rFall;

            // Animals packed arrays
            int aLen = snap.Animals.Length;
            var aIds = new int[aLen];
            var aKinds = new int[aLen];
            var aPos = new Vector3[aLen];
            var aRot = new float[aLen];
            var aHp = new float[aLen];
            var aMaxHp = new float[aLen];
            var aAnims = new int[aLen];
            for (int i = 0; i < aLen; i++)
            {
                ref readonly var a = ref snap.Animals[i];
                aIds[i] = a.Id;
                aKinds[i] = (int)a.Kind;
                aPos[i] = new Vector3(a.X, a.Y, a.Z);
                aRot[i] = a.Rotation;
                aHp[i] = a.Hp;
                aMaxHp[i] = a.MaxHp;
                aAnims[i] = (int)a.AnimState;
            }
            result["animal_count"] = aLen;
            result["animal_ids"] = aIds;
            result["animal_kinds"] = aKinds;
            result["animal_positions"] = aPos;
            result["animal_rotations"] = aRot;
            result["animal_hp"] = aHp;
            result["animal_max_hp"] = aMaxHp;
            result["animal_anims"] = aAnims;

            // Projectiles packed arrays
            int pLen = snap.Projectiles.Length;
            var pIds = new int[pLen];
            var pKinds = new int[pLen];
            var pTeams = new int[pLen];
            var pPos = new Vector3[pLen];
            var pTargets = new Vector3[pLen];
            var pProg = new float[pLen];
            for (int i = 0; i < pLen; i++)
            {
                ref readonly var p = ref snap.Projectiles[i];
                pIds[i] = p.Id;
                pKinds[i] = (int)p.Kind;
                pTeams[i] = p.Team;
                pPos[i] = new Vector3(p.X, p.Y, p.Z);
                pTargets[i] = new Vector3(p.TargetX, p.TargetY, p.TargetZ);
                pProg[i] = p.Progress;
            }
            result["proj_count"] = pLen;
            result["proj_ids"] = pIds;
            result["proj_kinds"] = pKinds;
            result["proj_teams"] = pTeams;
            result["proj_positions"] = pPos;
            result["proj_targets"] = pTargets;
            result["proj_progress"] = pProg;

            // Players
            var playersArr = new GArray();
            for (int i = 0; i < snap.Players.Length; i++)
            {
                ref readonly var pl = ref snap.Players[i];
                playersArr.Add(new GDict
                {
                    ["team"] = pl.Team,
                    ["civ"] = EnumCodec.ToKey(pl.Civ),
                    ["name"] = pl.Name,
                    ["age"] = pl.Age,
                    ["age_up"] = pl.AgeUpInProgress,
                    ["wood"] = (int)MathF.Floor(pl.Resources.Wood),
                    ["food"] = (int)MathF.Floor(pl.Resources.Food),
                    ["gold"] = (int)MathF.Floor(pl.Resources.Gold),
                    ["stone"] = (int)MathF.Floor(pl.Resources.Stone),
                    ["spirit"] = pl.Spirit,
                    ["max_spirit"] = pl.MaxSpirit,
                    ["bloom_cd"] = pl.BloomCd,
                    ["thunder_cd"] = pl.ThunderCd,
                    ["gale_cd"] = pl.GaleCd,
                    ["pop"] = pl.Population,
                    ["pop_cap"] = pl.PopCap,
                    ["max_pop_cap"] = pl.MaxPopCap,
                    ["alignment"] = pl.Alignment,
                    ["prayer_cd"] = pl.AltarPrayerCooldown,
                    ["guard_cd"] = pl.TownGuardCooldown,
                    ["sunmo_unlocked"] = pl.SunmoGiftUnlocked,
                    ["sunmo_cd"] = pl.SunmoGiftCooldown,
                    ["defeated"] = pl.Defeated,
                    ["kills"] = pl.EnemiesKilled,
                    ["losses"] = pl.UnitsLost,
                });
            }
            result["players"] = playersArr;

            // Lava Fissures, Solar Suns, Treasures
            var fissuresArr = new GArray();
            for (int i = 0; i < snap.LavaFissures.Length; i++)
            {
                ref readonly var f = ref snap.LavaFissures[i];
                fissuresArr.Add(new GDict
                {
                    ["id"] = f.Id, ["team"] = f.Team,
                    ["start"] = new Vector3(f.StartX, 0f, f.StartZ),
                    ["end"] = new Vector3(f.EndX, 0f, f.EndZ),
                    ["width"] = f.Width, ["life"] = f.Life, ["max_life"] = f.MaxLife,
                });
            }
            result["lava_fissures"] = fissuresArr;

            var sunsArr = new GArray();
            for (int i = 0; i < snap.SolarSuns.Length; i++)
            {
                ref readonly var s = ref snap.SolarSuns[i];
                sunsArr.Add(new GDict
                {
                    ["id"] = s.Id, ["team"] = s.Team, ["pos"] = new Vector3(s.X, s.Y, s.Z),
                    ["age"] = s.Age, ["max_life"] = s.MaxLife, ["detonated"] = s.Detonated,
                });
            }
            result["solar_suns"] = sunsArr;

            var treasArr = new GArray();
            for (int i = 0; i < snap.Treasures.Length; i++)
            {
                ref readonly var t = ref snap.Treasures[i];
                treasArr.Add(new GDict
                {
                    ["id"] = t.Id, ["kind"] = (int)t.Kind, ["pos"] = new Vector3(t.X, t.Y, t.Z),
                    ["rotation"] = t.Rotation, ["claimed"] = t.Claimed, ["claimed_by"] = t.ClaimedBy,
                });
            }
            result["treasures"] = treasArr;
            return result;
        }

        public float[] GetUnitHeroCooldowns(int heroId)
        {
            var sim = _sim;
            if (sim == null) return new float[4];
            var snap = sim.GetLatestSnapshot();
            for (int i = 0; i < snap.Units.Length; i++)
            {
                if (snap.Units[i].Id == heroId)
                {
                    ref readonly var u = ref snap.Units[i];
                    return new[] { u.SkillCd0, u.SkillCd1, u.SkillCd2, u.SkillCd3 };
                }
            }
            return new float[4];
        }

        public GDict GetBuildingFrontQueue(int buildingId)
        {
            var sim = _sim;
            if (sim == null) return new GDict();
            var snap = sim.GetLatestSnapshot();
            for (int i = 0; i < snap.Buildings.Length; i++)
            {
                if (snap.Buildings[i].Id == buildingId)
                {
                    ref readonly var b = ref snap.Buildings[i];
                    return new GDict
                    {
                        ["queue_count"] = b.QueueCount,
                        ["progress"] = b.FrontQueueProgress,
                        ["total"] = b.FrontQueueTotal,
                        ["garrison_count"] = b.GarrisonCount,
                    };
                }
            }
            return new GDict();
        }

        public GArray GetEvents()
        {
            var arr = new GArray();
            var sim = _sim;
            if (sim == null) return arr;
            _eventScratch.Clear();
            sim.DrainEvents(_eventScratch, 256);
            for (int i = 0; i < _eventScratch.Count; i++)
            {
                var ev = _eventScratch[i];
                arr.Add(new GDict
                {
                    ["type"] = EnumCodec.ToKey(ev.Type),
                    ["team"] = ev.Team,
                    ["pos"] = new Vector3(ev.Pos.X, ev.Pos.Y, ev.Pos.Z),
                    ["entity_id"] = ev.EntityId,
                    ["detail"] = ev.Detail ?? "",
                });
            }
            return arr;
        }

        // =========================================================================
        // THREAD-SAFE COMMAND API (GDSCRIPT -> WORKER THREAD)
        // =========================================================================

        public void CmdMove(int[] ids, float x, float z, bool attackMove = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Move, Ids = ids, X = x, Z = z, Flag = attackMove });
        }

        public void CmdAttackUnit(int[] ids, int targetId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AttackUnit, Ids = ids, EntityId = targetId });
        }

        public void CmdAttackBuilding(int[] ids, int targetId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AttackBuilding, Ids = ids, EntityId = targetId });
        }

        public void CmdHuntAnimal(int[] ids, int animalId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.HuntAnimal, Ids = ids, EntityId = animalId });
        }

        public void CmdGather(int[] ids, int resourceId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Gather, Ids = ids, EntityId = resourceId });
        }

        public void CmdGatherFarm(int[] ids, int farmId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.GatherFarm, Ids = ids, EntityId = farmId });
        }

        public void CmdBuild(int[] builderIds, string bldgKind, float x, float z, float rot = 0f)
        {
            if (EnumCodec.TryParseBuilding(bldgKind, out var bk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Build, Ids = builderIds, BuildingKind = bk, X = x, Z = z, Rotation = rot });
        }

        public void CmdRepair(int[] builderIds, int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Repair, Ids = builderIds, EntityId = buildingId });
        }

        public void CmdTrain(int bldgId, string unitKind)
        {
            if (EnumCodec.TryParseUnit(unitKind, out var uk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Train, EntityId = bldgId, UnitKind = uk });
        }

        public void CmdResearch(int bldgId, string techId)
        {
            if (EnumCodec.TryParseTech(techId, out var tid))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Research, EntityId = bldgId, TechId = tid });
        }

        public void CmdAgeUp(int bldgId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AgeUp, EntityId = bldgId });
        }

        public void CmdCastBrush(string powerId, float x, float z)
        {
            if (EnumCodec.TryParseBrush(powerId, out var bp))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CastBrush, Team = _localTeam, BrushPower = bp, X = x, Z = z });
        }

        public void CmdCastHeroSkill(int heroId, int slotIndex, float x, float z, int targetUnitId = -1)
        {
            _sim?.EnqueueCommand(new SimCommand
            {
                Kind = SimCommandKind.CastHeroSkill, Team = _localTeam, EntityId = heroId,
                SlotIndex = slotIndex, X = x, Z = z, Flag = targetUnitId >= 0, Rotation = targetUnitId
            });
        }

        public void CmdPrayAltar(int altarId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.PrayAltar, Team = _localTeam, EntityId = altarId });
        }

        public void CmdToggleGateLock(int gateId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.ToggleGateLock, Team = _localTeam, EntityId = gateId });
        }

        public void CmdSetStance(int[] ids, string stance)
        {
            EnumCodec.TryParseStance(stance, out var st);
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetStance, Ids = ids, Stance = st });
        }

        public void CmdSetFormation(int[] ids, string formation)
        {
            EnumCodec.TryParseFormation(formation, out var form);
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetFormation, Ids = ids, Formation = form });
        }

        public void CmdTrade(string resource, bool buy)
        {
            if (EnumCodec.TryParseResource(resource, out var rk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Trade, Team = _localTeam, ResourceKind = rk, Flag = buy });
        }

        public void CmdActivateStealth(int[] ids)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.ActivateStealth, Team = _localTeam, Ids = ids });
        }

        public void CmdCastSunmoGift()
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CastSunmoGift, Team = _localTeam });
        }

        public void CmdCallTownGuards(int tcId = -1)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CallTownGuards, Team = _localTeam, EntityId = tcId });
        }

        public void CmdGarrison(int[] ids, int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Garrison, Ids = ids, EntityId = buildingId });
        }

        public void CmdUngarrison(int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Ungarrison, EntityId = buildingId });
        }

        public void CmdSetRevealMap(bool reveal)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetRevealMap, Flag = reveal });
        }

        public void CmdSandboxSpawnUnit(string unitKey, float x, float z, int team = 0)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxSpawnUnit, Text = unitKey, X = x, Z = z, Team = team });
        }

        public void CmdSandboxAddResources(int amount = 5000)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxAddResources, EntityId = amount });
        }

        public void CmdSandboxSetAge(int age = 4)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxSetAge, EntityId = age });
        }

        public void CmdSandboxAdjustKarma(float delta)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxAdjustKarma, X = delta });
        }

        public void CmdSandboxRefillSpirit()
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxRefillSpirit });
        }

        public void CmdSandboxSetAiEnabled(bool enabled)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxSetAiEnabled, Flag = enabled });
        }

        public void CmdSandboxDeleteSelected(int team, int[] unitIds)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxDeleteSelected, Team = team, Ids = unitIds });
        }

        public void CmdSandboxResetKarma(int team = 0)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxResetKarma, Team = team });
        }

        public void CmdSandboxResetCooldowns(int team = 0)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxResetCooldowns, Team = team });
        }

        public void CmdStop(int[] ids)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Stop, Ids = ids });
        }

        public void CmdPatrol(int[] ids, float x, float z)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Patrol, Ids = ids, X = x, Z = z });
        }

        public void CmdSetRallyPoint(int buildingId, float x, float z)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetRallyPoint, Team = _localTeam, EntityId = buildingId, X = x, Z = z });
        }

        // =========================================================================
        // METADATA GETTERS FOR HUD & 3D RENDERERS (SINGLE SOURCE OF TRUTH)
        // =========================================================================

        public GArray GetAllUnitsMeta()
        {
            var arr = new GArray();
            for (int i = 0; i < GameData.Units.Length; i++)
            {
                var u = GameData.Units[i];
                var d = new GDict
                {
                    ["index"] = i,
                    ["key"] = EnumCodec.ToKey(u.Kind),
                    ["name"] = u.Name,
                    ["name_en"] = u.NameEn,
                    ["description"] = u.Description,
                    ["model_name"] = u.ModelName,
                    ["icon_path"] = u.IconPath,
                    ["hp"] = u.Hp,
                    ["attack"] = u.Attack,
                    ["melee_armor"] = u.MeleeArmor,
                    ["pierce_armor"] = u.PierceArmor,
                    ["range"] = u.Range,
                    ["move_speed"] = u.MoveSpeed,
                    ["los"] = u.Los,
                    ["scale"] = u.Scale,
                    ["radius"] = u.Radius,
                    ["age_req"] = u.AgeReq,
                    ["pop_cost"] = u.PopCost,
                    ["max_count"] = u.MaxCount,
                    ["is_hero"] = u.IsAltarHero,
                    ["civ_only"] = u.CivOnly.HasValue ? EnumCodec.ToKey(u.CivOnly.Value) : "",
                    ["wood"] = u.Cost.Wood,
                    ["food"] = u.Cost.Food,
                    ["gold"] = u.Cost.Gold,
                    ["stone"] = u.Cost.Stone,
                };
                if (u.IsAltarHero)
                {
                    var skills = GameData.GetHeroSkills(u.Kind);
                    var sArr = new GArray();
                    for (int s = 0; s < skills.Length; s++)
                    {
                        var sk = skills[s];
                        sArr.Add(new GDict
                        {
                            ["slot"] = sk.Slot, ["hotkey"] = sk.Hotkey, ["name"] = sk.Name, ["name_en"] = sk.NameEn,
                            ["kanji"] = sk.Kanji, ["short_label"] = sk.ShortLabel, ["icon_path"] = sk.IconPath,
                            ["mana_cost"] = sk.ManaCost, ["cooldown"] = sk.Cooldown, ["is_ultimate"] = sk.IsUltimate, ["desc"] = sk.Desc,
                        });
                    }
                    d["skills"] = sArr;
                }
                arr.Add(d);
            }
            return arr;
        }

        public GArray GetAllBuildingsMeta()
        {
            var arr = new GArray();
            for (int i = 0; i < GameData.Buildings.Length; i++)
            {
                var b = GameData.Buildings[i];
                var trainArr = new GArray();
                for (int t = 0; t < b.TrainableUnits.Length; t++) trainArr.Add(EnumCodec.ToKey(b.TrainableUnits[t]));
                var techArr = new GArray();
                for (int t = 0; t < b.ResearchableTechs.Length; t++) techArr.Add(EnumCodec.ToKey(b.ResearchableTechs[t]));

                arr.Add(new GDict
                {
                    ["index"] = i,
                    ["key"] = EnumCodec.ToKey(b.Kind),
                    ["name"] = b.Name,
                    ["name_en"] = b.NameEn,
                    ["description"] = b.Description,
                    ["model_key"] = b.ModelKey,
                    ["model_name"] = b.ModelName,
                    ["icon_path"] = b.IconPath,
                    ["hp"] = b.Hp,
                    ["radius"] = b.FootprintRadius,
                    ["age_req"] = b.AgeReq,
                    ["required_oni_karma"] = b.RequiredOniKarma,
                    ["pop_provide"] = b.PopProvide,
                    ["wood"] = b.Cost.Wood,
                    ["food"] = b.Cost.Food,
                    ["gold"] = b.Cost.Gold,
                    ["stone"] = b.Cost.Stone,
                    ["trainable_units"] = trainArr,
                    ["researchable_techs"] = techArr,
                });
            }
            return arr;
        }

        public GArray GetAllCivsMeta()
        {
            var arr = new GArray();
            for (int i = 0; i < GameData.Civs.Length; i++)
            {
                var c = GameData.Civs[i];
                var bonArr = new GArray();
                for (int b = 0; b < c.Bonuses.Length; b++) bonArr.Add(c.Bonuses[b]);
                arr.Add(new GDict
                {
                    ["index"] = i,
                    ["key"] = EnumCodec.ToKey(c.Id),
                    ["name"] = c.Name,
                    ["name_en"] = c.NameEn,
                    ["kanji"] = c.Kanji,
                    ["subtitle"] = c.Subtitle,
                    ["description"] = c.Description,
                    ["accent_color"] = c.AccentColor,
                    ["banner_icon"] = c.BannerIcon,
                    ["unique_unit"] = EnumCodec.ToKey(c.UniqueUnit),
                    ["unique_strength"] = c.UniqueStrength,
                    ["bonuses"] = bonArr,
                });
            }
            return arr;
        }

        public GArray GetAllTechsMeta()
        {
            var arr = new GArray();
            for (int i = 0; i < GameData.Techs.Length; i++)
            {
                var t = GameData.Techs[i];
                arr.Add(new GDict
                {
                    ["index"] = i,
                    ["key"] = EnumCodec.ToKey(t.Id),
                    ["name"] = t.Name,
                    ["name_en"] = t.NameEn,
                    ["description"] = t.Description,
                    ["age_req"] = t.AgeReq,
                    ["researched_at"] = EnumCodec.ToKey(t.ResearchedAt),
                    ["icon_path"] = t.IconPath,
                    ["wood"] = t.Cost.Wood,
                    ["food"] = t.Cost.Food,
                    ["gold"] = t.Cost.Gold,
                    ["stone"] = t.Cost.Stone,
                });
            }
            return arr;
        }

        public GArray GetBrushPowersMeta()
        {
            var arr = new GArray();
            for (int i = 0; i < GameData.BrushPowers.Length; i++)
            {
                var p = GameData.BrushPowers[i];
                arr.Add(new GDict
                {
                    ["index"] = i,
                    ["key"] = EnumCodec.ToKey(p.Id),
                    ["name"] = p.Name,
                    ["name_en"] = p.NameEn,
                    ["kanji"] = p.Kanji,
                    ["description"] = p.Description,
                    ["spirit_cost"] = p.SpiritCost,
                    ["cooldown"] = p.Cooldown,
                    ["radius"] = p.Radius,
                    ["hotkey"] = p.Hotkey,
                    ["icon_path"] = p.IconPath,
                    ["color"] = p.Color,
                });
            }
            return arr;
        }

        public GArray GetTeamColorsMeta()
        {
            var arr = new GArray();
            for (int i = 0; i < GameData.TeamColors.Length; i++)
            {
                var tc = GameData.TeamColors[i];
                arr.Add(new GDict
                {
                    ["team"] = tc.Team,
                    ["label"] = tc.Label,
                    ["primary"] = tc.Primary,
                    ["secondary"] = tc.Secondary,
                    ["hex"] = (long)tc.Hex,
                });
            }
            return arr;
        }
    }
}
