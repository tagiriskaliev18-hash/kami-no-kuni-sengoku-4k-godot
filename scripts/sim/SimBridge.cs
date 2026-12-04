using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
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
        private MapData? _clientMap;
        private byte[]? _clientFogBytes;
        private bool _clientRevealMap = false;
        private readonly WorldSnapshotState _clientWorldState = new();
        private readonly object _clientWorldLock = new();
        private RenderSnapshot? _lastSerializedWorldSnap;
        private int _mapPlayerCount = 2;
        private CancellationTokenSource? _cts;
        private Task? _workerTask;
        private readonly object _lifecycleLock = new();

        private volatile int _localTeam = 0;
        private volatile bool _running = false;
        private volatile bool _manualStepMode = false;
        private double _avgTickMs = 0.0;
        private long _tickMsBits = 0;
        private long _workerErrorCount = 0;
        private string _lastWorkerError = "";

        private readonly List<SimEvent> _eventScratch = new(256);

        public override void _ExitTree()
        {
            StopMatch();
            base._ExitTree();
        }

        // =========================================================================
        // MATCH LIFECYCLE (SINGLEPLAYER + MULTIPLAYER HOST + CLIENT DETERMINISTIC MAP)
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
                _clientMap = null;
                _clientFogBytes = null;
                _clientRevealMap = false;
                ResetClientWorldState();

                EnumCodec.TryParseCiv(playerCiv, out var civ);
                EnumCodec.TryParseDifficulty(difficulty, out var diff);
                EnumCodec.TryParseGameMode(mode, out var gm);

                CivId aiCiv = civ == CivId.Takeda ? CivId.Oda : CivId.Takeda;
                int clampedCount = Math.Clamp(playerCount, 2, TeamConstants.MaxPlayableTeams);
                var cfg = new GameConfig
                {
                    PlayerCiv = civ,
                    AiCiv = aiCiv,
                    PlayerCount = clampedCount,
                    Difficulty = diff,
                    Mode = gm,
                    Seed = seed,
                    RevealMap = revealMap,
                    LocalTeam = 0,
                };

                _localTeam = 0;
                _mapPlayerCount = clampedCount;
                _sim = new RtsSimulation(cfg);
                StartWorkerThreadInternal(_sim);
            }
        }

        private static int[] NormalizeTeamAlliances(int[]? teamAlliances, bool diplomacyMode)
        {
            var parsed = new int[TeamConstants.MaxPlayableTeams];
            if (diplomacyMode || teamAlliances == null || teamAlliances.Length == 0)
            {
                for (int i = 0; i < TeamConstants.MaxPlayableTeams; i++)
                    parsed[i] = i + 1;
                return parsed;
            }

            // Godot UI/NetworkManager encodes alliances 0-based (0..5), whereas C# tests may pass 1-based (1..6).
            // Detecting zero-based input prevents Team 0 (0 -> 1) and Team 1 (1 -> 1) from colliding into the same alliance!
            bool zeroBased = false;
            int lim = Math.Min(teamAlliances.Length, TeamConstants.MaxPlayableTeams);
            for (int i = 0; i < lim; i++)
            {
                if (teamAlliances[i] == 0)
                {
                    zeroBased = true;
                    break;
                }
            }

            for (int i = 0; i < TeamConstants.MaxPlayableTeams; i++)
            {
                if (i < teamAlliances.Length && teamAlliances[i] >= 0)
                    parsed[i] = zeroBased ? (teamAlliances[i] + 1) : (teamAlliances[i] > 0 ? teamAlliances[i] : (i + 1));
                else
                    parsed[i] = i + 1;
            }
            return parsed;
        }

        public void StartMatchWithTeams(
            string[] slotCivs,
            int[] teamAlliances,
            int playerCount = 4,
            string difficulty = "normal",
            string mode = "skirmish",
            int seed = 1337,
            bool revealMap = false,
            bool diplomacyMode = false)
        {
            lock (_lifecycleLock)
            {
                StopMatchInternal();
                _clientMap = null;
                _clientFogBytes = null;
                _clientRevealMap = false;
                ResetClientWorldState();

                EnumCodec.TryParseDifficulty(difficulty, out var diff);
                EnumCodec.TryParseGameMode(mode, out var gm);
                int clampedCount = Math.Clamp(playerCount, 2, TeamConstants.MaxPlayableTeams);

                CivId[] defaultCivs = { CivId.Oda, CivId.Takeda, CivId.Tokugawa, CivId.Iga, CivId.Uesugi, CivId.Oda };
                var parsedCivs = new CivId[TeamConstants.MaxPlayableTeams];
                for (int i = 0; i < TeamConstants.MaxPlayableTeams; i++)
                {
                    if (slotCivs != null && i < slotCivs.Length && EnumCodec.TryParseCiv(slotCivs[i], out var c))
                        parsedCivs[i] = c;
                    else
                        parsedCivs[i] = defaultCivs[i];
                }

                var parsedAlliances = NormalizeTeamAlliances(teamAlliances, diplomacyMode);

                var cfg = new GameConfig
                {
                    Mode = gm,
                    PlayerCiv = parsedCivs[0],
                    AiCiv = parsedCivs[1],
                    SlotCivs = parsedCivs,
                    TeamAlliances = parsedAlliances,
                    DiplomacyMode = diplomacyMode,
                    PlayerCount = clampedCount,
                    Difficulty = diff,
                    Seed = seed,
                    RevealMap = revealMap,
                    LocalTeam = 0,
                };

                _localTeam = 0;
                _mapPlayerCount = clampedCount;
                _sim = new RtsSimulation(cfg);
                StartWorkerThreadInternal(_sim);
            }
        }

        /// <summary>
        /// Host-authoritative multiplayer match start supporting multiple human teams,
        /// custom clan per slot, custom player names, and optional AI bot removal.
        /// </summary>
        public void StartMultiplayerMatch(
            string[] slotCivs,
            int[] humanTeams,
            int[] activeTeams,
            string[] playerNames,
            int localTeam = 0,
            string difficulty = "normal",
            int seed = 1337,
            bool revealMap = false,
            int[]? teamAlliances = null,
            bool diplomacyMode = false)
        {
            lock (_lifecycleLock)
            {
                StopMatchInternal();
                _clientMap = null;
                _clientFogBytes = null;
                _clientRevealMap = false;
                ResetClientWorldState();

                EnumCodec.TryParseDifficulty(difficulty, out var diff);

                CivId[] defaultCivs = { CivId.Oda, CivId.Takeda, CivId.Tokugawa, CivId.Iga, CivId.Uesugi, CivId.Oda };
                var parsedCivs = new CivId[TeamConstants.MaxPlayableTeams];
                for (int i = 0; i < TeamConstants.MaxPlayableTeams; i++)
                {
                    if (slotCivs != null && i < slotCivs.Length && EnumCodec.TryParseCiv(slotCivs[i], out var c))
                        parsedCivs[i] = c;
                    else
                        parsedCivs[i] = defaultCivs[i];
                }

                var cleanHumansList = new List<int>(TeamConstants.MaxPlayableTeams);
                if (humanTeams != null)
                {
                    for (int i = 0; i < humanTeams.Length; i++)
                    {
                        int t = humanTeams[i];
                        if (TeamConstants.IsPlayableTeam(t) && !cleanHumansList.Contains(t))
                            cleanHumansList.Add(t);
                    }
                }
                if (cleanHumansList.Count == 0) cleanHumansList.Add(0);

                var cleanActiveList = new List<int>(TeamConstants.MaxPlayableTeams);
                if (activeTeams != null)
                {
                    for (int i = 0; i < activeTeams.Length; i++)
                    {
                        int t = activeTeams[i];
                        if (TeamConstants.IsPlayableTeam(t) && !cleanActiveList.Contains(t))
                            cleanActiveList.Add(t);
                    }
                }
                foreach (int ht in cleanHumansList)
                {
                    if (!cleanActiveList.Contains(ht))
                        cleanActiveList.Add(ht);
                }
                if (cleanActiveList.Count == 0)
                {
                    cleanActiveList.Add(0);
                    cleanActiveList.Add(1);
                }
                cleanActiveList.Sort();

                var parsedNames = new string?[TeamConstants.MaxPlayableTeams];
                for (int i = 0; i < TeamConstants.MaxPlayableTeams; i++)
                {
                    if (playerNames != null && i < playerNames.Length && !string.IsNullOrWhiteSpace(playerNames[i]))
                        parsedNames[i] = playerNames[i];
                }

                var parsedAlliances = NormalizeTeamAlliances(teamAlliances, diplomacyMode);

                int maxActiveTeam = 1;
                for (int i = 0; i < cleanActiveList.Count; i++)
                {
                    if (cleanActiveList[i] > maxActiveTeam) maxActiveTeam = cleanActiveList[i];
                }
                int mapPlayerCount = Math.Clamp(Math.Max(cleanActiveList.Count, maxActiveTeam + 1), 2, TeamConstants.MaxPlayableTeams);
                int clampedLocal = Math.Clamp(localTeam, 0, TeamConstants.MaxPlayableTeams - 1);

                var cfg = new GameConfig
                {
                    Mode = GameMode.Skirmish,
                    PlayerCiv = parsedCivs[0],
                    AiCiv = parsedCivs[1],
                    SlotCivs = parsedCivs,
                    TeamAlliances = parsedAlliances,
                    DiplomacyMode = diplomacyMode,
                    HumanTeams = cleanHumansList.ToArray(),
                    ActiveTeams = cleanActiveList.ToArray(),
                    PlayerNames = parsedNames,
                    LocalTeam = clampedLocal,
                    PlayerCount = mapPlayerCount,
                    Difficulty = diff,
                    Seed = seed,
                    RevealMap = revealMap,
                };

                _localTeam = clampedLocal;
                _mapPlayerCount = mapPlayerCount;
                _sim = new RtsSimulation(cfg);
                StartWorkerThreadInternal(_sim);
            }
        }

        /// <summary>
        /// Generates the exact deterministic 300x300m valley terrain, river, fords, torii spots,
        /// and base positions on a Multiplayer Client WITHOUT spawning an RtsSimulation worker thread.
        /// </summary>
        public void InitClientDeterministicMap(
            string[] slotCivs,
            int playerCount,
            int localTeam,
            int seed,
            bool revealMap,
            int[]? teamAlliances = null)
        {
            lock (_lifecycleLock)
            {
                StopMatchInternal();
                _sim = null;
                _ = slotCivs;

                int clampedCount = Math.Clamp(playerCount, 2, TeamConstants.MaxPlayableTeams);
                _localTeam = Math.Clamp(localTeam, 0, TeamConstants.MaxPlayableTeams - 1);
                _mapPlayerCount = clampedCount;
                _clientRevealMap = revealMap;
                ResetClientWorldState();
                var parsedAlliances = NormalizeTeamAlliances(teamAlliances, false);
                _clientMap = MapGenerator.Generate(seed, clampedCount, parsedAlliances);

                int cells = _clientMap.GridSize * _clientMap.GridSize;
                _clientFogBytes = new byte[cells];
                if (revealMap)
                    Array.Fill(_clientFogBytes, (byte)2);
            }
        }

        private void ResetClientWorldState()
        {
            _lastSerializedWorldSnap = null;
            lock (_clientWorldLock)
            {
                _clientWorldState.Tick = 0;
                _clientWorldState.ElapsedSeconds = 0f;
                _clientWorldState.Winner = -1;
                _clientWorldState.WinningAllianceId = -1;
                _clientWorldState.WinningTeamsMask = 0;
                _clientWorldState.DiplomacyMode = false;
                _clientWorldState.PlayerCount = _mapPlayerCount;
                _clientWorldState.SacredVictoryTeam = -1;
                _clientWorldState.SacredVictoryTimer = 0f;
                _clientWorldState.VictoryReason = "";
                _clientWorldState.Players = Array.Empty<PlayerSnap>();
                _clientWorldState.SacredSites = Array.Empty<SacredSiteSnap>();
                _clientWorldState.SolarReveals = Array.Empty<SolarRevealSnap>();
                _clientWorldState.HasKeyframe = false;
            }
        }

        private void StartWorkerThreadInternal(RtsSimulation simRef)
        {
            _avgTickMs = 0.0;
            Interlocked.Exchange(ref _tickMsBits, 0);
            Interlocked.Exchange(ref _workerErrorCount, 0);
            Volatile.Write(ref _lastWorkerError, "");
            _cts = new CancellationTokenSource();
            _running = true;
            var token = _cts.Token;
            _workerTask = Task.Factory.StartNew(
                () => WorkerLoop(simRef, token),
                token,
                TaskCreationOptions.LongRunning,
                TaskScheduler.Default);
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
                if (_manualStepMode)
                {
                    lastSec = sw.Elapsed.TotalSeconds;
                    accum = 0.0;
                    Thread.Sleep(4);
                    continue;
                }
                double now = sw.Elapsed.TotalSeconds;
                double dt = now - lastSec;
                lastSec = now;
                if (dt > 0.25) dt = 0.25;
                accum += dt;

                int steps = 0;
                while (accum >= RtsSimulation.FixedTimestep && steps < 4 && !token.IsCancellationRequested)
                {
                    try
                    {
                        tickSw.Restart();
                        sim.Step(RtsSimulation.FixedTimestep);
                        tickSw.Stop();

                        double ms = tickSw.Elapsed.TotalMilliseconds;
                        _avgTickMs = _avgTickMs == 0.0 ? ms : (_avgTickMs * 0.9 + ms * 0.1);
                        Interlocked.Exchange(ref _tickMsBits, BitConverter.DoubleToInt64Bits(_avgTickMs));
                    }
                    catch (Exception ex)
                    {
                        tickSw.Stop();
                        long errCount = Interlocked.Increment(ref _workerErrorCount);
                        Volatile.Write(ref _lastWorkerError, ex.ToString());
                        if (errCount <= 10 || errCount % 50 == 0)
                            GD.PushError($"[SimWorker] Exception #{errCount}: {ex}");
                    }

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
            _sim?.SetPaused(paused);
        }

        public bool IsPaused() => _sim?.Paused ?? false;

        public void SetManualStepMode(bool enabled)
        {
            _manualStepMode = enabled;
        }

        public void StepManual(float dt)
        {
            var sim = _sim;
            if (sim == null) return;
            sim.Step(Math.Clamp(dt, 0.001f, 0.05f));
        }

        public void SetGameSpeed(float speed)
        {
            _sim?.SetGameSpeed(speed);
        }

        public int GetSimTick() => _sim?.GetLatestSnapshot().Tick ?? 0;

        public float GetSimMs() => (float)BitConverter.Int64BitsToDouble(Interlocked.Read(ref _tickMsBits));

        public long GetWorkerErrorCount() => Interlocked.Read(ref _workerErrorCount);

        public string GetLastWorkerError() => Volatile.Read(ref _lastWorkerError);

        public bool IsMatchRunning() => _running && _sim != null;

        public bool IsClientMapOnly() => _sim == null && _clientMap != null;

        public int GetLocalTeam() => _localTeam;

        public int GetMapPlayerCount() => _sim?.Config.PlayerCount ?? _mapPlayerCount;

        public int GetAiCount() => _sim?.AiCount ?? 0;

        public long GetCommandsExecutedForTeam(int team) => _sim?.GetCommandsExecutedForTeam(team) ?? 0;

        public long GetRejectedTeamCommands() => _sim?.RejectedTeamCommands ?? 0;

        /// <summary>Optional synchronous stepping for deterministic tests without background thread waiting.</summary>
        public void TickSync(float dt = RtsSimulation.FixedTimestep)
        {
            _sim?.Step(dt);
        }

        // =========================================================================
        // MAP, TERRAIN & FOG ACCESSORS (HOST SIM OR CLIENT DETERMINISTIC MAP)
        // =========================================================================

        private MapData? ActiveMap => _sim?.Map ?? _clientMap;

        public float[] GetMapHeights()
        {
            var map = ActiveMap;
            if (map == null) return Array.Empty<float>();
            var copy = new float[map.Heights.Length];
            Array.Copy(map.Heights, copy, copy.Length);
            return copy;
        }

        public byte[] GetBiomeWeights()
        {
            var map = ActiveMap;
            if (map == null) return Array.Empty<byte>();
            var copy = new byte[map.BiomeWeights.Length];
            Array.Copy(map.BiomeWeights, copy, copy.Length);
            return copy;
        }

        public long GetMapChecksum()
        {
            var map = ActiveMap;
            if (map == null) return 0;
            unchecked
            {
                ulong hash = 14695981039346656037UL;
                var h = map.Heights;
                for (int i = 0; i < h.Length; i++)
                {
                    uint bits = (uint)BitConverter.SingleToInt32Bits(h[i]);
                    hash ^= bits;
                    hash *= 1099511628211UL;
                }
                return (long)hash;
            }
        }

        public byte[] GetFogBytes(int team = 0)
        {
            var sim = _sim;
            if (sim != null) return sim.Fog.GetTeamFogCopy(team);
            var clientFog = _clientFogBytes;
            if (clientFog != null)
            {
                var copy = new byte[clientFog.Length];
                Array.Copy(clientFog, copy, copy.Length);
                return copy;
            }
            return Array.Empty<byte>();
        }

        /// <summary>
        /// Compact RLE-encoded Fog-of-War for a specific team (~0.8-3 KB instead of 40 KB).
        /// Header: 4-byte little-endian int32 cell count, followed by (byte runLen [1..255], byte value) pairs.
        /// </summary>
        public byte[] GetTeamFogRle(int team = 0)
        {
            var sim = _sim;
            byte[]? src = sim != null ? sim.Fog.GetTeamFogCopy(team) : _clientFogBytes;
            if (src == null || src.Length == 0) return Array.Empty<byte>();
            return EncodeFogRle(src);
        }

        public static byte[] EncodeFogRle(byte[] raw)
        {
            int n = raw.Length;
            var outBuf = new List<byte>(Math.Min(4096, Math.Max(64, n / 8)));
            outBuf.Add((byte)(n & 0xFF));
            outBuf.Add((byte)((n >> 8) & 0xFF));
            outBuf.Add((byte)((n >> 16) & 0xFF));
            outBuf.Add((byte)((n >> 24) & 0xFF));

            int i = 0;
            while (i < n)
            {
                byte val = raw[i];
                int run = 1;
                while (i + run < n && run < 255 && raw[i + run] == val)
                    run++;
                outBuf.Add((byte)run);
                outBuf.Add(val);
                i += run;
            }
            return outBuf.ToArray();
        }

        public byte[] DecodeFogRle(byte[] rle)
        {
            if (rle == null || rle.Length < 4) return Array.Empty<byte>();
            int total = rle[0] | (rle[1] << 8) | (rle[2] << 16) | (rle[3] << 24);
            if (total <= 0 || total > 1_000_000) return Array.Empty<byte>();
            var dst = new byte[total];
            int outIdx = 0;
            for (int i = 4; i + 1 < rle.Length && outIdx < total; i += 2)
            {
                int count = rle[i];
                byte val = rle[i + 1];
                int end = Math.Min(total, outIdx + count);
                for (; outIdx < end; outIdx++)
                    dst[outIdx] = val;
            }
            return dst;
        }

        /// <summary>Updates local client fog buffer from Host RLE Fog-of-War packet.</summary>
        public void ApplyClientFogRle(byte[] rle)
        {
            var decoded = DecodeFogRle(rle);
            if (decoded.Length > 0)
            {
                if (_clientRevealMap)
                    Array.Fill(decoded, (byte)2);
                _clientFogBytes = decoded;
            }
        }

        public float GetWorldSize() => ActiveMap?.WorldSize ?? MapData.MapWorldSize;
        public int GetGridSize() => ActiveMap?.GridSize ?? MapData.MapGridSize;
        public float SampleHeight(float x, float z) => ActiveMap?.SampleHeight(x, z) ?? 0f;

        public Vector3 GetBasePosition(int team = 0)
        {
            var map = ActiveMap;
            if (map == null) return Vector3.Zero;
            Vec2 pos = (team >= 0 && team < TeamConstants.MaxPlayableTeams && map.HasPlayerBase[team]) ? map.PlayerBases[team] : map.PlayerBase;
            return new Vector3(pos.X, map.SampleHeight(pos.X, pos.Z), pos.Z);
        }

        public GArray GetFords()
        {
            var arr = new GArray();
            var map = ActiveMap;
            if (map == null) return arr;
            for (int i = 0; i < map.Fords.Count; i++)
            {
                var f = map.Fords[i];
                arr.Add(new GDict
                {
                    ["x"] = f.X,
                    ["y"] = map.SampleRawTerrainHeight(f.X, f.Z),
                    ["z"] = f.Z,
                    ["angle"] = f.Angle,
                    ["deck_y"] = f.DeckBaseY,
                    ["slope_z"] = f.SlopeZ,
                    ["half_len"] = f.HalfLen,
                    ["half_width"] = f.HalfWidth,
                });
            }
            return arr;
        }

        public GArray GetToriiSpots()
        {
            var arr = new GArray();
            var map = ActiveMap;
            if (map == null) return arr;
            for (int i = 0; i < map.ToriiSpots.Count; i++)
            {
                var t = map.ToriiSpots[i];
                arr.Add(new GDict { ["x"] = t.X, ["y"] = map.SampleHeight(t.X, t.Z), ["z"] = t.Z, ["angle"] = t.Angle });
            }
            return arr;
        }

        // =========================================================================
        // SNAPSHOT & EVENTS POLLING (LOCK-FREE)
        // =========================================================================

        public GDict PollSnapshot() => PollSnapshotInternal(-1);

        /// <summary>
        /// Team-filtered snapshot for multiplayer clients (masks enemy stealthed Shinobi/Jonin
        /// so clients cannot inspect stealthed enemy positions over the wire).
        /// </summary>
        public GDict PollSnapshotForTeam(int team) => PollSnapshotInternal(team);

        private GDict PollSnapshotInternal(int viewerTeam)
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
            result["winning_alliance_id"] = snap.WinningAllianceId;
            result["winning_teams_mask"] = (int)snap.WinningTeamsMask;
            result["diplomacy_mode"] = snap.DiplomacyMode;
            result["sacred_victory_team"] = snap.SacredVictoryTeam;
            result["sacred_victory_timer"] = snap.SacredVictoryTimer;
            result["victory_reason"] = snap.VictoryReason;
            result["player_count"] = snap.PlayerCount;
            result["fog_version"] = snap.FogVersion;
            result["sunmo_peace_timer"] = snap.SunmoPeaceTimer;
            result["sunmo_peace_caster_team"] = snap.SunmoPeaceCasterTeam;
            result["samurai_quest_phase"] = (int)snap.SamuraiQuestPhase;
            result["edoia_quest_phase"] = (int)snap.EdoiaQuestPhase;
            result["sim_ms"] = GetSimMs();

            // Strictly isolated per-team quest dialogs (viewerTeam >= 0 sees ONLY its own dialog!)
            int dlgTeam = viewerTeam >= 0
                ? Math.Clamp(viewerTeam, 0, TeamConstants.MaxPlayableTeams - 1)
                : Math.Clamp(_localTeam, 0, TeamConstants.MaxPlayableTeams - 1);

            // Dynamic Supply-and-Demand Market Quotes (per-team commission + Era IV 0%)
            var qWood = RtsSimulation.GetMarketQuote(snap, dlgTeam, ResourceKind.Wood);
            var qFood = RtsSimulation.GetMarketQuote(snap, dlgTeam, ResourceKind.Food);
            var qStone = RtsSimulation.GetMarketQuote(snap, dlgTeam, ResourceKind.Stone);
            result["market_wood_price"] = qWood.basePrice;
            result["market_food_price"] = qFood.basePrice;
            result["market_stone_price"] = qStone.basePrice;
            result["market_fee_pct"] = qWood.feePct;
            result["market_buy_wood"] = qWood.buyGold;
            result["market_sell_wood"] = qWood.sellGold;
            result["market_buy_food"] = qFood.buyGold;
            result["market_sell_food"] = qFood.sellGold;
            result["market_buy_stone"] = qStone.buyGold;
            result["market_sell_stone"] = qStone.sellGold;
            result["town_guard_cd"] = ((uint)dlgTeam < (uint)snap.Players.Length) ? snap.Players[dlgTeam].TownGuardCooldown : 0f;
            result["commander_cd"] = ((uint)dlgTeam < (uint)snap.Players.Length) ? snap.Players[dlgTeam].CommanderCooldown : 0f;
            result["has_commander"] = ((uint)dlgTeam < (uint)snap.Players.Length) && snap.Players[dlgTeam].HasActiveCommander;

            var teamDialogsDict = new GDict();
            for (int t = 0; t < TeamConstants.MaxPlayableTeams && t < snap.TeamDialogs.Length; t++)
            {
                if (viewerTeam >= 0 && t != dlgTeam) continue;
                ref readonly var td = ref snap.TeamDialogs[t];
                if (!td.HasDialog) continue;
                teamDialogsDict[t.ToString()] = new GDict
                {
                    ["id"] = td.Id,
                    ["team"] = td.Team,
                    ["speaker"] = td.Speaker,
                    ["title"] = td.Title,
                    ["text"] = td.Text,
                    ["quest_kind"] = td.QuestKind,
                    ["target_x"] = td.TargetX,
                    ["target_z"] = td.TargetZ,
                    ["has_target"] = td.HasTarget,
                    ["quest_id"] = td.QuestId,
                    ["accept_label"] = td.AcceptLabel,
                    ["decline_label"] = td.DeclineLabel,
                    ["can_accept"] = td.CanAccept,
                };
            }
            result["team_dialogs"] = teamDialogsDict;

            if (dlgTeam < snap.TeamDialogs.Length && snap.TeamDialogs[dlgTeam].HasDialog)
            {
                ref readonly var ld = ref snap.TeamDialogs[dlgTeam];
                result["dialog_id"] = ld.Id;
                result["dialog_owner_team"] = ld.Team;
                result["dialog_speaker"] = ld.Speaker;
                result["dialog_title"] = ld.Title;
                result["dialog_text"] = ld.Text;
                result["dialog_quest_kind"] = ld.QuestKind;
                result["dialog_target_x"] = ld.TargetX;
                result["dialog_target_z"] = ld.TargetZ;
                result["dialog_has_target"] = ld.HasTarget;
                result["dialog_quest_id"] = ld.QuestId;
                result["dialog_accept_label"] = ld.AcceptLabel;
                result["dialog_decline_label"] = ld.DeclineLabel;
                result["dialog_can_accept"] = ld.CanAccept;
            }
            else
            {
                result["dialog_id"] = 0;
                result["dialog_owner_team"] = -1;
                result["dialog_speaker"] = "";
                result["dialog_title"] = "";
                result["dialog_text"] = "";
                result["dialog_quest_kind"] = "";
                result["dialog_target_x"] = 0f;
                result["dialog_target_z"] = 0f;
                result["dialog_has_target"] = false;
                result["dialog_quest_id"] = -1;
                result["dialog_accept_label"] = "";
                result["dialog_decline_label"] = "";
                result["dialog_can_accept"] = false;
            }

            // Units packed arrays (fast bulk transfer for 400+ units!)
            int rawULen = snap.Units.Length;
            int uLen = rawULen;
            if (viewerTeam >= 0)
            {
                uLen = 0;
                for (int i = 0; i < rawULen; i++)
                {
                    ref readonly var u = ref snap.Units[i];
                    if (u.Team != viewerTeam && (u.StatusFlags & UnitSnap.FlagStealthed) != 0)
                        continue;
                    uLen++;
                }
            }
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
            var uDanceDrainedBy = new int[uLen];
            var uDevourVictims = new int[uLen];
            var uDevourProg = new float[uLen];
            var uAtkProg = new float[uLen];
            var uEffAtk = new float[uLen];
            var uStances = new int[uLen];
            var uFormations = new int[uLen];
            var uOrders = new int[uLen];
            int outU = 0;
            for (int i = 0; i < rawULen; i++)
            {
                ref readonly var u = ref snap.Units[i];
                if (viewerTeam >= 0 && u.Team != viewerTeam && (u.StatusFlags & UnitSnap.FlagStealthed) != 0)
                    continue;
                uIds[outU] = u.Id;
                uKinds[outU] = (int)u.Kind;
                uTeams[outU] = u.Team;
                uPos[outU] = new Vector3(u.X, u.Y, u.Z);
                uRot[outU] = u.Rotation;
                uHp[outU] = u.Hp;
                uMaxHp[outU] = u.MaxHp;
                uAnims[outU] = (int)u.AnimState;
                uAnimT[outU] = u.AnimTime;
                uFlags[outU] = unchecked((int)u.StatusFlags);
                uHeroLvl[outU] = u.HeroLevel;
                uHeroMana[outU] = u.HeroMana;
                uHeroMaxMana[outU] = u.HeroMaxMana;
                uPossessingIds[outU] = u.PossessingTargetId;
                uPossessProg[outU] = u.PossessProgress;
                uBeingPossessedBy[outU] = u.BeingPossessedById;
                uDanceDrainedBy[outU] = u.DanceDrainedById;
                uDevourVictims[outU] = u.DevourVictimId;
                uDevourProg[outU] = u.DevourProgress;
                uAtkProg[outU] = u.AttackProgress;
                uEffAtk[outU] = u.EffectiveAttack;
                uStances[outU] = (int)u.Stance;
                uFormations[outU] = (int)u.Formation;
                uOrders[outU] = (int)u.OrderKind;
                outU++;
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
            result["unit_dance_drained_by"] = uDanceDrainedBy;
            result["unit_devour_victim_ids"] = uDevourVictims;
            result["unit_devour_progress"] = uDevourProg;
            result["unit_attack_progress"] = uAtkProg;
            result["unit_effective_atk"] = uEffAtk;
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
            var bFood = new float[bLen];
            var bMaxFood = new float[bLen];
            var bEntIds = new int[bLen];
            var bHasRally = new int[bLen];
            var bRallyX = new float[bLen];
            var bRallyZ = new float[bLen];
            var bRallyKind = new int[bLen];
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
                bFood[i] = b.FoodRemaining;
                bMaxFood[i] = b.MaxFood;
                bEntIds[i] = b.EnterpriseId;
                bHasRally[i] = b.HasRallyPoint ? 1 : 0;
                bRallyX[i] = b.RallyX;
                bRallyZ[i] = b.RallyZ;
                bRallyKind[i] = (int)b.RallyTargetKind;
                int fl = 0;
                if (b.IsConstructed) fl |= 1;
                if (b.DemonBurning) fl |= 2;
                if (b.GateLocked) fl |= 4;
                if (b.GateOpenProgress > 0.5f) fl |= 8;
                if ((b.VisualUpgradeMask & 1) != 0) fl |= 16; // Fortified Masonry / Durability upgrade
                if ((b.VisualUpgradeMask & 2) != 0) fl |= 32; // Defensive Firepower / Damage upgrade
                if ((b.VisualUpgradeMask & 4) != 0) fl |= 64; // Final-Level Sengoku Cannon Tower
                if (b.IsStormDamaged) fl |= 128; // Weather-cracked neutral village building needing repair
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
            result["bldg_food_remaining"] = bFood;
            result["bldg_max_food"] = bMaxFood;
            result["bldg_enterprise_ids"] = bEntIds;
            result["bldg_has_rally"] = bHasRally;
            result["bldg_rally_x"] = bRallyX;
            result["bldg_rally_z"] = bRallyZ;
            result["bldg_rally_kind"] = bRallyKind;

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
            var aFood = new float[aLen];
            var aDead = new byte[aLen];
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
                aFood[i] = a.FoodRemaining;
                aDead[i] = (byte)(a.Dead ? 1 : 0);
            }
            result["animal_count"] = aLen;
            result["animal_ids"] = aIds;
            result["animal_kinds"] = aKinds;
            result["animal_positions"] = aPos;
            result["animal_rotations"] = aRot;
            result["animal_hp"] = aHp;
            result["animal_max_hp"] = aMaxHp;
            result["animal_anims"] = aAnims;
            result["animal_food_remaining"] = aFood;
            result["animal_dead"] = aDead;

            // Projectiles packed arrays
            int pLen = snap.Projectiles.Length;
            var pIds = new int[pLen];
            var pKinds = new int[pLen];
            var pTeams = new int[pLen];
            var pPos = new Vector3[pLen];
            var pTargets = new Vector3[pLen];
            var pProg = new float[pLen];
            var pFlaming = new byte[pLen];
            for (int i = 0; i < pLen; i++)
            {
                ref readonly var p = ref snap.Projectiles[i];
                pIds[i] = p.Id;
                pKinds[i] = (int)p.Kind;
                pTeams[i] = p.Team;
                pPos[i] = new Vector3(p.X, p.Y, p.Z);
                pTargets[i] = new Vector3(p.TargetX, p.TargetY, p.TargetZ);
                pProg[i] = p.Progress;
                pFlaming[i] = p.IsFlaming ? (byte)1 : (byte)0;
            }
            result["proj_count"] = pLen;
            result["proj_ids"] = pIds;
            result["proj_kinds"] = pKinds;
            result["proj_teams"] = pTeams;
            result["proj_positions"] = pPos;
            result["proj_targets"] = pTargets;
            result["proj_progress"] = pProg;
            result["proj_flaming"] = pFlaming;

            // Players
            var playersArr = new GArray();
            for (int i = 0; i < snap.Players.Length; i++)
            {
                ref readonly var pl = ref snap.Players[i];
                string colorHex = ((uint)pl.Team < (uint)GameData.TeamColors.Length) ? GameData.TeamColors[pl.Team].Primary : "#7cb4ff";
                playersArr.Add(new GDict
                {
                    ["team"] = pl.Team,
                    ["alliance_id"] = pl.AllianceId,
                    ["has_market"] = pl.HasMarket,
                    ["allied_mask"] = (int)pl.AlliedMask,
                    ["pending_proposal_mask"] = (int)pl.PendingProposalFromMask,
                    ["color_hex"] = colorHex,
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
                    ["sunrise_cd"] = pl.SunriseCd,
                    ["brush_cooldowns"] = new GArray { pl.BloomCd, pl.ThunderCd, pl.GaleCd, pl.SunriseCd },
                    ["pop"] = pl.Population,
                    ["pop_cap"] = pl.PopCap,
                    ["max_pop_cap"] = pl.MaxPopCap,
                    ["demon_count"] = pl.DemonCount,
                    ["demon_cap"] = pl.DemonCap,
                    ["alignment"] = pl.Alignment,
                    ["prayer_cd"] = pl.AltarPrayerCooldown,
                    ["guard_cd"] = pl.TownGuardCooldown,
                    ["town_guard_cd"] = pl.TownGuardCooldown,
                    ["commander_cd"] = pl.CommanderCooldown,
                    ["has_commander"] = pl.HasActiveCommander,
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

            var wavesArr = new GArray();
            for (int i = 0; i < snap.TsunamiWaves.Length; i++)
            {
                ref readonly var w = ref snap.TsunamiWaves[i];
                wavesArr.Add(new GDict
                {
                    ["id"] = w.Id, ["team"] = w.Team, ["pos"] = new Vector3(w.X, w.Y, w.Z),
                    ["dir_x"] = w.DirX, ["dir_z"] = w.DirZ, ["width"] = w.Width,
                    ["age"] = w.Age, ["max_life"] = w.MaxLife, ["is_blood"] = w.IsBlood,
                });
            }
            result["tsunami_waves"] = wavesArr;

            var blizzArr = new GArray();
            for (int i = 0; i < snap.BlizzardZones.Length; i++)
            {
                ref readonly var bz = ref snap.BlizzardZones[i];
                blizzArr.Add(new GDict
                {
                    ["id"] = bz.Id, ["team"] = bz.Team,
                    ["pos"] = new Vector3(bz.X, 0f, bz.Z),
                    ["radius"] = bz.Radius, ["progress"] = bz.Progress, ["time_remaining"] = bz.TimeRemaining,
                });
            }
            result["blizzard_zones"] = blizzArr;

            var treasArr = new GArray();
            for (int i = 0; i < snap.Treasures.Length; i++)
            {
                ref readonly var t = ref snap.Treasures[i];
                treasArr.Add(new GDict
                {
                    ["id"] = t.Id, ["kind"] = (int)t.Kind, ["pos"] = new Vector3(t.X, t.Y, t.Z),
                    ["rotation"] = t.Rotation, ["claimed"] = t.Claimed, ["claimed_by"] = t.ClaimedBy,
                    ["name"] = t.Name, ["reward_text"] = t.RewardSummary, ["guardians_alive"] = t.GuardiansAlive,
                });
            }
            result["treasures"] = treasArr;

            result["sacred_sites"] = BuildSacredSitesArray(snap.SacredSites, sim.Map);
            result["solar_reveals"] = BuildSolarRevealsArray(snap.SolarReveals);

            // Strictly isolated per-team quest discovery: each player sees ONLY quests they discovered!
            int teamBit = 1 << dlgTeam;
            var entArr = new GArray();
            for (int i = 0; i < snap.Enterprises.Length; i++)
            {
                ref readonly var e = ref snap.Enterprises[i];
                bool discoveredByViewer = ((e.DiscoveredMask & teamBit) != 0) || (e.Status == 2 && e.AlliedTeam == dlgTeam);
                if (!discoveredByViewer) continue;
                entArr.Add(new GDict
                {
                    ["id"] = e.Id,
                    ["kind"] = (int)e.Kind,
                    ["name"] = e.Name,
                    ["x"] = e.X,
                    ["z"] = e.Z,
                    ["building_id"] = e.BuildingId,
                    ["status"] = (int)e.Status,
                    ["allied_team"] = e.AlliedTeam,
                    ["resource_remaining"] = e.ResourceRemaining,
                    ["max_resource"] = e.MaxResource,
                    ["workers_count"] = e.WorkersCount,
                    ["max_workers"] = e.MaxWorkers,
                    ["task_kind"] = e.TaskKind,
                    ["req_wood"] = e.ReqWood,
                    ["req_food"] = e.ReqFood,
                    ["req_stone"] = e.ReqStone,
                    ["req_gold"] = e.ReqGold,
                    ["threats_alive"] = e.ThreatsAlive,
                    ["threats_are_bandits"] = e.ThreatsAreBandits,
                    ["threat_x"] = e.ThreatX,
                    ["threat_z"] = e.ThreatZ,
                    ["desc"] = e.Description,
                });
            }
            result["enterprises"] = entArr;

            var hintsArr = new GArray();
            for (int i = 0; i < snap.QuestHints.Length; i++)
            {
                ref readonly var h = ref snap.QuestHints[i];
                if ((h.DiscoveredMask & teamBit) == 0) continue;
                hintsArr.Add(new GDict
                {
                    ["id"] = h.Id,
                    ["kind"] = h.Kind,
                    ["x"] = h.X,
                    ["z"] = h.Z,
                    ["active"] = h.Active,
                    ["completed"] = h.Completed,
                });
            }
            result["quest_hints"] = hintsArr;
            return result;
        }

        private GArray BuildSacredSitesArray(SacredSiteSnap[] sites, MapData? map)
        {
            var arr = new GArray();
            for (int i = 0; i < sites.Length; i++)
            {
                ref readonly var s = ref sites[i];
                float y = map != null ? map.SampleHeight(s.X, s.Z) : 0f;
                arr.Add(new GDict
                {
                    ["id"] = s.Id,
                    ["x"] = s.X,
                    ["z"] = s.Z,
                    ["y"] = y,
                    ["name"] = s.Name,
                    ["owner_team"] = s.OwnerTeam,
                    ["capturing_team"] = s.CapturingTeam,
                    ["progress"] = s.Progress,
                    ["contested"] = s.Contested,
                    ["radius"] = s.Radius,
                });
            }
            return arr;
        }

        private static GArray BuildSolarRevealsArray(SolarRevealSnap[] reveals)
        {
            var arr = new GArray();
            for (int i = 0; i < reveals.Length; i++)
            {
                ref readonly var b = ref reveals[i];
                arr.Add(new GDict
                {
                    ["id"] = b.Id,
                    ["team"] = b.Team,
                    ["x"] = b.X,
                    ["z"] = b.Z,
                    ["radius"] = b.Radius,
                    ["time_remaining"] = b.TimeRemaining,
                });
            }
            return arr;
        }

        public bool IsTrainingMode() => _sim != null && _sim.Config.Mode == GameMode.Training;

        public bool IsTutorialMode() => _sim != null && _sim.Config.Mode == GameMode.Tutorial;

        public Vector3 GetTutorialScoutCampPos()
        {
            var sim = _sim;
            if (sim == null) return Vector3.Zero;
            var pos = sim.TutorialScoutCampPos;
            float y = sim.Map.SampleHeight(pos.X, pos.Z);
            return new Vector3(pos.X, y, pos.Z);
        }

        public int GetTutorialScoutsRemaining()
        {
            var sim = _sim;
            if (sim == null) return 0;
            int alive = 0;
            foreach (int sid in sim.TutorialScoutIds)
            {
                foreach (var u in sim.Units)
                {
                    if (u.Id == sid && u.Hp > 0f) { alive++; break; }
                }
            }
            return alive;
        }

        public void CmdTutorialGrantBonus(int wood, int food, int gold, int stone, float spirit)
        {
            lock (_lifecycleLock)
            {
                _sim?.GrantTutorialBonus(0, wood, food, gold, stone, spirit);
            }
        }

        public Vector3 GetNearestTutorialQuestPos()
        {
            var sim = _sim;
            if (sim == null) return Vector3.Zero;
            var bp = sim.Map.PlayerBases[0];
            float bestX = bp.X + 36f;
            float bestZ = bp.Z + 12f;
            float bestD = float.MaxValue;
            void Consider(float x, float z)
            {
                float d = MathF.Sqrt((x - bp.X) * (x - bp.X) + (z - bp.Z) * (z - bp.Z));
                if (d > 10f && d < bestD)
                {
                    bestD = d;
                    bestX = x;
                    bestZ = z;
                }
            }
            for (int i = 0; i < sim.Enterprises.Count; i++)
            {
                var ent = sim.Enterprises[i];
                if (ent.Status != 3) Consider(ent.X, ent.Z);
            }
            if (sim.SamuraiQuest != null && sim.SamuraiQuest.Phase != SamuraiQuestPhase.Completed)
                Consider(sim.SamuraiQuest.HousePos.X, sim.SamuraiQuest.HousePos.Z);
            if (sim.EdoiaQuest != null && sim.EdoiaQuest.Phase != EdoiaQuestPhase.Completed)
                Consider(sim.EdoiaQuest.EdoiaCenter.X, sim.EdoiaQuest.EdoiaCenter.Z);
            float y = sim.Map.SampleHeight(bestX, bestZ);
            return new Vector3(bestX, y, bestZ);
        }

        public GArray GetQuestLog() => GetQuestLogForTeam(Math.Clamp(_localTeam, 0, 4));

        public GArray GetQuestLogForTeam(int viewerTeam)
        {
            var arr = new GArray();
            var sim = _sim;
            if (sim == null) return arr;
            int team = Math.Clamp(viewerTeam, 0, 4);

            // 1. Samurai Captive Wife Quest (strictly per-team discovered!)
            var sq = sim.SamuraiQuest;
            if (sq != null && sq.Phase != SamuraiQuestPhase.Completed &&
                sq.DiscoveredByTeam[team])
            {
                string statusTxt = sq.Phase switch
                {
                    SamuraiQuestPhase.Inactive => "Доступно: найдите усадьбу самурая",
                    SamuraiQuestPhase.Active => $"Разбойников осталось: {sq.BanditsAlive}",
                    SamuraiQuestPhase.Rescued => "Проводите спасённую жену к дому самурая",
                    SamuraiQuestPhase.WifeDead => "Пленница погибла — самурай в ярости",
                    SamuraiQuestPhase.Hostile => "Обезумевший самурай вышел на тропу мести",
                    _ => "",
                };
                Vec2 pos = (sq.Phase == SamuraiQuestPhase.Active) ? sq.CampPos : sq.HousePos;
                arr.Add(new GDict
                {
                    ["id"] = "samurai_wife",
                    ["kind"] = "samurai",
                    ["title"] = "Пленница разбойников",
                    ["status"] = statusTxt,
                    ["desc"] = "Разбойники похитили жену самурая и привязали её к столбу в своём лагере. Перебейте бандитов и проводите её живой к дому мужа. Награда: +300 золота, +250 риса, +200 дерева, +80 Кицунэ.",
                    ["x"] = pos.X,
                    ["z"] = pos.Z,
                    ["active"] = sq.Phase != SamuraiQuestPhase.Inactive,
                    ["quest_id"] = -1,
                });
            }

            // 2. Edoia Pacifists & Shumon Nomads (strictly per-team discovered!)
            var eq = sim.EdoiaQuest;
            if (eq != null && eq.Phase != EdoiaQuestPhase.Completed &&
                eq.DiscoveredByTeam[team])
            {
                string statusTxt = eq.Phase switch
                {
                    EdoiaQuestPhase.Inactive => "Доступно: посетите город Эдуя",
                    EdoiaQuestPhase.Active => $"Целей Шумонов осталось: {eq.ShumonRemaining}",
                    EdoiaQuestPhase.ReadyTurnIn => "Вернитесь к Эдуя за Даром Суньмо!",
                    _ => "",
                };
                Vec2 pos = (eq.Phase == EdoiaQuestPhase.Active) ? eq.ShumonCenter : eq.EdoiaCenter;
                arr.Add(new GDict
                {
                    ["id"] = "edoia_shumon",
                    ["kind"] = "edoia",
                    ["title"] = "Племя Эдуя и Шумоны",
                    ["status"] = statusTxt,
                    ["desc"] = "Разгромите стойбище кочевников Шумонов и вернитесь к жрице Суньмо. Награда: +420 золота, +360 риса, +280 дерева, +150 камня, +100 Кицунэ и способность «Дар Суньмо» [U].",
                    ["x"] = pos.X,
                    ["z"] = pos.Z,
                    ["active"] = eq.Phase != EdoiaQuestPhase.Inactive,
                    ["quest_id"] = -1,
                });
            }

            // 3. Neutral Enterprises (strictly per-team discovered!)
            for (int i = 0; i < sim.Enterprises.Count; i++)
            {
                var ent = sim.Enterprises[i];
                if (ent.Status == 3) continue;
                bool done = ent.Status == 2;
                if (!ent.DiscoveredByTeam[team] && !(done && ent.AlliedTeam == team)) continue;
                string crisisTag = ent.TaskKind == "repair" ? "repair" : (ent.ThreatUnitIds.Count > 0 ? "bandits" : "wolves");
                string statusTxt;
                if (done) statusTxt = "Союз заключён (+35% добычи)";
                else if (ent.TaskKind == "repair") statusTxt = "Требуется ремонт крестьянами (ПКМ)";
                else if (ent.ThreatUnitIds.Count > 0) statusTxt = $"Бандитов: {ent.ThreatsAlive} (жители на столбах)";
                else statusTxt = $"Волков: {ent.ThreatsAlive} (жители в домах)";
                Vec2 pos = (!done && ent.TaskKind == "hunt" && ent.ThreatsAlive > 0) ? ent.ThreatCenter : new Vec2(ent.X, ent.Z);
                arr.Add(new GDict
                {
                    ["id"] = $"ent_{ent.Id}",
                    ["kind"] = crisisTag,
                    ["title"] = ent.Name,
                    ["status"] = statusTxt,
                    ["desc"] = ent.Description,
                    ["x"] = pos.X,
                    ["z"] = pos.Z,
                    ["active"] = ent.Status == 1,
                    ["done"] = done,
                    ["quest_id"] = ent.Id,
                });
            }

            // 4. Storm-Damaged Peasant Hamlets (strictly per-team discovered!)
            var pqs = sim.PeasantQuests;
            for (int i = 0; i < pqs.Count; i++)
            {
                var pq = pqs[i];
                if (pq.Status != 1 || !pq.DiscoveredByTeam[team]) continue;
                arr.Add(new GDict
                {
                    ["id"] = $"hamlet_{pq.Id}",
                    ["kind"] = "repair",
                    ["title"] = pq.Title,
                    ["status"] = "Почините повреждённые бурей дома (ПКМ крестьянами)",
                    ["desc"] = pq.Description,
                    ["x"] = pq.X,
                    ["z"] = pq.Z,
                    ["active"] = true,
                    ["done"] = false,
                    ["quest_id"] = -1,
                });
            }

            return arr;
        }

        public GArray GetSacredSites()
        {
            var sim = _sim;
            if (sim != null)
                return BuildSacredSitesArray(sim.GetLatestSnapshot().SacredSites, sim.Map);
            lock (_clientWorldLock)
                return BuildSacredSitesArray(_clientWorldState.SacredSites, _clientMap);
        }

        public GArray GetSolarRevealBeacons()
        {
            var sim = _sim;
            if (sim != null)
                return BuildSolarRevealsArray(sim.GetLatestSnapshot().SolarReveals);
            lock (_clientWorldLock)
                return BuildSolarRevealsArray(_clientWorldState.SolarReveals);
        }

        public GDict GetHudState()
        {
            int team = Math.Clamp(_localTeam, 0, TeamConstants.MaxPlayableTeams - 1);
            var sim = _sim;
            if (sim != null)
            {
                var snap = sim.GetLatestSnapshot();
                return BuildHudStateDict(team, snap.Winner, snap.WinningAllianceId, snap.WinningTeamsMask,
                    snap.DiplomacyMode, snap.PlayerCount, snap.SacredVictoryTeam, snap.SacredVictoryTimer,
                    snap.VictoryReason, snap.Players, snap.SacredSites);
            }
            lock (_clientWorldLock)
            {
                if (!_clientWorldState.HasKeyframe)
                    return new GDict();
                return BuildHudStateDict(team, _clientWorldState.Winner, _clientWorldState.WinningAllianceId,
                    _clientWorldState.WinningTeamsMask, _clientWorldState.DiplomacyMode, _clientWorldState.PlayerCount,
                    _clientWorldState.SacredVictoryTeam, _clientWorldState.SacredVictoryTimer,
                    _clientWorldState.VictoryReason, _clientWorldState.Players, _clientWorldState.SacredSites);
            }
        }

        private static GDict BuildHudStateDict(
            int team, int winner, int winningAllianceId, byte winningTeamsMask, bool diplomacyMode, int playerCount,
            int sacredVictoryTeam, float sacredVictoryTimer,
            string victoryReason, PlayerSnap[] players, SacredSiteSnap[] sites)
        {
            int owned = 0;
            byte localAlliedMask = (byte)(1 << team);
            int localAllianceId = team + 1;
            byte localPendingMask = 0;
            if ((uint)team < (uint)players.Length)
            {
                localAlliedMask = players[team].AlliedMask;
                localAllianceId = players[team].AllianceId;
                localPendingMask = players[team].PendingProposalFromMask;
            }
            for (int i = 0; i < sites.Length; i++)
            {
                int ot = sites[i].OwnerTeam;
                if (ot == team || (ot >= 0 && ot < TeamConstants.MaxPlayableTeams && (localAlliedMask & (1 << ot)) != 0))
                    owned++;
            }

            float bloomCd = 0f, thunderCd = 0f, galeCd = 0f, sunriseCd = 0f, townGuardCd = 0f;
            float brushCostMult = 1.0f;
            float spirit = 0f, maxSpirit = 150f, alignment = 0f;
            int age = 1, pop = 0, popCap = 0, demonCount = 0, demonCap = 15;
            int wood = 0, food = 0, gold = 0, stone = 0;
            bool hasMarket = false;
            if ((uint)team < (uint)players.Length)
            {
                ref readonly var pl = ref players[team];
                bloomCd = pl.BloomCd;
                thunderCd = pl.ThunderCd;
                galeCd = pl.GaleCd;
                sunriseCd = pl.SunriseCd;
                townGuardCd = pl.TownGuardCooldown;
                brushCostMult = GameData.GetCiv(pl.Civ).Modifiers.BrushCostMultiplier;
                spirit = pl.Spirit;
                maxSpirit = pl.MaxSpirit;
                alignment = pl.Alignment;
                age = pl.Age;
                pop = pl.Population;
                popCap = pl.PopCap;
                demonCount = pl.DemonCount;
                demonCap = pl.DemonCap;
                hasMarket = pl.HasMarket;
                wood = (int)MathF.Floor(pl.Resources.Wood);
                food = (int)MathF.Floor(pl.Resources.Food);
                gold = (int)MathF.Floor(pl.Resources.Gold);
                stone = (int)MathF.Floor(pl.Resources.Stone);
            }

            var playersInfo = new GArray();
            int activeCap = Math.Clamp(playerCount, 2, TeamConstants.MaxPlayableTeams);
            for (int i = 0; i < activeCap && i < players.Length; i++)
            {
                ref readonly var p = ref players[i];
                string colHex = ((uint)p.Team < (uint)GameData.TeamColors.Length) ? GameData.TeamColors[p.Team].Primary : "#7cb4ff";
                playersInfo.Add(new GDict
                {
                    ["team"] = p.Team,
                    ["name"] = p.Name,
                    ["civ"] = EnumCodec.ToKey(p.Civ),
                    ["alliance_id"] = p.AllianceId,
                    ["defeated"] = p.Defeated,
                    ["has_market"] = p.HasMarket,
                    ["allied_mask"] = (int)p.AlliedMask,
                    ["pending_proposal_mask"] = (int)p.PendingProposalFromMask,
                    ["color_hex"] = colHex,
                });
            }

            return new GDict
            {
                ["local_team"] = team,
                ["local_alliance_id"] = localAllianceId,
                ["local_allied_mask"] = (int)localAlliedMask,
                ["local_pending_proposal_mask"] = (int)localPendingMask,
                ["local_has_market"] = hasMarket,
                ["diplomacy_mode"] = diplomacyMode,
                ["player_count"] = activeCap,
                ["players_info"] = playersInfo,
                ["winner"] = winner,
                ["winning_alliance_id"] = winningAllianceId,
                ["winning_teams_mask"] = (int)winningTeamsMask,
                ["brush_cooldowns"] = new GArray { bloomCd, thunderCd, galeCd, sunriseCd },
                ["brush_cost_mult"] = brushCostMult,
                ["town_guard_cd"] = townGuardCd,
                ["sacred_victory_team"] = sacredVictoryTeam,
                ["sacred_victory_timer"] = sacredVictoryTimer,
                ["victory_reason"] = victoryReason ?? "",
                ["sacred_sites_owned"] = owned,
                ["sacred_sites_total"] = sites.Length,
                ["spirit"] = spirit,
                ["max_spirit"] = maxSpirit,
                ["age"] = age,
                ["pop"] = pop,
                ["pop_cap"] = popCap,
                ["demon_count"] = demonCount,
                ["demon_cap"] = demonCap,
                ["wood"] = wood,
                ["food"] = food,
                ["gold"] = gold,
                ["stone"] = stone,
                ["alignment"] = alignment,
            };
        }

        public byte[] SerializeWorldSnapshot()
        {
            var sim = _sim;
            if (sim == null) return Array.Empty<byte>();
            var snap = sim.GetLatestSnapshot();
            _lastSerializedWorldSnap = snap;
            return WorldSnapshotCodec.SerializeKeyframe(snap);
        }

        public byte[] SerializeWorldSnapshotDelta()
        {
            var sim = _sim;
            if (sim == null) return Array.Empty<byte>();
            var snap = sim.GetLatestSnapshot();
            var bytes = WorldSnapshotCodec.SerializeDelta(snap, _lastSerializedWorldSnap);
            _lastSerializedWorldSnap = snap;
            return bytes;
        }

        public bool ApplyWorldSnapshot(byte[] data)
        {
            lock (_clientWorldLock)
                return WorldSnapshotCodec.Apply(data, _clientWorldState);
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
                    var bStats = GameData.GetBuilding(b.Kind);
                    var garrArr = new GArray();
                    for (int ui = 0; ui < snap.Units.Length; ui++)
                    {
                        ref readonly var u = ref snap.Units[ui];
                        if (u.GarrisonedInId == b.Id && u.Hp > 0f)
                        {
                            garrArr.Add(new GDict
                            {
                                ["id"] = u.Id,
                                ["kind"] = (int)u.Kind,
                                ["hp"] = u.Hp,
                                ["max_hp"] = u.MaxHp,
                            });
                        }
                    }
                    return new GDict
                    {
                        ["queue_count"] = b.QueueCount,
                        ["progress"] = b.FrontQueueProgress,
                        ["total"] = b.FrontQueueTotal,
                        ["garrison_count"] = b.GarrisonCount,
                        ["garrison_cap"] = bStats.GarrisonCap,
                        ["town_bell_active"] = b.TownBellActive,
                        ["garrisoned_units"] = garrArr,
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
        // THREAD-SAFE COMMAND API (SINGLEPLAYER -> _localTeam, MULTIPLAYER -> team)
        // All Cmd*ForTeam methods enforce strict host-side team ownership validation!
        // =========================================================================

        public void CmdMoveForTeam(int team, int[] ids, float x, float z, bool attackMove = false, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Move, Team = team, EnforceTeamOwnership = true, Ids = ids, X = x, Z = z, Flag = attackMove, Queued = queued });
        }

        public void CmdMoveFormationSlotsForTeam(int team, int[] unitIds, float[] targetXs, float[] targetZs, float[] targetRots, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand
            {
                Kind = SimCommandKind.MoveFormationSlots,
                Team = team,
                EnforceTeamOwnership = true,
                Ids = unitIds,
                TargetXs = targetXs,
                TargetZs = targetZs,
                TargetRots = targetRots,
                Queued = queued,
            });
        }

        public void CmdAttackUnitForTeam(int team, int[] ids, int targetId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AttackUnit, Team = team, EnforceTeamOwnership = true, Ids = ids, EntityId = targetId, Queued = queued });
        }

        public void CmdAttackBuildingForTeam(int team, int[] ids, int targetId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AttackBuilding, Team = team, EnforceTeamOwnership = true, Ids = ids, EntityId = targetId, Queued = queued });
        }

        public void CmdHuntAnimalForTeam(int team, int[] ids, int animalId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.HuntAnimal, Team = team, EnforceTeamOwnership = true, Ids = ids, EntityId = animalId, Queued = queued });
        }

        public void CmdGatherForTeam(int team, int[] ids, int resourceId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Gather, Team = team, EnforceTeamOwnership = true, Ids = ids, EntityId = resourceId, Queued = queued });
        }

        public void CmdGatherFarmForTeam(int team, int[] ids, int farmId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.GatherFarm, Team = team, EnforceTeamOwnership = true, Ids = ids, EntityId = farmId, Queued = queued });
        }

        public GDict CheckCanPlaceBuilding(int team, string bldgKey, float x, float z, bool isSandbox = false)
        {
            var sim = _sim;
            string normKey = (bldgKey ?? "").Trim().ToLowerInvariant();
            if (normKey == "tc") normKey = "town_center";
            else if (normKey == "tower") normKey = "watch_tower";
            if (!EnumCodec.TryParseBuilding(normKey, out var bk))
                return new GDict { ["ok"] = false, ["reason"] = "Неизвестная постройка" };

            if (sim == null)
            {
                // Multiplayer client fallback: validate locally against client terrain height & bounds
                var cmap = _clientMap;
                if (cmap != null)
                {
                    if (MathF.Abs(x) > MapData.MapHalf - 6f || MathF.Abs(z) > MapData.MapHalf - 6f)
                        return new GDict { ["ok"] = false, ["reason"] = "За границей карты" };
                    if (cmap.IsWater(x, z) || cmap.SampleHeight(x, z) < 0.2f || cmap.SampleNormal(x, z).Y < 0.8f)
                        return new GDict { ["ok"] = false, ["reason"] = "Неровная почва или вода" };
                }
                return new GDict { ["ok"] = true, ["reason"] = "" };
            }

            if (isSandbox)
            {
                if (MathF.Abs(x) > MapData.MapHalf - 5f || MathF.Abs(z) > MapData.MapHalf - 5f)
                    return new GDict { ["ok"] = false, ["reason"] = "За границей карты" };
                if (sim.Map.IsWater(x, z) || sim.Map.SampleHeight(x, z) < 0.12f)
                    return new GDict { ["ok"] = false, ["reason"] = "Глубокая вода" };
                return new GDict { ["ok"] = true, ["reason"] = "" };
            }

            bool ok = sim.CanPlaceBuilding(team, bk, x, z, out string reason);
            if (ok && team >= 0 && team < sim.Players.Length)
            {
                var stats = GameData.GetBuilding(bk);
                if (!sim.Players[team].Resources.CanAfford(stats.Cost))
                {
                    // Account for clan/tech wood discount approximation safely: let CanPlaceBuilding pass if affordable or warn gently
                    if (sim.Players[team].Resources.Food < stats.Cost.Food ||
                        sim.Players[team].Resources.Gold < stats.Cost.Gold ||
                        sim.Players[team].Resources.Stone < stats.Cost.Stone ||
                        sim.Players[team].Resources.Wood < stats.Cost.Wood * 0.5f)
                    {
                        return new GDict { ["ok"] = false, ["reason"] = "Недостаточно ресурсов" };
                    }
                }
            }
            return new GDict { ["ok"] = ok, ["reason"] = reason ?? "" };
        }

        public void CmdBuildForTeam(int team, int[] builderIds, string bldgKind, float x, float z, float rot = 0f, bool queued = false)
        {
            if (EnumCodec.TryParseBuilding(bldgKind, out var bk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Build, Team = team, EnforceTeamOwnership = true, Ids = builderIds, BuildingKind = bk, X = x, Z = z, Rotation = rot, Queued = queued });
        }

        public void CmdRepairForTeam(int team, int[] builderIds, int buildingId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Repair, Team = team, EnforceTeamOwnership = true, Ids = builderIds, EntityId = buildingId, Queued = queued });
        }

        public void CmdTrainForTeam(int team, int bldgId, string unitKind)
        {
            if (EnumCodec.TryParseUnit(unitKind, out var uk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Train, Team = team, EnforceTeamOwnership = true, EntityId = bldgId, UnitKind = uk });
        }

        public void CmdResearchForTeam(int team, int bldgId, string techId)
        {
            if (EnumCodec.TryParseTech(techId, out var tid))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Research, Team = team, EnforceTeamOwnership = true, EntityId = bldgId, TechId = tid });
        }

        public void CmdAgeUpForTeam(int team, int bldgId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AgeUp, Team = team, EnforceTeamOwnership = true, EntityId = bldgId });
        }

        public void CmdCastBrushForTeam(int team, string powerId, float x, float z)
        {
            if (EnumCodec.TryParseBrush(powerId, out var bp))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CastBrush, Team = team, EnforceTeamOwnership = true, BrushPower = bp, X = x, Z = z });
        }

        public void CmdCastHeroSkillForTeam(int team, int heroId, int slotIndex, float x, float z, int targetUnitId = -1)
        {
            _sim?.EnqueueCommand(new SimCommand
            {
                Kind = SimCommandKind.CastHeroSkill, Team = team, EnforceTeamOwnership = true, EntityId = heroId,
                SlotIndex = slotIndex, X = x, Z = z, Flag = targetUnitId >= 0, Rotation = targetUnitId
            });
        }

        public void CmdPrayAltarForTeam(int team, int altarId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.PrayAltar, Team = team, EnforceTeamOwnership = true, EntityId = altarId });
        }

        public void CmdToggleGateLockForTeam(int team, int gateId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.ToggleGateLock, Team = team, EnforceTeamOwnership = true, EntityId = gateId });
        }

        public void CmdSetStanceForTeam(int team, int[] ids, string stance)
        {
            EnumCodec.TryParseStance(stance, out var st);
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetStance, Team = team, EnforceTeamOwnership = true, Ids = ids, Stance = st });
        }

        public void CmdSetFormationForTeam(int team, int[] ids, string formation)
        {
            EnumCodec.TryParseFormation(formation, out var form);
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetFormation, Team = team, EnforceTeamOwnership = true, Ids = ids, Formation = form });
        }

        public void CmdTradeForTeam(int team, string resource, bool buy)
        {
            if (EnumCodec.TryParseResource(resource, out var rk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Trade, Team = team, EnforceTeamOwnership = true, ResourceKind = rk, Flag = buy });
        }

        public void CmdSendTributeForTeam(int team, int toTeam, string resource, int amount)
        {
            if (EnumCodec.TryParseResource(resource, out var rk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.MarketTribute, Team = team, EnforceTeamOwnership = true, TargetId = toTeam, ResourceKind = rk, X = amount });
        }

        public void CmdProposeDiplomacyForTeam(int team, int targetTeam)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DiplomacyPropose, Team = team, EnforceTeamOwnership = true, TargetId = targetTeam });
        }

        public void CmdRespondDiplomacyForTeam(int team, int proposerTeam, bool accept)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DiplomacyRespond, Team = team, EnforceTeamOwnership = true, TargetId = proposerTeam, Flag = accept });
        }

        public void CmdBreakDiplomacyForTeam(int team, int partnerTeam)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DiplomacyBreak, Team = team, EnforceTeamOwnership = true, TargetId = partnerTeam });
        }

        public void CmdCancelPartnerAttackForTeam(int team, int partnerTeam)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CancelPartnerAttack, Team = team, EnforceTeamOwnership = true, TargetId = partnerTeam });
        }

        public void CmdActivateStealthForTeam(int team, int[] ids)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.ActivateStealth, Team = team, EnforceTeamOwnership = true, Ids = ids });
        }

        public void CmdDetonateCartForTeam(int team, int[] ids)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DetonateCart, Team = team, EnforceTeamOwnership = true, Ids = ids });
        }

        public void CmdCastSunmoGiftForTeam(int team)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CastSunmoGift, Team = team, EnforceTeamOwnership = true });
        }

        public void CmdCallTownGuardsForTeam(int team, int tcId = -1)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.CallTownGuards, Team = team, EnforceTeamOwnership = true, EntityId = tcId });
        }

        public void CmdSummonTownGuardForTeam(int team, int tcId = -1)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SummonTownGuard, Team = team, EnforceTeamOwnership = true, EntityId = tcId });
        }

        public void CmdDemolishBuildingForTeam(int team, int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DemolishBuilding, Team = team, EnforceTeamOwnership = true, EntityId = buildingId });
        }

        public void CmdGarrisonForTeam(int team, int[] ids, int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Garrison, Team = team, EnforceTeamOwnership = true, Ids = ids, EntityId = buildingId });
        }

        public void CmdUngarrisonForTeam(int team, int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Ungarrison, Team = team, EnforceTeamOwnership = true, EntityId = buildingId });
        }

        public void CmdTownBellForTeam(int team, int buildingId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.TownBell, Team = team, EnforceTeamOwnership = true, EntityId = buildingId });
        }

        public void CmdUngarrisonUnitForTeam(int team, int buildingId, int unitId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.UngarrisonUnit, Team = team, EnforceTeamOwnership = true, EntityId = buildingId, TargetId = unitId });
        }

        public void CmdStopForTeam(int team, int[] ids)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Stop, Team = team, EnforceTeamOwnership = true, Ids = ids });
        }

        public void CmdPatrolForTeam(int team, int[] ids, float x, float z)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.Patrol, Team = team, EnforceTeamOwnership = true, Ids = ids, X = x, Z = z });
        }

        public void CmdSetRallyPointForTeam(int team, int buildingId, float x, float z)
        {
            CmdSetRallyTargetForTeam(team, buildingId, x, z, 0, -1);
        }

        public void CmdSetRallyTargetForTeam(int team, int buildingId, float x, float z, int targetKind, int targetId)
        {
            _sim?.EnqueueCommand(new SimCommand
            {
                Kind = SimCommandKind.SetRallyPoint,
                Team = team,
                EnforceTeamOwnership = true,
                EntityId = buildingId,
                X = x,
                Z = z,
                TargetKind = targetKind,
                TargetId = targetId,
            });
        }

        public void CmdDismissDialogForTeam(int team, int dialogId = -1)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.DismissDialog, Team = team, EnforceTeamOwnership = true, EntityId = dialogId });
        }

        public void CmdAcceptQuestForTeam(int team, int questId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.AcceptQuest, Team = team, EnforceTeamOwnership = true, EntityId = questId });
        }

        public void CmdGatherEnterpriseForTeam(int team, int[] unitIds, int enterpriseId, bool queued = false)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.GatherEnterprise, Team = team, EnforceTeamOwnership = true, Ids = unitIds, EntityId = enterpriseId, Queued = queued });
        }

        // Singleplayer backwards-compatible wrappers forwarding to _localTeam

        public void CmdMove(int[] ids, float x, float z, bool attackMove = false, bool queued = false) =>
            CmdMoveForTeam(_localTeam, ids, x, z, attackMove, queued);

        public void CmdMoveFormationSlots(int[] unitIds, float[] targetXs, float[] targetZs, float[] targetRots, bool queued = false) =>
            CmdMoveFormationSlotsForTeam(_localTeam, unitIds, targetXs, targetZs, targetRots, queued);

        public void CmdAttackUnit(int[] ids, int targetId, bool queued = false) =>
            CmdAttackUnitForTeam(_localTeam, ids, targetId, queued);

        public void CmdAttackBuilding(int[] ids, int targetId, bool queued = false) =>
            CmdAttackBuildingForTeam(_localTeam, ids, targetId, queued);

        public void CmdHuntAnimal(int[] ids, int animalId, bool queued = false) =>
            CmdHuntAnimalForTeam(_localTeam, ids, animalId, queued);

        public void CmdGather(int[] ids, int resourceId, bool queued = false) =>
            CmdGatherForTeam(_localTeam, ids, resourceId, queued);

        public void CmdGatherFarm(int[] ids, int farmId, bool queued = false) =>
            CmdGatherFarmForTeam(_localTeam, ids, farmId, queued);

        public void CmdBuild(int[] builderIds, string bldgKind, float x, float z, float rot = 0f, bool queued = false) =>
            CmdBuildForTeam(_localTeam, builderIds, bldgKind, x, z, rot, queued);

        public void CmdRepair(int[] builderIds, int buildingId, bool queued = false) =>
            CmdRepairForTeam(_localTeam, builderIds, buildingId, queued);

        public void CmdTrain(int bldgId, string unitKind) =>
            CmdTrainForTeam(_localTeam, bldgId, unitKind);

        public void CmdSummonSquadCommanderForTeam(int team, int refUnitId)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SummonSquadCommander, Team = team, EntityId = refUnitId });
        }

        public void CmdSummonSquadCommander(int refUnitId) =>
            CmdSummonSquadCommanderForTeam(_localTeam, refUnitId);

        public void CmdSummonCommanderFromBuildingForTeam(int team, int buildingId, string unitKey)
        {
            if (EnumCodec.TryParseUnit(unitKey, out var uk))
                _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SummonCommanderFromBuilding, Team = team, EnforceTeamOwnership = true, EntityId = buildingId, UnitKind = uk });
        }

        public void CmdSummonCommanderFromBuilding(int buildingId, string unitKey) =>
            CmdSummonCommanderFromBuildingForTeam(_localTeam, buildingId, unitKey);

        public void CmdResearch(int bldgId, string techId) =>
            CmdResearchForTeam(_localTeam, bldgId, techId);

        public void CmdAgeUp(int bldgId) =>
            CmdAgeUpForTeam(_localTeam, bldgId);

        public void CmdCastBrush(string powerId, float x, float z) =>
            CmdCastBrushForTeam(_localTeam, powerId, x, z);

        public void CmdCastHeroSkill(int heroId, int slotIndex, float x, float z, int targetUnitId = -1) =>
            CmdCastHeroSkillForTeam(_localTeam, heroId, slotIndex, x, z, targetUnitId);

        public void CmdPrayAltar(int altarId) =>
            CmdPrayAltarForTeam(_localTeam, altarId);

        public void CmdToggleGateLock(int gateId) =>
            CmdToggleGateLockForTeam(_localTeam, gateId);

        public void CmdSetStance(int[] ids, string stance) =>
            CmdSetStanceForTeam(_localTeam, ids, stance);

        public void CmdSetFormation(int[] ids, string formation) =>
            CmdSetFormationForTeam(_localTeam, ids, formation);

        public void CmdTrade(string resource, bool buy) =>
            CmdTradeForTeam(_localTeam, resource, buy);

        public void CmdSendTribute(int toTeam, string resource, int amount) =>
            CmdSendTributeForTeam(_localTeam, toTeam, resource, amount);

        public void CmdProposeDiplomacy(int targetTeam) =>
            CmdProposeDiplomacyForTeam(_localTeam, targetTeam);

        public void CmdRespondDiplomacy(int proposerTeam, bool accept) =>
            CmdRespondDiplomacyForTeam(_localTeam, proposerTeam, accept);

        public void CmdBreakDiplomacy(int partnerTeam) =>
            CmdBreakDiplomacyForTeam(_localTeam, partnerTeam);

        public void CmdCancelPartnerAttack(int partnerTeam) =>
            CmdCancelPartnerAttackForTeam(_localTeam, partnerTeam);

        public bool AreTeamsAllied(int a, int b) => _sim != null ? _sim.AreTeamsAllied(a, b) : (a == b);
        public bool AreTeamsHostile(int a, int b) => _sim != null ? _sim.AreTeamsHostile(a, b) : (a != b);

        public void CmdActivateStealth(int[] ids) =>
            CmdActivateStealthForTeam(_localTeam, ids);

        public void CmdDetonateCart(int[] ids) =>
            CmdDetonateCartForTeam(_localTeam, ids);

        public void CmdCastSunmoGift() =>
            CmdCastSunmoGiftForTeam(_localTeam);

        public void CmdCallTownGuards(int tcId = -1) =>
            CmdCallTownGuardsForTeam(_localTeam, tcId);

        public void CmdSummonTownGuard(int tcId = -1) =>
            CmdSummonTownGuardForTeam(_localTeam, tcId);

        public void CmdDemolishBuilding(int buildingId) =>
            CmdDemolishBuildingForTeam(_localTeam, buildingId);

        public void CmdGarrison(int[] ids, int buildingId) =>
            CmdGarrisonForTeam(_localTeam, ids, buildingId);

        public void CmdUngarrison(int buildingId) =>
            CmdUngarrisonForTeam(_localTeam, buildingId);

        public void CmdTownBell(int buildingId) =>
            CmdTownBellForTeam(_localTeam, buildingId);

        public void CmdUngarrisonUnit(int buildingId, int unitId) =>
            CmdUngarrisonUnitForTeam(_localTeam, buildingId, unitId);

        public void CmdSetRevealMap(bool reveal)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SetRevealMap, Flag = reveal });
        }

        public void CmdSandboxSpawnUnit(string unitKey, float x, float z, int team = 0)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxSpawnUnit, Text = unitKey, X = x, Z = z, Team = team, Flag = false });
        }

        public void CmdSandboxSpawnCommander(string unitKey, float x, float z, int team = 0)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxSpawnUnit, Text = unitKey, X = x, Z = z, Team = team, Flag = true });
        }

        public void CmdSandboxPlaceBuilding(string buildingKey, float x, float z, int team = 0, float rotation = 0f)
        {
            _sim?.EnqueueCommand(new SimCommand { Kind = SimCommandKind.SandboxPlaceBuilding, Text = buildingKey, X = x, Z = z, Team = team, Rotation = rotation });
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

        public void CmdStop(int[] ids) =>
            CmdStopForTeam(_localTeam, ids);

        public void CmdPatrol(int[] ids, float x, float z) =>
            CmdPatrolForTeam(_localTeam, ids, x, z);

        public void CmdSetRallyPoint(int buildingId, float x, float z) =>
            CmdSetRallyPointForTeam(_localTeam, buildingId, x, z);

        public void CmdSetRallyTarget(int buildingId, float x, float z, int targetKind, int targetId) =>
            CmdSetRallyTargetForTeam(_localTeam, buildingId, x, z, targetKind, targetId);

        public void CmdDismissDialog(int dialogId = -1) =>
            CmdDismissDialogForTeam(_localTeam, dialogId);

        public void CmdAcceptQuest(int questId) =>
            CmdAcceptQuestForTeam(_localTeam, questId);

        public void CmdGatherEnterprise(int[] unitIds, int enterpriseId, bool queued = false) =>
            CmdGatherEnterpriseForTeam(_localTeam, unitIds, enterpriseId, queued);

        // =========================================================================
        // METADATA GETTERS FOR HUD & 3D RENDERERS (SINGLE SOURCE OF TRUTH)
        // =========================================================================

        private static string GetBonusTargetLabel(BonusTarget target) => target switch
        {
            BonusTarget.Infantry => "Пехота",
            BonusTarget.Cavalry => "Кавалерия",
            BonusTarget.Archer => "Лучники",
            BonusTarget.Ashigaru => "Асигару",
            BonusTarget.Monk => "Монахи",
            BonusTarget.Siege => "Осада",
            BonusTarget.Building => "Здания",
            BonusTarget.Villager => "Крестьяне",
            BonusTarget.Demon => "Демоны и Ёкаи",
            BonusTarget.Gunpowder => "Стрелки Тэппо",
            BonusTarget.Hero => "Герои",
            _ => target.ToString(),
        };

        public GArray GetAllUnitsMeta()
        {
            var arr = new GArray();
            var strongParts = new List<string>(6);
            for (int i = 0; i < GameData.Units.Length; i++)
            {
                var u = GameData.Units[i];
                var bonusArr = new GArray();
                strongParts.Clear();
                for (int b = 0; b < u.BonusVs.Length; b++)
                {
                    float val = u.BonusVs[b];
                    if (val <= 0.01f) continue;
                    string label = GetBonusTargetLabel((BonusTarget)b);
                    bonusArr.Add(new GDict
                    {
                        ["target"] = label,
                        ["value"] = val,
                    });
                    string valStr = MathF.Abs(val - MathF.Round(val)) < 0.01f
                        ? ((int)MathF.Round(val)).ToString(CultureInfo.InvariantCulture)
                        : val.ToString("0.#", CultureInfo.InvariantCulture);
                    strongParts.Add($"{label} (+{valStr})");
                }
                string strongVsText = strongParts.Count > 0
                    ? "Силён против: " + string.Join(", ", strongParts)
                    : "";

                var d = new GDict
                {
                    ["index"] = i,
                    ["kind"] = i,
                    ["key"] = EnumCodec.ToKey(u.Kind),
                    ["name"] = u.Name,
                    ["name_en"] = u.NameEn,
                    ["description"] = u.Description,
                    ["description_en"] = u.DescriptionEn,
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
                    ["bonus_vs"] = bonusArr,
                    ["strong_vs_text"] = strongVsText,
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
                            ["mana_cost"] = sk.ManaCost, ["cooldown"] = sk.Cooldown, ["is_ultimate"] = sk.IsUltimate, ["desc"] = sk.Desc, ["desc_en"] = sk.DescEn,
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
                    ["description_en"] = b.DescriptionEn,
                    ["model_key"] = b.ModelKey,
                    ["model_name"] = b.ModelName,
                    ["icon_path"] = b.IconPath,
                    ["hp"] = b.Hp,
                    ["radius"] = b.FootprintRadius,
                    ["attack_range"] = b.Range,
                    ["garrison_cap"] = b.GarrisonCap,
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
                    ["description_en"] = c.DescriptionEn,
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
                    ["description_en"] = t.DescriptionEn,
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
                    ["description_en"] = p.DescriptionEn,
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
