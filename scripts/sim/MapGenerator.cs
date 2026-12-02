using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public struct Mulberry32
    {
        private uint _state;

        public Mulberry32(int seed)
        {
            _state = unchecked((uint)seed);
        }

        public float NextFloat()
        {
            unchecked
            {
                _state += 0x6D2B79F5u;
                uint t = (_state ^ (_state >> 15)) * (1u | _state);
                t = (t + ((t ^ (t >> 7)) * (61u | t))) ^ t;
                return ((t ^ (t >> 14)) / 4294967296.0f);
            }
        }

        public int NextInt(int maxExclusive)
        {
            if (maxExclusive <= 1) return 0;
            int v = (int)(NextFloat() * maxExclusive);
            return v >= maxExclusive ? maxExclusive - 1 : v;
        }
    }

    public struct InitialBuildingSpawn
    {
        public BuildingKind Kind;
        public int Team;
        public float X;
        public float Z;
        public float Rotation;
    }

    public enum AutoStartRole : byte
    {
        Idle = 0,
        Chop = 1,
        Forage = 2,
        Patrol = 3,
    }

    public struct InitialUnitSpawn
    {
        public UnitKind Kind;
        public int Team;
        public float X;
        public float Z;
        public float Rotation;
        public AutoStartRole AutoRole;
        public bool HasPatrolTarget;
        public Vec2 PatrolTarget;
    }

    public struct InitialResourceSpawn
    {
        public NatureKind Kind;
        public float X;
        public float Z;
        public float Rotation;
        public float Scale;
        public float Amount;
    }

    public struct InitialAnimalSpawn
    {
        public NatureKind Kind;
        public int Team; // -1 = wild
        public float X;
        public float Z;
        public float Rotation;
        public bool IsSacred;
    }

    public struct FordInfo
    {
        public float X;
        public float Z;
        public float Angle;
    }

    public struct ToriiSpot
    {
        public float X;
        public float Z;
        public float Angle;
    }

    public sealed class QuestZones
    {
        public Vec2 SamuraiHouse;
        public Vec2 BanditCamp;
        public Vec2 EdoiaCity;
        public Vec2 ShumonVillage;
    }

    public struct PeasantSettlementBuilding
    {
        public BuildingKind Kind;
        public float X;
        public float Z;
        public float Rotation;
    }

    public struct PeasantSpawnPoint
    {
        public float X;
        public float Z;
        public float Rotation;
    }

    public sealed class PeasantSettlement
    {
        public int Id;
        public bool IsHomestead;
        public string Name = "";
        public Vec2 Center;
        public readonly List<PeasantSettlementBuilding> Buildings = new List<PeasantSettlementBuilding>(4);
        public readonly List<PeasantSpawnPoint> PeasantSpawns = new List<PeasantSpawnPoint>(4);
    }

    public sealed class MapData
    {
        public const float MapHalf = 150f;
        public const float MapWorldSize = 300f;
        public const int MapGridSize = 200;
        public const float MapCellSize = 1.5f;
        public const float WaterLevel = 0.0f;

        public int Seed;
        public int PlayerCount;
        public string MapTitle = "";
        public int GridSize = MapGridSize;
        public float WorldSize = MapWorldSize;
        public float CellSize = MapCellSize;
        public float WaterY = WaterLevel;

        public float[] Heights = Array.Empty<float>();
        /// <summary>GridSize*GridSize*4 RGBA: R=grass, G=forestFloor/mud, B=road, A=rock/sand</summary>
        public byte[] BiomeWeights = Array.Empty<byte>();
        /// <summary>GridSize*GridSize: 1=walkable, 0=blocked</summary>
        public byte[] WalkableStatic = Array.Empty<byte>();

        public Vec2 PlayerBase;
        public Vec2 AiBase;
        public readonly Vec2[] PlayerBases = new Vec2[5];
        public readonly bool[] HasPlayerBase = new bool[5];
        public QuestZones QuestZones = new QuestZones();
        public readonly List<PeasantSettlement> PeasantSettlements = new List<PeasantSettlement>(10);
        public readonly List<FordInfo> Fords = new List<FordInfo>(6);
        public readonly List<ToriiSpot> ToriiSpots = new List<ToriiSpot>(8);
        public readonly List<InitialBuildingSpawn> InitialBuildings = new List<InitialBuildingSpawn>(8);
        public readonly List<InitialUnitSpawn> InitialUnits = new List<InitialUnitSpawn>(32);
        public readonly List<InitialResourceSpawn> InitialResources = new List<InitialResourceSpawn>(450);
        public readonly List<InitialAnimalSpawn> InitialAnimals = new List<InitialAnimalSpawn>(32);

        public float SampleHeight(float x, float z)
        {
            float gx = Math.Clamp((x + MapHalf) / CellSize - 0.5f, 0f, GridSize - 1f);
            float gz = Math.Clamp((z + MapHalf) / CellSize - 0.5f, 0f, GridSize - 1f);
            int x0 = (int)MathF.Floor(gx);
            int z0 = (int)MathF.Floor(gz);
            int x1 = Math.Min(x0 + 1, GridSize - 1);
            int z1 = Math.Min(z0 + 1, GridSize - 1);
            float tx = gx - x0;
            float tz = gz - z0;

            float h00 = Heights[z0 * GridSize + x0];
            float h10 = Heights[z0 * GridSize + x1];
            float h01 = Heights[z1 * GridSize + x0];
            float h11 = Heights[z1 * GridSize + x1];
            float a = h00 + (h10 - h00) * tx;
            float b = h01 + (h11 - h01) * tx;
            return a + (b - a) * tz;
        }

        public Vec3 SampleNormal(float x, float z)
        {
            float eps = CellSize * 0.75f;
            float hL = SampleHeight(x - eps, z);
            float hR = SampleHeight(x + eps, z);
            float hD = SampleHeight(x, z - eps);
            float hU = SampleHeight(x, z + eps);
            float nx = hL - hR;
            float ny = 2f * eps;
            float nz = hD - hU;
            float len = MathF.Sqrt(nx * nx + ny * ny + nz * nz);
            if (len < 1e-6f) return new Vec3(0f, 1f, 0f);
            return new Vec3(nx / len, ny / len, nz / len);
        }

        public bool IsWater(float x, float z) => SampleHeight(x, z) < WaterY;

        public (int cx, int cz) WorldToCell(float x, float z)
        {
            int cx = Math.Clamp((int)MathF.Floor((x + MapHalf) / CellSize), 0, GridSize - 1);
            int cz = Math.Clamp((int)MathF.Floor((z + MapHalf) / CellSize), 0, GridSize - 1);
            return (cx, cz);
        }

        public Vec2 CellToWorld(int cx, int cz) =>
            new Vec2(-MapHalf + (cx + 0.5f) * CellSize, -MapHalf + (cz + 0.5f) * CellSize);
    }

    public static class MapGenerator
    {
        private const float InvSqrt2 = 0.7071067811865475f;

        private sealed class ValueNoise2D
        {
            private readonly float[] _table;
            private readonly int _res;

            public ValueNoise2D(ref Mulberry32 rng, int gridRes)
            {
                _res = gridRes;
                _table = new float[gridRes * gridRes];
                for (int i = 0; i < _table.Length; i++)
                    _table[i] = rng.NextFloat();
            }

            public float Sample(float nx, float nz)
            {
                float fx = ((nx % _res) + _res) % _res;
                float fz = ((nz % _res) + _res) % _res;
                int ix = (int)MathF.Floor(fx);
                int iz = (int)MathF.Floor(fz);
                float tx = fx - ix;
                float tz = fz - iz;
                float ux = tx * tx * (3f - 2f * tx);
                float uz = tz * tz * (3f - 2f * tz);
                int ix1 = (ix + 1) % _res;
                int iz1 = (iz + 1) % _res;

                float v00 = _table[iz * _res + ix];
                float v10 = _table[iz * _res + ix1];
                float v01 = _table[iz1 * _res + ix];
                float v11 = _table[iz1 * _res + ix1];
                float a = v00 + (v10 - v00) * ux;
                float b = v01 + (v11 - v01) * ux;
                return a + (b - a) * uz;
            }
        }

        private struct GroveSpec
        {
            public float X, Z, Radius;
            public int Count;
            public NatureKind Species;
        }

        private sealed class TopologyLayout
        {
            public string MapTitle = "";
            public readonly List<(int team, Vec2 pos)> Bases = new();
            public readonly List<FordInfo> Fords = new();
            public readonly List<Vec2[]> Roads = new();
            public QuestZones QuestZones = new();
            public Func<float, float, float> RiverDist = (_, _) => 999f;
            public readonly List<Vec2> GoldSpots = new();
            public readonly List<Vec2> StoneSpots = new();
            public readonly List<Vec2> BerrySpots = new();
            public Vec2 ShrineAnchor;
        }

        private static float Smoothstep(float edge0, float edge1, float x)
        {
            float t = Math.Clamp((x - edge0) / (edge1 - edge0), 0f, 1f);
            return t * t * (3f - 2f * t);
        }

        private static float Lerp(float a, float b, float t) => a + (b - a) * t;
        private static float Dist2D(float ax, float az, float bx, float bz) => MathF.Sqrt((ax - bx) * (ax - bx) + (az - bz) * (az - bz));

        private static float DistToSegment(float px, float pz, float ax, float az, float bx, float bz)
        {
            float dx = bx - ax;
            float dz = bz - az;
            float lenSq = dx * dx + dz * dz;
            if (lenSq < 1e-6f) return Dist2D(px, pz, ax, az);
            float t = Math.Clamp(((px - ax) * dx + (pz - az) * dz) / lenSq, 0f, 1f);
            return Dist2D(px, pz, ax + t * dx, az + t * dz);
        }

        private static float DistToPolyline(float px, float pz, Vec2[] pts)
        {
            float best = float.PositiveInfinity;
            for (int i = 0; i < pts.Length - 1; i++)
            {
                float d = DistToSegment(px, pz, pts[i].X, pts[i].Z, pts[i + 1].X, pts[i + 1].Z);
                if (d < best) best = d;
            }
            return best;
        }

        private static float DiagRiverDist(float x, float z, float phase)
        {
            float u = (x + z) * InvSqrt2;
            float v = (x - z) * InvSqrt2;
            float meander = MathF.Sin(u * 0.036f + phase) * 10.5f + MathF.Cos(u * 0.017f - phase * 0.5f) * 4.5f;
            return MathF.Abs(v - meander);
        }

        private static FordInfo DiagRiverPointAt(float u, float phase)
        {
            float meander = MathF.Sin(u * 0.036f + phase) * 10.5f + MathF.Cos(u * 0.017f - phase * 0.5f) * 4.5f;
            float dMeander = 10.5f * 0.036f * MathF.Cos(u * 0.036f + phase) - 4.5f * 0.017f * MathF.Sin(u * 0.017f - phase * 0.5f);
            float crossX = (1f - dMeander) * InvSqrt2;
            float crossZ = -(1f + dMeander) * InvSqrt2;
            return new FordInfo
            {
                X = (u + meander) * InvSqrt2,
                Z = (u - meander) * InvSqrt2,
                Angle = MathF.Atan2(crossX, crossZ),
            };
        }

        private static TopologyLayout BuildTopology(int playerCount, float riverPhase)
        {
            var t = new TopologyLayout();
            if (playerCount == 2)
            {
                var b0 = new Vec2(-88f, 86f);
                var b1 = new Vec2(88f, -86f);
                var f1 = DiagRiverPointAt(-66f, riverPhase);
                var fMid = DiagRiverPointAt(0f, riverPhase);
                var f2 = DiagRiverPointAt(66f, riverPhase);
                t.MapTitle = "Долина Синсю (2 игрока · 1×1)";
                t.Bases.Add((0, b0));
                t.Bases.Add((1, b1));
                t.Fords.Add(f1);
                t.Fords.Add(fMid);
                t.Fords.Add(f2);
                t.Roads.Add(new[] { b0, new Vec2(-69f, 26f), new Vec2(f1.X - 9f, f1.Z + 9f), new Vec2(f1.X, f1.Z), new Vec2(f1.X + 9f, f1.Z - 9f), new Vec2(22f, -67f), b1 });
                t.Roads.Add(new[] { b0, new Vec2(-29f, 29f), new Vec2(fMid.X, fMid.Z), new Vec2(29f, -29f), b1 });
                t.Roads.Add(new[] { b0, new Vec2(-22f, 69f), new Vec2(f2.X - 9f, f2.Z + 9f), new Vec2(f2.X, f2.Z), new Vec2(f2.X + 9f, f2.Z - 9f), new Vec2(69f, -26f), b1 });
                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = new Vec2(-32f, 102f),
                    BanditCamp = new Vec2(30f, -102f),
                    EdoiaCity = new Vec2(-86f, -76f),
                    ShumonVillage = new Vec2(88f, 78f),
                };
                t.RiverDist = (x, z) => DiagRiverDist(x, z, riverPhase);
                t.GoldSpots.AddRange(new[] { new Vec2(-17f, 43f), new Vec2(17f, -43f), new Vec2(-50f, -31f), new Vec2(50f, 31f) });
                t.StoneSpots.AddRange(new[] { new Vec2(-48f, 5f), new Vec2(48f, -5f), new Vec2(-5f, 52f), new Vec2(5f, -52f) });
                t.BerrySpots.AddRange(new[] { new Vec2(-57f, -22f), new Vec2(57f, 22f) });
                t.ShrineAnchor = new Vec2(-36f, -14f);
                return t;
            }

            if (playerCount == 3)
            {
                const float R = 100f;
                float[] baseAngles = { MathF.PI * 0.75f, -MathF.PI * 0.58f, MathF.PI * 0.08f };
                float[] armAngles = { baseAngles[0] + MathF.PI / 3f, baseAngles[1] + MathF.PI / 3f, baseAngles[2] + MathF.PI / 3f };
                t.MapTitle = "Тройное Кольцо (3 игрока · 3 Клана)";
                for (int i = 0; i < 3; i++)
                {
                    t.Bases.Add((i, new Vec2(MathF.Cos(baseAngles[i]) * R, MathF.Sin(baseAngles[i]) * R)));
                    t.Fords.Add(new FordInfo
                    {
                        X = MathF.Cos(armAngles[i]) * 55f,
                        Z = MathF.Sin(armAngles[i]) * 55f,
                        Angle = MathF.Atan2(-MathF.Sin(armAngles[i]), MathF.Cos(armAngles[i])),
                    });
                }
                t.Roads.Add(new[] { t.Bases[0].pos, new Vec2(t.Fords[0].X, t.Fords[0].Z), t.Bases[1].pos });
                t.Roads.Add(new[] { t.Bases[1].pos, new Vec2(t.Fords[1].X, t.Fords[1].Z), t.Bases[2].pos });
                t.Roads.Add(new[] { t.Bases[2].pos, new Vec2(t.Fords[2].X, t.Fords[2].Z), t.Bases[0].pos });
                for (int i = 0; i < 3; i++) t.Roads.Add(new[] { t.Bases[i].pos, new Vec2(0f, 0f) });
                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = new Vec2(MathF.Cos(armAngles[2]) * 98f, MathF.Sin(armAngles[2]) * 98f),
                    BanditCamp = new Vec2(MathF.Cos(armAngles[0]) * 98f, MathF.Sin(armAngles[0]) * 98f),
                    EdoiaCity = new Vec2(MathF.Cos(armAngles[1]) * 100f, MathF.Sin(armAngles[1]) * 100f),
                    ShumonVillage = new Vec2(0f, -2f),
                };
                t.RiverDist = (x, z) =>
                {
                    if (MathF.Sqrt(x * x + z * z) < 26f) return 100f;
                    float minD = 999f;
                    for (int i = 0; i < 3; i++)
                    {
                        float ax = MathF.Cos(armAngles[i]);
                        float az = MathF.Sin(armAngles[i]);
                        float proj = x * ax + z * az;
                        if (proj < 26f) continue;
                        float perp = MathF.Abs(-x * az + z * ax - MathF.Sin(proj * 0.045f + riverPhase) * 5.0f);
                        if (perp < minD) minD = perp;
                    }
                    return minD;
                };
                for (int i = 0; i < 3; i++)
                {
                    t.GoldSpots.Add(new Vec2(MathF.Cos(armAngles[i]) * 38f, MathF.Sin(armAngles[i]) * 38f));
                    t.StoneSpots.Add(new Vec2(MathF.Cos(baseAngles[i]) * 52f, MathF.Sin(baseAngles[i]) * 52f));
                    t.BerrySpots.Add(new Vec2(MathF.Cos(armAngles[i]) * 74f, MathF.Sin(armAngles[i]) * 74f));
                }
                t.ShrineAnchor = new Vec2(-19f, 19f);
                return t;
            }

            if (playerCount == 4)
            {
                t.MapTitle = "Крест Сэнгоку (4 игрока · 4 Стороны)";
                t.Bases.Add((0, new Vec2(-95f, 95f)));
                t.Bases.Add((1, new Vec2(95f, -95f)));
                t.Bases.Add((2, new Vec2(-95f, -95f)));
                t.Bases.Add((3, new Vec2(95f, 95f)));
                t.Fords.Add(new FordInfo { X = -55f, Z = 0f, Angle = 0f });
                t.Fords.Add(new FordInfo { X = 55f, Z = 0f, Angle = 0f });
                t.Fords.Add(new FordInfo { X = 0f, Z = -55f, Angle = MathF.PI * 0.5f });
                t.Fords.Add(new FordInfo { X = 0f, Z = 55f, Angle = MathF.PI * 0.5f });
                t.Roads.Add(new[] { t.Bases[0].pos, new Vec2(-55f, 0f), t.Bases[2].pos });
                t.Roads.Add(new[] { t.Bases[2].pos, new Vec2(0f, -55f), t.Bases[1].pos });
                t.Roads.Add(new[] { t.Bases[1].pos, new Vec2(55f, 0f), t.Bases[3].pos });
                t.Roads.Add(new[] { t.Bases[3].pos, new Vec2(0f, 55f), t.Bases[0].pos });
                t.Roads.Add(new[] { t.Bases[0].pos, new Vec2(0f, 0f), t.Bases[1].pos });
                t.Roads.Add(new[] { t.Bases[2].pos, new Vec2(0f, 0f), t.Bases[3].pos });
                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = new Vec2(-24f, 110f),
                    BanditCamp = new Vec2(24f, -110f),
                    EdoiaCity = new Vec2(-108f, -22f),
                    ShumonVillage = new Vec2(108f, 22f),
                };
                t.RiverDist = (x, z) =>
                {
                    if (MathF.Sqrt(x * x + z * z) < 28f) return 100f;
                    float mx = MathF.Sin(x * 0.04f + riverPhase) * 4.5f;
                    float mz = MathF.Sin(z * 0.04f - riverPhase) * 4.5f;
                    float dH = MathF.Abs(x) > 26f && MathF.Abs(x) < 90f ? MathF.Abs(z - mx) : 999f;
                    float dV = MathF.Abs(z) > 26f && MathF.Abs(z) < 90f ? MathF.Abs(x - mz) : 999f;
                    return MathF.Min(dH, dV);
                };
                t.GoldSpots.AddRange(new[] { new Vec2(-14f, -14f), new Vec2(14f, 14f), new Vec2(-14f, 14f), new Vec2(14f, -14f) });
                t.StoneSpots.AddRange(new[] { new Vec2(-41f, 41f), new Vec2(41f, -41f), new Vec2(-41f, -41f), new Vec2(41f, 41f) });
                t.BerrySpots.AddRange(new[] { new Vec2(-60f, 29f), new Vec2(60f, -29f) });
                t.ShrineAnchor = new Vec2(0f, 0f);
                return t;
            }

            // 5 Players Pentagon
            const float R5 = 106f;
            t.MapTitle = "Великое Кольцо Сёгуната (5 игроков)";
            for (int i = 0; i < 5; i++)
            {
                float ang = MathF.PI * 0.72f + (i * MathF.PI * 2f) / 5f;
                var pos = new Vec2(MathF.Cos(ang) * R5, MathF.Sin(ang) * R5);
                t.Bases.Add((i, pos));
                float fx = MathF.Cos(ang) * 64f;
                float fz = MathF.Sin(ang) * 64f;
                t.Fords.Add(new FordInfo { X = fx, Z = fz, Angle = MathF.Atan2(-MathF.Cos(ang), -MathF.Sin(ang)) });
                t.Roads.Add(new[] { pos, new Vec2(fx, fz), new Vec2(0f, 0f) });
            }
            for (int i = 0; i < 5; i++)
                t.Roads.Add(new[] { t.Bases[i].pos, t.Bases[(i + 1) % 5].pos });

            t.QuestZones = new QuestZones
            {
                SamuraiHouse = new Vec2(-28f, 30f),
                BanditCamp = new Vec2(30f, -30f),
                EdoiaCity = new Vec2(-30f, -28f),
                ShumonVillage = new Vec2(28f, 28f),
            };
            t.RiverDist = (x, z) =>
            {
                float r = MathF.Sqrt(x * x + z * z);
                float wave = MathF.Sin(MathF.Atan2(z, x) * 5.0f + riverPhase) * 3.0f;
                return MathF.Abs(r - (64f + wave));
            };
            for (int i = 0; i < 5; i++)
            {
                float a = MathF.PI * 0.72f + ((i + 0.5f) * MathF.PI * 2f) / 5f;
                t.GoldSpots.Add(new Vec2(MathF.Cos(a) * 88f, MathF.Sin(a) * 88f));
                t.StoneSpots.Add(new Vec2(MathF.Cos(a) * 42f, MathF.Sin(a) * 42f));
            }
            t.BerrySpots.AddRange(new[] { new Vec2(0f, -45f), new Vec2(0f, 45f) });
            t.ShrineAnchor = new Vec2(0f, 0f);
            return t;
        }

        private static float GetSpeciesMinSpacing(NatureKind kind) => kind switch
        {
            NatureKind.TreeSakura => 4.7f,
            NatureKind.TreeBamboo => 3.1f,
            NatureKind.TreeMaple => 4.9f,
            NatureKind.TreePine => 4.9f,
            _ => 4.6f,
        };

        private static float PickSpeciesScale(ref Mulberry32 rng, NatureKind kind) => kind switch
        {
            NatureKind.TreeSakura => 0.86f + rng.NextFloat() * 0.38f,
            NatureKind.TreeBamboo => 0.88f + rng.NextFloat() * 0.34f,
            NatureKind.TreeMaple => 0.88f + rng.NextFloat() * 0.38f,
            NatureKind.TreePine => 0.90f + rng.NextFloat() * 0.38f,
            _ => 0.90f + rng.NextFloat() * 0.30f,
        };

        public static MapData Generate(int seed, int playerCount = 2)
        {
            playerCount = Math.Clamp(playerCount, 2, 5);
            var rng = new Mulberry32(seed);
            const int gs = MapData.MapGridSize;
            const float cellSize = MapData.MapCellSize;
            const float half = MapData.MapHalf;

            var map = new MapData
            {
                Seed = seed,
                PlayerCount = playerCount,
                GridSize = gs,
                WorldSize = MapData.MapWorldSize,
                CellSize = cellSize,
                WaterY = MapData.WaterLevel,
                Heights = new float[gs * gs],
                BiomeWeights = new byte[gs * gs * 4],
                WalkableStatic = new byte[gs * gs],
            };

            var noiseCoarse = new ValueNoise2D(ref rng, 20);
            var noiseMed = new ValueNoise2D(ref rng, 40);
            var noiseFine = new ValueNoise2D(ref rng, 80);

            float riverPhase = (rng.NextFloat() - 0.5f) * 1.4f;
            var topo = BuildTopology(playerCount, riverPhase);
            map.MapTitle = topo.MapTitle;
            map.QuestZones = topo.QuestZones;
            map.Fords.AddRange(topo.Fords);

            foreach (var b in topo.Bases)
            {
                map.PlayerBases[b.team] = b.pos;
                map.HasPlayerBase[b.team] = true;
            }
            map.PlayerBase = map.PlayerBases[0];
            map.AiBase = map.PlayerBases[1];

            var flatAnchors = new List<(Vec2 pos, float inner, float outer, float targetH)>(12);
            foreach (var b in topo.Bases)
                flatAnchors.Add((b.pos, 15f, 28f, 1.8f));
            flatAnchors.Add((topo.QuestZones.SamuraiHouse, 9f, 17f, 1.75f));
            flatAnchors.Add((topo.QuestZones.BanditCamp, 10f, 18f, 1.75f));
            flatAnchors.Add((topo.QuestZones.EdoiaCity, 14f, 24f, 1.85f));
            flatAnchors.Add((topo.QuestZones.ShumonVillage, 14f, 24f, 1.75f));
            flatAnchors.Add((topo.ShrineAnchor, 7f, 15f, 1.7f));

            var fordAxes = new (float rx, float rz)[topo.Fords.Count];
            for (int i = 0; i < topo.Fords.Count; i++)
                fordAxes[i] = (MathF.Sin(topo.Fords[i].Angle), MathF.Cos(topo.Fords[i].Angle));

            float ComputeFordMask(float x, float z)
            {
                float best = 0f;
                for (int i = 0; i < topo.Fords.Count; i++)
                {
                    var f = topo.Fords[i];
                    var ax = fordAxes[i];
                    float dx = x - f.X;
                    float dz = z - f.Z;
                    float alongRoad = dx * ax.rx + dz * ax.rz;
                    float alongRiver = -dx * ax.rz + dz * ax.rx;
                    float g = MathF.Exp(-((alongRoad / 12.5f) * (alongRoad / 12.5f)) - ((alongRiver / 8.0f) * (alongRiver / 8.0f)));
                    float m = Smoothstep(0.14f, 0.62f, g);
                    if (m > best) best = m;
                }
                return best;
            }

            // 1. Heightfield pass
            for (int cz = 0; cz < gs; cz++)
            {
                for (int cx = 0; cx < gs; cx++)
                {
                    float x = -half + (cx + 0.5f) * cellSize;
                    float z = -half + (cz + 0.5f) * cellSize;

                    float n1 = noiseCoarse.Sample((x + half) * 0.032f, (z + half) * 0.032f) * 2.0f - 1.0f;
                    float n2 = noiseMed.Sample((x + half) * 0.075f, (z + half) * 0.075f) * 2.0f - 1.0f;
                    float n3 = noiseFine.Sample((x + half) * 0.17f, (z + half) * 0.17f) * 2.0f - 1.0f;
                    float h = 1.65f + n1 * 1.1f + n2 * 0.42f + n3 * 0.14f;

                    float edgeDist = MathF.Max(MathF.Abs(x), MathF.Abs(z));
                    h += Smoothstep(half - 26f, half - 2f, edgeDist) * 4.4f;

                    float flatW = 0f;
                    float flatH = 1.8f;
                    for (int ai = 0; ai < flatAnchors.Count; ai++)
                    {
                        var a = flatAnchors[ai];
                        float d = Dist2D(x, z, a.pos.X, a.pos.Z);
                        if (d < a.outer)
                        {
                            float w = 1f - Smoothstep(a.inner, a.outer, d);
                            if (w > flatW)
                            {
                                flatW = w;
                                flatH = a.targetH;
                            }
                        }
                    }
                    if (flatW > 0f) h = Lerp(h, flatH, flatW);

                    float rDist = topo.RiverDist(x, z);
                    const float riverHalfWidth = 5.4f;
                    const float bankWidth = 10.2f;
                    float riverT = (1f - Smoothstep(riverHalfWidth, bankWidth, rDist)) * (1f - flatW * 0.95f);
                    float fordMask = ComputeFordMask(x, z);
                    if (riverT > 0.001f)
                    {
                        float bedDepth = -1.65f + n3 * 0.12f;
                        float riverH = Lerp(h, bedDepth, riverT);
                        float fordTargetH = -0.05f + n3 * 0.02f;
                        h = Lerp(riverH, MathF.Max(fordTargetH, riverH), fordMask);
                    }

                    float dRoad = 999f;
                    for (int ri = 0; ri < topo.Roads.Count; ri++)
                    {
                        float d = DistToPolyline(x, z, topo.Roads[ri]);
                        if (d < dRoad) dRoad = d;
                    }
                    float roadMask = 1f - Smoothstep(2.6f, 5.2f, dRoad);
                    if (roadMask > 0f && rDist > bankWidth)
                        h = Lerp(h, MathF.Max(0.68f, h), roadMask * 0.35f);

                    map.Heights[cz * gs + cx] = h;
                }
            }

            // 3x3 smoothing pass
            var smoothed = new float[gs * gs];
            Array.Copy(map.Heights, smoothed, smoothed.Length);
            for (int cz = 1; cz < gs - 1; cz++)
            {
                for (int cx = 1; cx < gs - 1; cx++)
                {
                    float sum = 0f;
                    for (int dz = -1; dz <= 1; dz++)
                        for (int dx = -1; dx <= 1; dx++)
                            sum += map.Heights[(cz + dz) * gs + (cx + dx)];
                    smoothed[cz * gs + cx] = map.Heights[cz * gs + cx] * 0.55f + (sum / 9f) * 0.45f;
                }
            }
            Array.Copy(smoothed, map.Heights, smoothed.Length);

            // 2. WalkableStatic + BiomeWeights RGBA pass
            for (int cz = 0; cz < gs; cz++)
            {
                for (int cx = 0; cx < gs; cx++)
                {
                    int idx = cz * gs + cx;
                    float h = map.Heights[idx];
                    float x = -half + (cx + 0.5f) * cellSize;
                    float z = -half + (cz + 0.5f) * cellSize;
                    var normal = map.SampleNormal(x, z);

                    bool inBounds = cx >= 1 && cx < gs - 1 && cz >= 1 && cz < gs - 1;
                    float fordMask = ComputeFordMask(x, z);
                    bool isCrossing = fordMask > 0.25f && normal.Y >= 0.72f;
                    bool walkable = inBounds && ((h >= -0.22f && normal.Y >= 0.72f) || isCrossing);
                    map.WalkableStatic[idx] = walkable ? (byte)1 : (byte)0;

                    float rDist = topo.RiverDist(x, z);
                    float dRoad = 999f;
                    for (int ri = 0; ri < topo.Roads.Count; ri++)
                    {
                        float d = DistToPolyline(x, z, topo.Roads[ri]);
                        if (d < dRoad) dRoad = d;
                    }
                    float dFord = 999f;
                    for (int fi = 0; fi < topo.Fords.Count; fi++)
                    {
                        float d = Dist2D(x, z, topo.Fords[fi].X, topo.Fords[fi].Z);
                        if (d < dFord) dFord = d;
                    }

                    float roadW = (1f - Smoothstep(2.1f, 4.4f, dRoad)) * (rDist > 5.0f || dFord < 7.0f ? 1.0f : 0.25f);
                    float fordCobbleW = (1f - Smoothstep(4.5f, 7.8f, dFord)) * 0.65f;
                    float bankSandW = (1f - Smoothstep(4.5f, 11.0f, rDist)) * (h < 0.85f ? 0.75f : 0.25f);
                    float cliffRockW = Smoothstep(0.88f, 0.72f, normal.Y) * 0.9f + Smoothstep(3.4f, 5.5f, h) * 0.65f;

                    float forestNoise = noiseMed.Sample((x + half) * 0.065f + 7.3f, (z + half) * 0.065f + 3.1f);
                    float forestW = Smoothstep(0.42f, 0.78f, forestNoise) * 0.65f * (1f - roadW);

                    float wGrass = MathF.Max(0.05f, 1.0f - roadW - cliffRockW * 0.8f - bankSandW * 0.7f - forestW * 0.5f);
                    float wForest = forestW;
                    float wRoad = Math.Clamp(roadW + fordCobbleW * 0.5f, 0f, 1f);
                    float wRock = Math.Clamp(cliffRockW + bankSandW + fordCobbleW * 0.35f, 0f, 1f);
                    float sum = wGrass + wForest + wRoad + wRock;
                    if (sum < 1e-6f) sum = 1f;

                    int bIdx = idx * 4;
                    map.BiomeWeights[bIdx] = (byte)Math.Clamp((int)MathF.Round((wGrass / sum) * 255f), 0, 255);
                    map.BiomeWeights[bIdx + 1] = (byte)Math.Clamp((int)MathF.Round((wForest / sum) * 255f), 0, 255);
                    map.BiomeWeights[bIdx + 2] = (byte)Math.Clamp((int)MathF.Round((wRoad / sum) * 255f), 0, 255);
                    map.BiomeWeights[bIdx + 3] = (byte)Math.Clamp((int)MathF.Round((wRock / sum) * 255f), 0, 255);
                }
            }

            bool IsTerrainValidForSpawn(float x, float z, float minH = 0.28f, float minNy = 0.84f)
            {
                if (MathF.Abs(x) > half - 6f || MathF.Abs(z) > half - 6f) return false;
                if (map.SampleHeight(x, z) < minH) return false;
                if (map.SampleNormal(x, z).Y < minNy) return false;
                var (cx, cz) = map.WorldToCell(x, z);
                return map.WalkableStatic[cz * gs + cx] == 1;
            }

            bool TryFindValidSpotNear(float cx, float cz, out Vec2 result, float minH = 0.28f, float maxOff = 8f)
            {
                if (IsTerrainValidForSpawn(cx, cz, minH)) { result = new Vec2(cx, cz); return true; }
                for (float r = 1.5f; r <= maxOff; r += 1.5f)
                {
                    for (int i = 0; i < 16; i++)
                    {
                        float a = (i / 16f) * MathF.PI * 2f;
                        float tx = cx + MathF.Cos(a) * r;
                        float tz = cz + MathF.Sin(a) * r;
                        if (IsTerrainValidForSpawn(tx, tz, minH))
                        {
                            result = new Vec2(tx, tz);
                            return true;
                        }
                    }
                }
                result = default;
                return false;
            }

            bool IsTooCloseToSettlement(float x, float z, float basePad = 14.5f, float questPad = 12.5f)
            {
                foreach (var b in topo.Bases)
                    if (Dist2D(x, z, b.pos.X, b.pos.Z) < basePad) return true;
                if (Dist2D(x, z, topo.QuestZones.SamuraiHouse.X, topo.QuestZones.SamuraiHouse.Z) < questPad) return true;
                if (Dist2D(x, z, topo.QuestZones.BanditCamp.X, topo.QuestZones.BanditCamp.Z) < questPad) return true;
                if (Dist2D(x, z, topo.QuestZones.EdoiaCity.X, topo.QuestZones.EdoiaCity.Z) < questPad + 3.5f) return true;
                if (Dist2D(x, z, topo.QuestZones.ShumonVillage.X, topo.QuestZones.ShumonVillage.Z) < questPad + 3.5f) return true;
                for (int pi = 0; pi < map.PeasantSettlements.Count; pi++)
                {
                    var ps = map.PeasantSettlements[pi];
                    if (Dist2D(x, z, ps.Center.X, ps.Center.Z) < (ps.IsHomestead ? 11.5f : 8.5f)) return true;
                }
                return false;
            }

            bool IsOnRoadOrFord(float x, float z, float pad = 4.2f)
            {
                for (int ri = 0; ri < topo.Roads.Count; ri++)
                    if (DistToPolyline(x, z, topo.Roads[ri]) < pad) return true;
                for (int fi = 0; fi < topo.Fords.Count; fi++)
                    if (Dist2D(x, z, topo.Fords[fi].X, topo.Fords[fi].Z) < pad + 3.5f) return true;
                return false;
            }

            bool IsNearExisting(float x, float z, float minDist)
            {
                for (int i = 0; i < map.InitialResources.Count; i++)
                    if (Dist2D(x, z, map.InitialResources[i].X, map.InitialResources[i].Z) < minDist) return true;
                for (int i = 0; i < map.InitialBuildings.Count; i++)
                    if (Dist2D(x, z, map.InitialBuildings[i].X, map.InitialBuildings[i].Z) < minDist + 3.0f) return true;
                return false;
            }

            // 3. Starting bases, units, and balanced starting resources for each playable clan
            var groveCenters = new List<GroveSpec>(24);
            (float f, float r, AutoStartRole role)[] villOffsets =
            {
                (5.5f, -3.2f, AutoStartRole.Chop),
                (5.8f, 0.0f, AutoStartRole.Chop),
                (5.5f, 3.2f, AutoStartRole.Forage),
                (3.2f, 5.2f, AutoStartRole.Forage),
            };
            (float x, float z)[] berryOffsets = { (-1.6f, -1.4f), (1.6f, -1.2f), (-1.4f, 1.5f), (1.7f, 1.4f) };

            foreach (var bSpec in topo.Bases)
            {
                var bp = bSpec.pos;
                int team = bSpec.team;
                float toCenterAngle = MathF.Atan2(-bp.X, -bp.Z);
                float fwdX = MathF.Sin(toCenterAngle);
                float fwdZ = MathF.Cos(toCenterAngle);
                float rightX = MathF.Cos(toCenterAngle);
                float rightZ = -MathF.Sin(toCenterAngle);

                map.InitialBuildings.Add(new InitialBuildingSpawn
                {
                    Kind = BuildingKind.TownCenter, Team = team, X = bp.X, Z = bp.Z, Rotation = toCenterAngle
                });

                foreach (var vo in villOffsets)
                {
                    map.InitialUnits.Add(new InitialUnitSpawn
                    {
                        Kind = UnitKind.Villager, Team = team,
                        X = bp.X + fwdX * vo.f + rightX * vo.r,
                        Z = bp.Z + fwdZ * vo.f + rightZ * vo.r,
                        Rotation = toCenterAngle, AutoRole = vo.role,
                    });
                }

                map.InitialUnits.Add(new InitialUnitSpawn
                {
                    Kind = UnitKind.Samurai, Team = team,
                    X = bp.X + fwdX * 7.8f, Z = bp.Z + fwdZ * 7.8f,
                    Rotation = toCenterAngle, AutoRole = AutoStartRole.Patrol,
                    HasPatrolTarget = true, PatrolTarget = new Vec2(bp.X + fwdX * 16f, bp.Z + fwdZ * 16f),
                });

                if (TryFindValidSpotNear(bp.X - rightX * 15.5f + fwdX * 5f, bp.Z - rightZ * 15.5f + fwdZ * 5f, out var gPos, 0.3f, 6f))
                {
                    map.InitialResources.Add(new InitialResourceSpawn
                    {
                        Kind = NatureKind.GoldMine, X = gPos.X, Z = gPos.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.0f, Amount = 900f
                    });
                }

                if (TryFindValidSpotNear(bp.X + rightX * 15.5f - fwdX * 5f, bp.Z + rightZ * 15.5f - fwdZ * 5f, out var sPos, 0.3f, 6f))
                {
                    map.InitialResources.Add(new InitialResourceSpawn
                    {
                        Kind = NatureKind.StoneMine, X = sPos.X, Z = sPos.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.0f, Amount = 650f
                    });
                }

                if (TryFindValidSpotNear(bp.X + fwdX * 11f + rightX * 9.5f, bp.Z + fwdZ * 11f + rightZ * 9.5f, out var berryC, 0.25f, 5f))
                {
                    foreach (var off in berryOffsets)
                    {
                        float bx = berryC.X + off.x;
                        float bz = berryC.Z + off.z;
                        if (IsTerrainValidForSpawn(bx, bz, 0.2f))
                        {
                            map.InitialResources.Add(new InitialResourceSpawn
                            {
                                Kind = NatureKind.BerryBush, X = bx, Z = bz, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 0.92f + rng.NextFloat() * 0.22f, Amount = 140f
                            });
                        }
                    }
                }

                if (TryFindValidSpotNear(bp.X + fwdX * 16f - rightX * 12f, bp.Z + fwdZ * 16f - rightZ * 12f, out var deerC, 0.25f, 6f))
                {
                    for (int d = 0; d < 3; d++)
                    {
                        float da = (d / 3f) * MathF.PI * 2f;
                        float dx = deerC.X + MathF.Cos(da) * 2.8f;
                        float dz = deerC.Z + MathF.Sin(da) * 2.8f;
                        if (IsTerrainValidForSpawn(dx, dz, 0.22f, 0.82f))
                        {
                            map.InitialAnimals.Add(new InitialAnimalSpawn
                            {
                                Kind = NatureKind.Deer, Team = -1, X = dx, Z = dz, Rotation = rng.NextFloat() * MathF.PI * 2f
                            });
                        }
                    }
                }

                // 3 balanced starting woodlines per clan (Sakura, Pine, and sheltered Bamboo/Maple backline)
                groveCenters.Add(new GroveSpec
                {
                    X = bp.X - fwdX * 17f - rightX * 13f, Z = bp.Z - fwdZ * 17f - rightZ * 13f,
                    Radius = 15.5f, Count = 18, Species = NatureKind.TreeSakura
                });
                groveCenters.Add(new GroveSpec
                {
                    X = bp.X - fwdX * 16f + rightX * 15f, Z = bp.Z - fwdZ * 16f + rightZ * 15f,
                    Radius = 16.5f, Count = 19, Species = NatureKind.TreePine
                });
                groveCenters.Add(new GroveSpec
                {
                    X = bp.X - fwdX * 26f + rightX * 1f, Z = bp.Z - fwdZ * 26f + rightZ * 1f,
                    Radius = 16.0f, Count = 18, Species = (team % 2 == 0) ? NatureKind.TreeBamboo : NatureKind.TreeMaple
                });

                if (TryFindValidSpotNear(bp.X + fwdX * 13.5f, bp.Z + fwdZ * 13.5f, out var tPos, 0.32f, 4f))
                    map.ToriiSpots.Add(new ToriiSpot { X = tPos.X, Z = tPos.Z, Angle = toCenterAngle });
            }

            if (TryFindValidSpotNear(topo.ShrineAnchor.X, topo.ShrineAnchor.Z, out var shSpot, 0.3f, 6f))
                map.ToriiSpots.Add(new ToriiSpot { X = shSpot.X, Z = shSpot.Z, Angle = 0.55f });

            // 4. Contested Neutral Gold, Stone & Berry Patches
            foreach (var g in topo.GoldSpots)
            {
                if (TryFindValidSpotNear(g.X, g.Z, out var spot, 0.3f, 7f) && !IsNearExisting(spot.X, spot.Z, 5.0f))
                    map.InitialResources.Add(new InitialResourceSpawn { Kind = NatureKind.GoldMine, X = spot.X, Z = spot.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.05f, Amount = 1100f });
            }
            foreach (var s in topo.StoneSpots)
            {
                if (TryFindValidSpotNear(s.X, s.Z, out var spot, 0.3f, 7f) && !IsNearExisting(spot.X, spot.Z, 5.0f))
                    map.InitialResources.Add(new InitialResourceSpawn { Kind = NatureKind.StoneMine, X = spot.X, Z = spot.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.02f, Amount = 700f });
            }
            foreach (var bc in topo.BerrySpots)
            {
                if (TryFindValidSpotNear(bc.X, bc.Z, out var center, 0.28f, 5f))
                {
                    foreach (var off in berryOffsets)
                    {
                        float bx = center.X + off.x;
                        float bz = center.Z + off.z;
                        if (IsTerrainValidForSpawn(bx, bz, 0.2f) && !IsNearExisting(bx, bz, 1.8f))
                            map.InitialResources.Add(new InitialResourceSpawn { Kind = NatureKind.BerryBush, X = bx, Z = bz, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 0.9f + rng.NextFloat() * 0.22f, Amount = 130f });
                    }
                }
            }

            // 4.5. Living Miyazaki Rural Peasant Villages (2 closer central-valley hamlets + 5 scenic outer hamlets = 6-7 hamlets, 18-22 peaceful peasants!)
            Vec2[] centralValleyAnchorsA = { new(-38, 36), new(-46, 28), new(-30, 46), new(-48, 42), new(-26, 52) };
            Vec2[] centralValleyAnchorsB = { new(38, -36), new(46, -28), new(30, -46), new(48, -42), new(26, -52) };
            Vec2[] ruralAnchors =
            {
                new(-64, 54), new(64, -54), new(-58, -56), new(58, 56),
                new(-112, 32), new(112, -32), new(-34, -112), new(34, 112),
                new(-72, 42), new(72, -42), new(-62, -18), new(62, 18),
                new(-24, -64), new(24, 64), new(-114, -48), new(114, 48),
                new(48, 114), new(-48, -114), new(-16, 74), new(16, -74),
                new(-78, -6), new(78, 6), new(-6, -78), new(6, 78)
            };

            (bool isHomestead, bool isCentral, string name, int farms, bool hasMill, int peasants)[] siteTemplates =
            {
                (true,  true,  "Хутор у Сакуровой Переправы", 2, true,  4),
                (true,  true,  "Усадьба Солнечного Брода",    2, true,  3),
                (true,  false, "Хутор Тихой Реки",            2, true,  3),
                (true,  false, "Рисовая усадьба Долины",      2, false, 3),
                (true,  false, "Дальнее хозяйство с амбаром", 1, true,  3),
                (false, false, "Лесная хижина Сакуры",        1, false, 3),
                (false, false, "Хижина на тропе бамбука",     0, false, 3),
            };

            bool IsSpotClearForPeasantSite(float cx, float cz, float minSpacing, float checkRad, bool isCentral)
            {
                float edgePad = isCentral ? 22f : 28f;
                if (MathF.Abs(cx) > half - edgePad || MathF.Abs(cz) > half - edgePad) return false;
                float minRiver = isCentral ? 10.5f : 13.5f;
                if (topo.RiverDist(cx, cz) < minRiver) return false;
                if (IsTooCloseToSettlement(cx, cz, isCentral ? 23f : 25f, isCentral ? 15f : 19f)) return false;
                if (Dist2D(cx, cz, topo.ShrineAnchor.X, topo.ShrineAnchor.Z) < 14.5f) return false;
                float centerRoadPad = isCentral ? 5.8f : 7.8f;
                if (IsOnRoadOrFord(cx, cz, centerRoadPad)) return false;
                if (IsNearExisting(cx, cz, isCentral ? 6.2f : 7.2f)) return false;
                for (int i = 0; i < map.PeasantSettlements.Count; i++)
                    if (Dist2D(cx, cz, map.PeasantSettlements[i].Center.X, map.PeasantSettlements[i].Center.Z) < minSpacing) return false;
                (float ox, float oz)[] probes = { (0, 0), (checkRad, 0), (-checkRad, 0), (0, checkRad), (0, -checkRad) };
                float probeMinH = isCentral ? 0.30f : 0.36f;
                float probeMinNy = isCentral ? 0.82f : 0.85f;
                float probeRiver = isCentral ? 9.0f : 10.5f;
                float probeRoad = isCentral ? 4.4f : 5.0f;
                foreach (var (ox, oz) in probes)
                {
                    float px = cx + ox, pz = cz + oz;
                    if (!IsTerrainValidForSpawn(px, pz, probeMinH, probeMinNy)) return false;
                    if (topo.RiverDist(px, pz) < probeRiver) return false;
                    if (IsOnRoadOrFord(px, pz, probeRoad)) return false;
                    if (IsNearExisting(px, pz, 4.2f)) return false;
                }
                return true;
            }

            float[] spacings = { 32f, 25f, 19f };
            for (int si = 0; si < siteTemplates.Length; si++)
            {
                var tpl = siteTemplates[si];
                float checkRad = tpl.isHomestead ? 5.8f : 3.2f;
                bool foundCenter = false;
                Vec2 center = default;
                Vec2[] anchorPool = si == 0 ? centralValleyAnchorsA : si == 1 ? centralValleyAnchorsB : ruralAnchors;
                float maxSearchR = tpl.isCentral ? 22f : 18f;

                foreach (float spacing in spacings)
                {
                    for (int c = 0; c < anchorPool.Length && !foundCenter; c++)
                    {
                        var b = tpl.isCentral ? anchorPool[c] : anchorPool[(si * 3 + c) % anchorPool.Length];
                        for (float r = 0f; r <= maxSearchR && !foundCenter; r += 3f)
                        {
                            int steps = r == 0f ? 1 : 10;
                            for (int s = 0; s < steps; s++)
                            {
                                float ang = (s / (float)steps) * MathF.PI * 2f + rng.NextFloat() * 0.35f;
                                float cx = b.X + MathF.Cos(ang) * r;
                                float cz = b.Z + MathF.Sin(ang) * r;
                                if (IsSpotClearForPeasantSite(cx, cz, spacing, checkRad, tpl.isCentral))
                                {
                                    center = new Vec2(cx, cz);
                                    foundCenter = true;
                                    break;
                                }
                            }
                        }
                    }
                    if (foundCenter) break;
                }
                // Fallback to general rural anchors if a central anchor was blocked on a 5-player map
                if (!foundCenter && tpl.isCentral)
                {
                    for (int c = 0; c < ruralAnchors.Length && !foundCenter; c++)
                    {
                        var b = ruralAnchors[(si * 5 + c) % ruralAnchors.Length];
                        for (float r = 0f; r <= 18f && !foundCenter; r += 3f)
                        {
                            int steps = r == 0f ? 1 : 8;
                            for (int s = 0; s < steps; s++)
                            {
                                float ang = (s / (float)steps) * MathF.PI * 2f;
                                float cx = b.X + MathF.Cos(ang) * r;
                                float cz = b.Z + MathF.Sin(ang) * r;
                                if (IsSpotClearForPeasantSite(cx, cz, 22f, checkRad, true))
                                {
                                    center = new Vec2(cx, cz);
                                    foundCenter = true;
                                    break;
                                }
                            }
                        }
                    }
                }
                if (!foundCenter) continue;

                float rot = rng.NextFloat() * MathF.PI * 2f;
                float fX = MathF.Sin(rot), fZ = MathF.Cos(rot), rX = MathF.Cos(rot), rZ = -MathF.Sin(rot);
                var ps = new PeasantSettlement { Id = si + 1, IsHomestead = tpl.isHomestead, Name = tpl.name, Center = center };
                ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.House, X = center.X, Z = center.Z, Rotation = rot });

                bool IsHamletBuildingClear(float bx, float bz, BuildingKind bKind, float minNy)
                {
                    if (!IsTerrainValidForSpawn(bx, bz, 0.28f, minNy)) return false;
                    if (topo.RiverDist(bx, bz) < 8.5f || IsOnRoadOrFord(bx, bz, 4.0f)) return false;
                    float bRad = GameData.GetBuilding(bKind).FootprintRadius;
                    for (int eb = 0; eb < ps.Buildings.Count; eb++)
                    {
                        var existing = ps.Buildings[eb];
                        float eRad = GameData.GetBuilding(existing.Kind).FootprintRadius;
                        if (Dist2D(bx, bz, existing.X, existing.Z) < eRad + bRad + 1.2f)
                            return false;
                    }
                    return true;
                }

                if (tpl.farms >= 2)
                {
                    float fx1 = center.X + fX * 7.4f - rX * 3.1f, fz1 = center.Z + fZ * 7.4f - rZ * 3.1f;
                    if (IsHamletBuildingClear(fx1, fz1, BuildingKind.Farm, 0.80f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Farm, X = fx1, Z = fz1, Rotation = rot });
                    float fx2 = center.X + fX * 7.4f + rX * 3.1f, fz2 = center.Z + fZ * 7.4f + rZ * 3.1f;
                    if (IsHamletBuildingClear(fx2, fz2, BuildingKind.Farm, 0.80f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Farm, X = fx2, Z = fz2, Rotation = rot });
                }
                else if (tpl.farms == 1)
                {
                    float fx1 = center.X + fX * 7.4f + rX * 0.6f, fz1 = center.Z + fZ * 7.4f + rZ * 0.6f;
                    if (IsHamletBuildingClear(fx1, fz1, BuildingKind.Farm, 0.80f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Farm, X = fx1, Z = fz1, Rotation = rot });
                }
                if (tpl.hasMill)
                {
                    float mx = center.X - rX * 7.8f - fX * 0.8f, mz = center.Z - rZ * 7.8f - fZ * 0.8f;
                    if (IsHamletBuildingClear(mx, mz, BuildingKind.Mill, 0.82f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Mill, X = mx, Z = mz, Rotation = rot + MathF.PI * 0.5f });
                }

                bool IsPeasantSpawnClear(float px, float pz)
                {
                    if (!IsTerrainValidForSpawn(px, pz, 0.30f, 0.82f)) return false;
                    for (int eb = 0; eb < ps.Buildings.Count; eb++)
                    {
                        var existing = ps.Buildings[eb];
                        if (existing.Kind == BuildingKind.Farm) continue;
                        float eRad = GameData.GetBuilding(existing.Kind).FootprintRadius;
                        if (Dist2D(px, pz, existing.X, existing.Z) < eRad + 1.35f)
                            return false;
                    }
                    return true;
                }

                for (int p = 0; p < tpl.peasants; p++)
                {
                    float pAng = rot + 0.65f + (p / (float)Math.Max(1, tpl.peasants)) * MathF.PI * 1.65f;
                    float pRad = tpl.isHomestead ? 4.4f + (p % 2) * 1.15f : 3.9f + (p % 2) * 0.9f;
                    Vec2 validP = new Vec2(center.X + MathF.Cos(pAng) * pRad, center.Z + MathF.Sin(pAng) * pRad);
                    if (!IsPeasantSpawnClear(validP.X, validP.Z))
                    {
                        bool foundP = false;
                        for (float sr = 3.8f; sr <= 7.5f && !foundP; sr += 0.9f)
                        {
                            for (int a = 0; a < 12; a++)
                            {
                                float ang = pAng + (a / 12f) * MathF.PI * 2f;
                                float cx = center.X + MathF.Cos(ang) * sr;
                                float cz = center.Z + MathF.Sin(ang) * sr;
                                if (IsPeasantSpawnClear(cx, cz))
                                {
                                    validP = new Vec2(cx, cz);
                                    foundP = true;
                                    break;
                                }
                            }
                        }
                    }
                    ps.PeasantSpawns.Add(new PeasantSpawnPoint { X = validP.X, Z = validP.Z, Rotation = pAng + MathF.PI });
                }
                map.PeasantSettlements.Add(ps);
            }

            // 5. Lush Abundant Ecological Miyazaki Forest Groves (~680-800 Trees, 125 Wood, Pure-Species Biome Regions + Strict Poisson-Disk Spacing!)
            var placedTrees = new List<(float x, float z, NatureKind kind)>(896);
            const int treeHashDim = 32;
            const float treeHashCell = MapData.MapWorldSize / treeHashDim; // ~9.375m (>= 7.8m cross-species radius)
            var treeHash = new List<int>[treeHashDim * treeHashDim];
            int nonTreeResourceCount = map.InitialResources.Count;

            int TreeHashIdx(float x, float z, out int hx, out int hz)
            {
                hx = Math.Clamp((int)MathF.Floor((x + half) / treeHashCell), 0, treeHashDim - 1);
                hz = Math.Clamp((int)MathF.Floor((z + half) / treeHashCell), 0, treeHashDim - 1);
                return hz * treeHashDim + hx;
            }

            bool IsEcologicalTreeSpotClear(float tx, float tz, NatureKind species, float basePad = 13.5f, float questPad = 12.0f, float roadPad = 4.4f)
            {
                if (IsTooCloseToSettlement(tx, tz, basePad, questPad)) return false;
                if (IsOnRoadOrFord(tx, tz, roadPad)) return false;
                if (!IsTerrainValidForSpawn(tx, tz, 0.30f, 0.83f)) return false;
                if (topo.RiverDist(tx, tz) < 8.2f) return false;

                // Keep clear of mines, berries, player buildings, and rural hamlet buildings
                for (int i = 0; i < nonTreeResourceCount; i++)
                {
                    var r = map.InitialResources[i];
                    if (Dist2D(tx, tz, r.X, r.Z) < 3.4f) return false;
                }
                for (int i = 0; i < map.InitialBuildings.Count; i++)
                {
                    var b = map.InitialBuildings[i];
                    if (Dist2D(tx, tz, b.X, b.Z) < 6.5f) return false;
                }
                for (int pi = 0; pi < map.PeasantSettlements.Count; pi++)
                {
                    var ps = map.PeasantSettlements[pi];
                    for (int bi = 0; bi < ps.Buildings.Count; bi++)
                    {
                        var bb = ps.Buildings[bi];
                        if (Dist2D(tx, tz, bb.X, bb.Z) < 4.6f) return false;
                    }
                }

                // Strict Poisson-disk trunk spacing (same species) + wide ecological buffer between DIFFERENT species
                float sameMin = GetSpeciesMinSpacing(species);
                float sameMinSq = sameMin * sameMin;
                const float crossSpeciesMin = 7.8f;
                const float crossMinSq = crossSpeciesMin * crossSpeciesMin;

                TreeHashIdx(tx, tz, out int cx, out int cz);
                int minX = Math.Max(0, cx - 1), maxX = Math.Min(treeHashDim - 1, cx + 1);
                int minZ = Math.Max(0, cz - 1), maxZ = Math.Min(treeHashDim - 1, cz + 1);
                for (int hz = minZ; hz <= maxZ; hz++)
                {
                    int row = hz * treeHashDim;
                    for (int hx = minX; hx <= maxX; hx++)
                    {
                        var bucket = treeHash[row + hx];
                        if (bucket == null) continue;
                        for (int k = 0; k < bucket.Count; k++)
                        {
                            var pt = placedTrees[bucket[k]];
                            float dx = tx - pt.x;
                            float dz = tz - pt.z;
                            float dSq = dx * dx + dz * dz;
                            float reqSq = pt.kind == species ? sameMinSq : crossMinSq;
                            if (dSq < reqSq) return false;
                        }
                    }
                }
                return true;
            }

            void AddEcologicalTree(float tx, float tz, NatureKind species)
            {
                map.InitialResources.Add(new InitialResourceSpawn
                {
                    Kind = species,
                    X = tx,
                    Z = tz,
                    Rotation = rng.NextFloat() * MathF.PI * 2f,
                    Scale = PickSpeciesScale(ref rng, species),
                    Amount = 125f
                });
                int idx = placedTrees.Count;
                placedTrees.Add((tx, tz, species));
                int hIdx = TreeHashIdx(tx, tz, out _, out _);
                var bucket = treeHash[hIdx];
                if (bucket == null)
                {
                    bucket = new List<int>(8);
                    treeHash[hIdx] = bucket;
                }
                bucket.Add(idx);
            }

            // 5a. Pure Hanami Sakura framing sunny Torii avenues, sacred shrines & peasant hamlet borders
            for (int ti = 0; ti < map.ToriiSpots.Count; ti++)
            {
                var ts = map.ToriiSpots[ti];
                float sideX = MathF.Cos(ts.Angle);
                float sideZ = -MathF.Sin(ts.Angle);
                float fwdX = MathF.Sin(ts.Angle);
                float fwdZ = MathF.Cos(ts.Angle);
                for (int s = -1; s <= 1; s += 2)
                {
                    for (int row = 0; row < 2; row++)
                    {
                        float tx = ts.X + sideX * (s * (7.5f + row * 3.8f)) + fwdX * ((row - 0.5f) * 4.5f);
                        float tz = ts.Z + sideZ * (s * (7.5f + row * 3.8f)) + fwdZ * ((row - 0.5f) * 4.5f);
                        if (IsEcologicalTreeSpotClear(tx, tz, NatureKind.TreeSakura, 11.5f, 10.5f, 4.4f))
                            AddEcologicalTree(tx, tz, NatureKind.TreeSakura);
                    }
                }
            }

            for (int pi = 0; pi < map.PeasantSettlements.Count; pi++)
            {
                var ps = map.PeasantSettlements[pi];
                // Sunny homesteads framed by pure Sakura; quiet riverside cottages sheltered by pure Bamboo
                NatureKind villageTree = ps.IsHomestead ? NatureKind.TreeSakura : NatureKind.TreeBamboo;
                int count = ps.IsHomestead ? 4 : 6;
                for (int k = 0; k < count; k++)
                {
                    float ang = k * (MathF.PI * 2f / count) + rng.NextFloat() * 0.55f;
                    float dist = (ps.IsHomestead ? 10.2f : 8.2f) + rng.NextFloat() * 3.2f;
                    float tx = ps.Center.X + MathF.Cos(ang) * dist;
                    float tz = ps.Center.Z + MathF.Sin(ang) * dist;
                    if (IsEcologicalTreeSpotClear(tx, tz, villageTree, 12.5f, 11.0f, 4.4f))
                        AddEcologicalTree(tx, tz, villageTree);
                }
            }

            // 5b. Pure Bamboo Forests (Takebayashi) along cool riverbanks & moist hollows
            for (int fi = 0; fi < topo.Fords.Count; fi++)
            {
                var f = topo.Fords[fi];
                float bankX = -MathF.Cos(f.Angle);
                float bankZ = MathF.Sin(f.Angle);
                float roadX = MathF.Sin(f.Angle);
                float roadZ = MathF.Cos(f.Angle);
                for (int side = -1; side <= 1; side += 2)
                {
                    groveCenters.Add(new GroveSpec
                    {
                        X = f.X + bankX * (side * 22f) + roadX * (side * 14f),
                        Z = f.Z + bankZ * (side * 22f) + roadZ * (side * 14f),
                        Radius = 15.0f,
                        Count = 28,
                        Species = NatureKind.TreeBamboo
                    });
                }
            }
            groveCenters.Add(new GroveSpec { X = -24, Z = -22, Radius = 14.5f, Count = 26, Species = NatureKind.TreeBamboo });
            groveCenters.Add(new GroveSpec { X = 24,  Z = 22,  Radius = 14.5f, Count = 26, Species = NatureKind.TreeBamboo });

            // 5c. Pure Sunny Sakura Meadows (Hanami — 4 outer groves)
            groveCenters.Add(new GroveSpec { X = -24, Z = 44,  Radius = 16.5f, Count = 20, Species = NatureKind.TreeSakura });
            groveCenters.Add(new GroveSpec { X = 24,  Z = -44, Radius = 16.5f, Count = 20, Species = NatureKind.TreeSakura });
            groveCenters.Add(new GroveSpec { X = -58, Z = 86,  Radius = 18.0f, Count = 22, Species = NatureKind.TreeSakura });
            groveCenters.Add(new GroveSpec { X = 58,  Z = -86, Radius = 18.0f, Count = 22, Species = NatureKind.TreeSakura });

            // 5d. Pure Autumn Maple Slopes (Momiji — 6 scenic hillside groves)
            groveCenters.Add(new GroveSpec { X = -112, Z = 34,   Radius = 21.0f, Count = 24, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = 112,  Z = -34,  Radius = 21.0f, Count = 24, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = -36,  Z = -112, Radius = 21.0f, Count = 24, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = 36,   Z = 112,  Radius = 21.0f, Count = 24, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = -74,  Z = -18,  Radius = 18.5f, Count = 20, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = 74,   Z = 18,   Radius = 18.5f, Count = 20, Species = NatureKind.TreeMaple });

            // 5e. Pure Mountain Pine/Cedar Woods (Sugi/Matsu — 8 lush outer valley ridges & passes)
            groveCenters.Add(new GroveSpec { X = -118, Z = 118,  Radius = 24.0f, Count = 28, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 118,  Z = -118, Radius = 24.0f, Count = 28, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -118, Z = -118, Radius = 24.0f, Count = 28, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 118,  Z = 118,  Radius = 24.0f, Count = 28, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -124, Z = -42,  Radius = 22.0f, Count = 24, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 124,  Z = 42,   Radius = 22.0f, Count = 24, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -82,  Z = -116, Radius = 22.0f, Count = 24, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 82,   Z = 116,  Radius = 22.0f, Count = 24, Species = NatureKind.TreePine });

            foreach (var grove in groveCenters)
            {
                int placed = 0;
                int attempts = 0;
                int maxAttempts = grove.Count * 22;
                while (placed < grove.Count && attempts < maxAttempts)
                {
                    attempts++;
                    float angle = rng.NextFloat() * MathF.PI * 2f;
                    float dist = MathF.Sqrt(rng.NextFloat()) * grove.Radius;
                    float tx = grove.X + MathF.Cos(angle) * dist;
                    float tz = grove.Z + MathF.Sin(angle) * dist;
                    if (!IsEcologicalTreeSpotClear(tx, tz, grove.Species)) continue;
                    AddEcologicalTree(tx, tz, grove.Species);
                    placed++;
                }
            }

            // 5f. Ecological Biome Fill Pass (targets ~740 trees across valley, strictly zoned by elevation/river/rim!)
            int fallbackAttempts = 0;
            while (placedTrees.Count < 740 && fallbackAttempts < 9500)
            {
                fallbackAttempts++;
                float tx = (rng.NextFloat() * 2f - 1f) * (half - 8f);
                float tz = (rng.NextFloat() * 2f - 1f) * (half - 8f);
                float h = map.SampleHeight(tx, tz);
                float rDist = topo.RiverDist(tx, tz);
                float rim = MathF.Max(MathF.Abs(tx), MathF.Abs(tz));

                NatureKind kind;
                if (h >= 2.40f || rim >= 104f)
                    kind = NatureKind.TreePine;
                else if (h >= 1.65f)
                    kind = NatureKind.TreeMaple;
                else if (rDist >= 9.0f && rDist <= 24.0f)
                    kind = NatureKind.TreeBamboo;
                else
                    kind = NatureKind.TreeSakura;

                if (!IsEcologicalTreeSpotClear(tx, tz, kind, 15.0f, 13.0f, 4.8f)) continue;
                AddEcologicalTree(tx, tz, kind);
            }

            // Fox groups + Sacred White Wolf Amaterasu
            Vec2[] foxCenters = { new(-68f, -31f), new(68f, 31f) };
            foreach (var fc in foxCenters)
            {
                if (!TryFindValidSpotNear(fc.X, fc.Z, out var center, 0.25f, 4f)) continue;
                for (int i = 0; i < 3; i++)
                {
                    float a = (i / 3f) * MathF.PI * 2f + 0.5f;
                    float fx = center.X + MathF.Cos(a) * 2.8f;
                    float fz = center.Z + MathF.Sin(a) * 2.8f;
                    if (IsTerrainValidForSpawn(fx, fz, 0.25f, 0.82f))
                        map.InitialAnimals.Add(new InitialAnimalSpawn { Kind = NatureKind.Fox, Team = -1, X = fx, Z = fz, Rotation = rng.NextFloat() * MathF.PI * 2f });
                }
            }

            var wolfPos = TryFindValidSpotNear(topo.ShrineAnchor.X + 2.5f, topo.ShrineAnchor.Z + 2.5f, out var wp, 0.28f, 5f)
                ? wp : new Vec2(topo.ShrineAnchor.X + 2.5f, topo.ShrineAnchor.Z + 2.5f);
            map.InitialAnimals.Add(new InitialAnimalSpawn
            {
                Kind = NatureKind.AmaterasuWolf, Team = -1, X = wolfPos.X, Z = wolfPos.Z, Rotation = 0.55f, IsSacred = true
            });

            return map;
        }
    }
}
