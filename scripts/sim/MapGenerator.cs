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
        public float DeckBaseY;
        public float SlopeZ;
        public float HalfLen;
        public float HalfWidth;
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

    public sealed class EnterpriseSiteSpawn
    {
        public int Id;
        public EnterpriseKind Kind;
        public string Name = "";
        public string Description = "";
        public Vec2 Center;
        public float Rotation;
        public BuildingKind MainBuildingKind;
        public Vec2 HelperHousePos;
        public bool HasHelperHouse;
        public string TaskKind = "hunt";
        public int ReqWood;
        public int ReqFood;
        public int ReqStone;
        public int ReqGold;
        public bool ThreatsAreBandits;
        public Vec2 ThreatCenter;
        public bool HasWorkFace;
        public Vec2 WorkFacePos;
        public readonly List<PeasantSpawnPoint> PeasantSpawns = new List<PeasantSpawnPoint>(2);
        public readonly List<Vec2> DeerSpawns = new List<Vec2>(3);
    }

    public sealed class MapData
    {
        public const float MapHalf = 225f;
        public const float MapWorldSize = 450f;
        public const int MapGridSize = 240;
        public const float MapCellSize = MapWorldSize / MapGridSize; // 1.875f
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
        public readonly Vec2[] PlayerBases = new Vec2[TeamConstants.MaxPlayableTeams];
        public readonly bool[] HasPlayerBase = new bool[TeamConstants.MaxPlayableTeams];
        public QuestZones QuestZones = new QuestZones();
        public readonly List<PeasantSettlement> PeasantSettlements = new List<PeasantSettlement>(10);
        public readonly List<EnterpriseSiteSpawn> NeutralEnterprises = new List<EnterpriseSiteSpawn>(6);
        public readonly List<FordInfo> Fords = new List<FordInfo>(6);
        public readonly List<ToriiSpot> ToriiSpots = new List<ToriiSpot>(8);
        public readonly List<InitialBuildingSpawn> InitialBuildings = new List<InitialBuildingSpawn>(8);
        public readonly List<InitialUnitSpawn> InitialUnits = new List<InitialUnitSpawn>(32);
        public readonly List<InitialResourceSpawn> InitialResources = new List<InitialResourceSpawn>(450);
        public readonly List<InitialAnimalSpawn> InitialAnimals = new List<InitialAnimalSpawn>(32);

        public float SampleRawTerrainHeight(float x, float z)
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

        public bool IsOnBridge(float x, float z, float pad = 0f)
        {
            for (int i = 0; i < Fords.Count; i++)
            {
                var f = Fords[i];
                float halfL = (f.HalfLen > 0.1f ? f.HalfLen : 7.60f) + pad;
                float halfW = (f.HalfWidth > 0.1f ? f.HalfWidth : 2.35f) + pad;
                float dx = x - f.X;
                float dz = z - f.Z;
                if (dx * dx + dz * dz > (halfL + 1.5f) * (halfL + 1.5f)) continue;
                float s = MathF.Sin(f.Angle);
                float c = MathF.Cos(f.Angle);
                float lz = dx * s + dz * c;   // Bridge local +Z (along span)
                float lx = dx * c - dz * s;   // Bridge local +X (across deck width)
                if (MathF.Abs(lx) <= halfW && MathF.Abs(lz) <= halfL)
                    return true;
            }
            return false;
        }

        public bool TrySampleBridgeDeckY(float x, float z, out float deckY)
        {
            deckY = 0f;
            bool hit = false;
            for (int i = 0; i < Fords.Count; i++)
            {
                var f = Fords[i];
                float halfL = f.HalfLen > 0.1f ? f.HalfLen : 7.60f;
                float halfW = f.HalfWidth > 0.1f ? f.HalfWidth : 2.35f;
                float dx = x - f.X;
                float dz = z - f.Z;
                float maxR = halfL + 1.2f;
                if (dx * dx + dz * dz > maxR * maxR) continue;
                float s = MathF.Sin(f.Angle);
                float c = MathF.Cos(f.Angle);
                float lz = dx * s + dz * c;
                float lx = dx * c - dz * s;
                float absZ = MathF.Abs(lz);
                if (MathF.Abs(lx) <= halfW + 0.35f && absZ <= halfL + 0.65f)
                {
                    // Exact measured parabolic timber arch profile of prop_drum_bridge (+0.97m crown tapering to ends)
                    float t = Math.Clamp(absZ / (halfL + 0.25f), 0f, 1f);
                    float arch = 0.97f * (1f - t * t);
                    float rawY = f.DeckBaseY + arch + lz * f.SlopeZ;
                    // Smooth ramp blend over the outermost 0.85m onto riverbank approaches
                    if (absZ > halfL - 0.25f)
                    {
                        float rampT = Math.Clamp((absZ - (halfL - 0.25f)) / 0.90f, 0f, 1f);
                        float rawGround = SampleRawTerrainHeight(x, z);
                        rawY = rawY + (rawGround - rawY) * (rampT * rampT * (3f - 2f * rampT));
                    }
                    if (!hit || rawY > deckY)
                    {
                        deckY = rawY;
                        hit = true;
                    }
                }
            }
            return hit;
        }

        public float SampleHeight(float x, float z)
        {
            float terrainH = SampleRawTerrainHeight(x, z);
            if (TrySampleBridgeDeckY(x, z, out float bridgeY))
                return MathF.Max(terrainH, bridgeY);
            return terrainH;
        }

        public Vec3 SampleNormal(float x, float z)
        {
            float eps = CellSize * 0.75f;
            float hL = SampleRawTerrainHeight(x - eps, z);
            float hR = SampleRawTerrainHeight(x + eps, z);
            float hD = SampleRawTerrainHeight(x, z - eps);
            float hU = SampleRawTerrainHeight(x, z + eps);
            float nx = hL - hR;
            float ny = 2f * eps;
            float nz = hD - hU;
            float len = MathF.Sqrt(nx * nx + ny * ny + nz * nz);
            if (len < 1e-6f) return new Vec3(0f, 1f, 0f);
            return new Vec3(nx / len, ny / len, nz / len);
        }

        public bool IsWater(float x, float z) => !IsOnBridge(x, z, 0.25f) && SampleRawTerrainHeight(x, z) < WaterY;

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

        private static void Shuffle<T>(T[] arr, ref Mulberry32 rng)
        {
            for (int i = arr.Length - 1; i > 0; i--)
            {
                int j = rng.NextInt(i + 1);
                (arr[i], arr[j]) = (arr[j], arr[i]);
            }
        }

        private static Vec2 RotQuarter(Vec2 v, int q) => (q & 3) switch
        {
            1 => new Vec2(-v.Z, v.X),
            2 => new Vec2(-v.X, -v.Z),
            3 => new Vec2(v.Z, -v.X),
            _ => v,
        };

        private static Vec2 InvRotQuarter(float x, float z, int q) => (q & 3) switch
        {
            1 => new Vec2(z, -x),
            2 => new Vec2(-x, -z),
            3 => new Vec2(-z, x),
            _ => new Vec2(x, z),
        };

        private static float DiagRiverDist(float x, float z, float phase, float amp1 = 10.5f, float amp2 = 4.5f, float freq1 = 0.036f)
        {
            float u = (x + z) * InvSqrt2;
            float v = (x - z) * InvSqrt2;
            float meander = MathF.Sin(u * freq1 + phase) * amp1 + MathF.Cos(u * 0.017f - phase * 0.5f) * amp2;
            return MathF.Abs(v - meander);
        }

        private static FordInfo DiagRiverPointAt(float u, float phase, float amp1 = 10.5f, float amp2 = 4.5f, float freq1 = 0.036f)
        {
            float meander = MathF.Sin(u * freq1 + phase) * amp1 + MathF.Cos(u * 0.017f - phase * 0.5f) * amp2;
            float dMeander = amp1 * freq1 * MathF.Cos(u * freq1 + phase) - amp2 * 0.017f * MathF.Sin(u * 0.017f - phase * 0.5f);
            float crossX = (1f - dMeander) * InvSqrt2;
            float crossZ = -(1f + dMeander) * InvSqrt2;
            return new FordInfo
            {
                X = (u + meander) * InvSqrt2,
                Z = (u - meander) * InvSqrt2,
                Angle = MathF.Atan2(crossX, crossZ),
            };
        }

        private static TopologyLayout BuildTopology(int playerCount, float riverPhase, ref Mulberry32 rng)
        {
            var t = new TopologyLayout();
            if (playerCount == 2)
            {
                // Seeded true randomization on spacious 450x450m valley (1.5x scale)
                int rotQ = rng.NextInt(4);
                float rotAng = rotQ * (MathF.PI * 0.5f);
                float amp1 = 11.5f + rng.NextFloat() * 6.5f;
                float amp2 = 4.5f + rng.NextFloat() * 4.0f;
                float freq1 = 0.020f + rng.NextFloat() * 0.008f;
                float bxOff = (rng.NextFloat() - 0.5f) * 20f;
                float bzOff = (rng.NextFloat() - 0.5f) * 20f;
                Vec2 R(float x, float z) => RotQuarter(new Vec2(x, z), rotQ);
                FordInfo RF(FordInfo f)
                {
                    var p = RotQuarter(new Vec2(f.X, f.Z), rotQ);
                    return new FordInfo { X = p.X, Z = p.Z, Angle = f.Angle - rotAng };
                }

                var b0Raw = new Vec2(-132f + bxOff, 129f + bzOff);
                var b1Raw = new Vec2(132f - bxOff, -129f - bzOff);
                var b0 = RotQuarter(b0Raw, rotQ);
                var b1 = RotQuarter(b1Raw, rotQ);
                float f1u = -92f - rng.NextFloat() * 14f;
                float fMidU = (rng.NextFloat() - 0.5f) * 20f;
                float f2u = 92f + rng.NextFloat() * 14f;
                var f1Raw = DiagRiverPointAt(f1u, riverPhase, amp1, amp2, freq1);
                var fMidRaw = DiagRiverPointAt(fMidU, riverPhase, amp1, amp2, freq1);
                var f2Raw = DiagRiverPointAt(f2u, riverPhase, amp1, amp2, freq1);
                var f1 = RF(f1Raw);
                var fMid = RF(fMidRaw);
                var f2 = RF(f2Raw);

                t.MapTitle = "Долина Синсю (2 игрока · 1×1)";
                t.Bases.Add((0, b0));
                t.Bases.Add((1, b1));
                t.Fords.Add(f1);
                t.Fords.Add(fMid);
                t.Fords.Add(f2);
                t.Roads.Add(new[] { b0, R(-103f, 39f), R(f1Raw.X - 12f, f1Raw.Z + 12f), new Vec2(f1.X, f1.Z), R(f1Raw.X + 12f, f1Raw.Z - 12f), R(33f, -100f), b1 });
                t.Roads.Add(new[] { b0, R(-44f, 44f), new Vec2(fMid.X, fMid.Z), R(44f, -44f), b1 });
                t.Roads.Add(new[] { b0, R(-33f, 103f), R(f2Raw.X - 12f, f2Raw.Z + 12f), new Vec2(f2.X, f2.Z), R(f2Raw.X + 12f, f2Raw.Z - 12f), R(103f, -39f), b1 });

                // Core story quest zones cleanly >= 75m from BOTH bases with seeded organic variation
                float qJit1 = (rng.NextFloat() - 0.5f) * 18f;
                float qJit2 = (rng.NextFloat() - 0.5f) * 18f;
                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = R(-36f + qJit1, 154f + qJit2 * 0.4f),
                    BanditCamp = R(39f - qJit1, -154f - qJit2 * 0.4f),
                    EdoiaCity = R(-128f + qJit2 * 0.5f, -114f + qJit1 * 0.5f),
                    ShumonVillage = R(132f - qJit2 * 0.5f, 116f - qJit1 * 0.5f),
                };
                t.RiverDist = (x, z) =>
                {
                    var p = InvRotQuarter(x, z, rotQ);
                    return DiagRiverDist(p.X, p.Z, riverPhase, amp1, amp2, freq1);
                };
                float gJ1 = (rng.NextFloat() - 0.5f) * 14f;
                float gJ2 = (rng.NextFloat() - 0.5f) * 14f;
                t.GoldSpots.AddRange(new[]
                {
                    R(-26f + gJ1, 64f + gJ2), R(26f - gJ1, -64f - gJ2),
                    R(-75f + gJ2, -46f - gJ1), R(75f - gJ2, 46f + gJ1),
                    R(-110f + gJ1 * 0.5f, 24f + gJ2), R(110f - gJ1 * 0.5f, -24f - gJ2),
                    R(-22f - gJ2, -102f + gJ1), R(22f + gJ2, 102f - gJ1),
                    R(-152f + gJ1 * 0.4f, 62f + gJ2 * 0.4f), R(152f - gJ1 * 0.4f, -62f - gJ2 * 0.4f),
                });
                t.StoneSpots.AddRange(new[]
                {
                    R(-72f + gJ1, 8f + gJ2), R(72f - gJ1, -8f - gJ2),
                    R(-8f - gJ2, 78f + gJ1), R(8f + gJ2, -78f - gJ1),
                    R(-114f + gJ2 * 0.4f, -58f + gJ1 * 0.4f), R(114f - gJ2 * 0.4f, 58f - gJ1 * 0.4f),
                });
                t.BerrySpots.AddRange(new[]
                {
                    R(-84f + gJ2 * 0.6f, -32f + gJ1 * 0.6f), R(84f - gJ2 * 0.6f, 32f - gJ1 * 0.6f),
                    R(-36f + gJ1 * 0.5f, -88f + gJ2 * 0.5f), R(36f - gJ1 * 0.5f, 88f - gJ2 * 0.5f),
                });
                t.ShrineAnchor = R(-54f + gJ1 * 0.5f, -21f + gJ2 * 0.5f);
                return t;
            }

            if (playerCount == 3)
            {
                const float R = 148f;
                float rotOff = rng.NextFloat() * MathF.PI * 2f;
                float waveAmp = 5.5f + rng.NextFloat() * 3.5f;
                float[] baseAngles = { MathF.PI * 0.75f + rotOff, -MathF.PI * 0.58f + rotOff, MathF.PI * 0.08f + rotOff };
                float[] armAngles = { baseAngles[0] + MathF.PI / 3f, baseAngles[1] + MathF.PI / 3f, baseAngles[2] + MathF.PI / 3f };
                t.MapTitle = "Тройное Кольцо (3 игрока · 3 Клана)";
                for (int i = 0; i < 3; i++)
                {
                    t.Bases.Add((i, new Vec2(MathF.Cos(baseAngles[i]) * R, MathF.Sin(baseAngles[i]) * R)));
                    t.Fords.Add(new FordInfo
                    {
                        X = MathF.Cos(armAngles[i]) * 82f,
                        Z = MathF.Sin(armAngles[i]) * 82f,
                        Angle = MathF.Atan2(-MathF.Sin(armAngles[i]), MathF.Cos(armAngles[i])),
                    });
                }
                t.Roads.Add(new[] { t.Bases[0].pos, new Vec2(t.Fords[0].X, t.Fords[0].Z), t.Bases[1].pos });
                t.Roads.Add(new[] { t.Bases[1].pos, new Vec2(t.Fords[1].X, t.Fords[1].Z), t.Bases[2].pos });
                t.Roads.Add(new[] { t.Bases[2].pos, new Vec2(t.Fords[2].X, t.Fords[2].Z), t.Bases[0].pos });
                for (int i = 0; i < 3; i++) t.Roads.Add(new[] { t.Bases[i].pos, new Vec2(0f, 0f) });
                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = new Vec2(MathF.Cos(armAngles[2]) * 146f, MathF.Sin(armAngles[2]) * 146f),
                    BanditCamp = new Vec2(MathF.Cos(armAngles[0]) * 146f, MathF.Sin(armAngles[0]) * 146f),
                    EdoiaCity = new Vec2(MathF.Cos(armAngles[1]) * 148f, MathF.Sin(armAngles[1]) * 148f),
                    ShumonVillage = new Vec2(MathF.Cos(rotOff) * 14f, MathF.Sin(rotOff) * 14f),
                };
                t.RiverDist = (x, z) =>
                {
                    if (MathF.Sqrt(x * x + z * z) < 38f) return 100f;
                    float minD = 999f;
                    for (int i = 0; i < 3; i++)
                    {
                        float ax = MathF.Cos(armAngles[i]);
                        float az = MathF.Sin(armAngles[i]);
                        float proj = x * ax + z * az;
                        if (proj < 38f) continue;
                        float perp = MathF.Abs(-x * az + z * ax - MathF.Sin(proj * 0.032f + riverPhase) * waveAmp);
                        if (perp < minD) minD = perp;
                    }
                    return minD;
                };
                for (int i = 0; i < 3; i++)
                {
                    t.GoldSpots.Add(new Vec2(MathF.Cos(armAngles[i]) * 56f, MathF.Sin(armAngles[i]) * 56f));
                    t.GoldSpots.Add(new Vec2(MathF.Cos(armAngles[i] + 0.24f) * 114f, MathF.Sin(armAngles[i] + 0.24f) * 114f));
                    t.StoneSpots.Add(new Vec2(MathF.Cos(baseAngles[i]) * 78f, MathF.Sin(baseAngles[i]) * 78f));
                    t.BerrySpots.Add(new Vec2(MathF.Cos(armAngles[i]) * 110f, MathF.Sin(armAngles[i]) * 110f));
                }
                t.ShrineAnchor = new Vec2(MathF.Cos(rotOff + 2.35f) * 36f, MathF.Sin(rotOff + 2.35f) * 36f);
                return t;
            }

            if (playerCount == 4)
            {
                int rotQ = rng.NextInt(4);
                float riverAmp = 5.0f + rng.NextFloat() * 4.0f;
                float bJit = (rng.NextFloat() - 0.5f) * 12f;
                Vec2 R4(float x, float z) => RotQuarter(new Vec2(x, z), rotQ);

                t.MapTitle = "Крест Сэнгоку (4 игрока · 4 Стороны)";
                t.Bases.Add((0, R4(-142f + bJit, 142f - bJit)));
                t.Bases.Add((1, R4(142f - bJit, -142f + bJit)));
                t.Bases.Add((2, R4(-142f + bJit, -142f + bJit)));
                t.Bases.Add((3, R4(142f - bJit, 142f - bJit)));
                t.Fords.Add(new FordInfo { X = -82f, Z = 0f, Angle = 0f });
                t.Fords.Add(new FordInfo { X = 82f, Z = 0f, Angle = 0f });
                t.Fords.Add(new FordInfo { X = 0f, Z = -82f, Angle = MathF.PI * 0.5f });
                t.Fords.Add(new FordInfo { X = 0f, Z = 82f, Angle = MathF.PI * 0.5f });
                t.Roads.Add(new[] { t.Bases[0].pos, R4(-82f, 0f), t.Bases[2].pos });
                t.Roads.Add(new[] { t.Bases[2].pos, R4(0f, -82f), t.Bases[1].pos });
                t.Roads.Add(new[] { t.Bases[1].pos, R4(82f, 0f), t.Bases[3].pos });
                t.Roads.Add(new[] { t.Bases[3].pos, R4(0f, 82f), t.Bases[0].pos });
                t.Roads.Add(new[] { t.Bases[0].pos, new Vec2(0f, 0f), t.Bases[1].pos });
                t.Roads.Add(new[] { t.Bases[2].pos, new Vec2(0f, 0f), t.Bases[3].pos });
                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = R4(-21f, 162f),
                    BanditCamp = R4(21f, -162f),
                    EdoiaCity = R4(-162f, -21f),
                    ShumonVillage = R4(162f, 21f),
                };
                t.RiverDist = (x, z) =>
                {
                    if (MathF.Sqrt(x * x + z * z) < 40f) return 100f;
                    float mx = MathF.Sin(x * 0.028f + riverPhase) * riverAmp;
                    float mz = MathF.Sin(z * 0.028f - riverPhase) * riverAmp;
                    float dH = MathF.Abs(x) > 38f && MathF.Abs(x) < 135f ? MathF.Abs(z - mx) : 999f;
                    float dV = MathF.Abs(z) > 38f && MathF.Abs(z) < 135f ? MathF.Abs(x - mz) : 999f;
                    return MathF.Min(dH, dV);
                };
                t.GoldSpots.AddRange(new[]
                {
                    R4(-22f, -22f), R4(22f, 22f), R4(-22f, 22f), R4(22f, -22f),
                    R4(-84f, -28f), R4(84f, 28f), R4(-28f, 84f), R4(28f, -84f),
                });
                t.StoneSpots.AddRange(new[] { R4(-62f, 62f), R4(62f, -62f), R4(-62f, -62f), R4(62f, 62f) });
                t.BerrySpots.AddRange(new[] { R4(-90f, 44f), R4(90f, -44f) });
                t.ShrineAnchor = new Vec2(0f, 0f);
                return t;
            }

            if (playerCount == 5)
            {
                // 5 Players Pentagon with randomized rotation & river wave (1.5x scale)
                const float R5 = 160f;
                float rot5 = rng.NextFloat() * MathF.PI * 2f;
                float riverR5 = 92f + rng.NextFloat() * 9f;
                float wave5 = 3.2f + rng.NextFloat() * 3.2f;
                t.MapTitle = "Великое Кольцо Сёгуната (5 игроков)";
                for (int i = 0; i < 5; i++)
                {
                    float ang = rot5 + (i * MathF.PI * 2f) / 5f;
                    var pos = new Vec2(MathF.Cos(ang) * R5, MathF.Sin(ang) * R5);
                    t.Bases.Add((i, pos));
                    float fx = MathF.Cos(ang) * riverR5;
                    float fz = MathF.Sin(ang) * riverR5;
                    t.Fords.Add(new FordInfo { X = fx, Z = fz, Angle = MathF.Atan2(-MathF.Cos(ang), -MathF.Sin(ang)) });
                    t.Roads.Add(new[] { pos, new Vec2(fx, fz), new Vec2(0f, 0f) });
                }
                for (int i = 0; i < 5; i++)
                    t.Roads.Add(new[] { t.Bases[i].pos, t.Bases[(i + 1) % 5].pos });

                t.QuestZones = new QuestZones
                {
                    SamuraiHouse = new Vec2(MathF.Cos(rot5 + 0.6f) * 48f, MathF.Sin(rot5 + 0.6f) * 48f),
                    BanditCamp = new Vec2(MathF.Cos(rot5 + 2.2f) * 48f, MathF.Sin(rot5 + 2.2f) * 48f),
                    EdoiaCity = new Vec2(MathF.Cos(rot5 + 3.8f) * 48f, MathF.Sin(rot5 + 3.8f) * 48f),
                    ShumonVillage = new Vec2(MathF.Cos(rot5 + 5.2f) * 48f, MathF.Sin(rot5 + 5.2f) * 48f),
                };
                t.RiverDist = (x, z) =>
                {
                    float r = MathF.Sqrt(x * x + z * z);
                    float wave = MathF.Sin(MathF.Atan2(z, x) * 5.0f + riverPhase) * wave5;
                    return MathF.Abs(r - (riverR5 + wave));
                };
                for (int i = 0; i < 5; i++)
                {
                    float a = rot5 + ((i + 0.5f) * MathF.PI * 2f) / 5f;
                    t.GoldSpots.Add(new Vec2(MathF.Cos(a) * 130f, MathF.Sin(a) * 130f));
                    t.GoldSpots.Add(new Vec2(MathF.Cos(a + 0.18f) * 66f, MathF.Sin(a + 0.18f) * 66f));
                    t.StoneSpots.Add(new Vec2(MathF.Cos(a) * 62f, MathF.Sin(a) * 62f));
                }
                t.BerrySpots.AddRange(new[]
                {
                    new Vec2(MathF.Cos(rot5 + 1.57f) * 68f, MathF.Sin(rot5 + 1.57f) * 68f),
                    new Vec2(MathF.Cos(rot5 - 1.57f) * 68f, MathF.Sin(rot5 - 1.57f) * 68f),
                });
                t.ShrineAnchor = new Vec2(0f, 0f);
                return t;
            }

            // 6 Players Hexagon (3v3 / 2v2v2 / 6-way) with radial fords
            const float R6 = 166f;
            float rot6 = rng.NextFloat() * MathF.PI * 2f;
            float riverR6 = 95f + rng.NextFloat() * 8f;
            float wave6 = 3.0f + rng.NextFloat() * 3.0f;
            t.MapTitle = "Гексагон Сэнгоку (6 кланов)";
            for (int i = 0; i < 6; i++)
            {
                float ang = rot6 + (i * MathF.PI * 2f) / 6f;
                var pos = new Vec2(MathF.Cos(ang) * R6, MathF.Sin(ang) * R6);
                t.Bases.Add((i, pos));
                float fx = MathF.Cos(ang) * riverR6;
                float fz = MathF.Sin(ang) * riverR6;
                t.Fords.Add(new FordInfo { X = fx, Z = fz, Angle = MathF.Atan2(-MathF.Cos(ang), -MathF.Sin(ang)) });
                t.Roads.Add(new[] { pos, new Vec2(fx, fz), new Vec2(0f, 0f) });
            }
            for (int i = 0; i < 6; i++)
                t.Roads.Add(new[] { t.Bases[i].pos, t.Bases[(i + 1) % 6].pos });

            t.QuestZones = new QuestZones
            {
                SamuraiHouse = new Vec2(MathF.Cos(rot6 + 0.55f) * 46f, MathF.Sin(rot6 + 0.55f) * 46f),
                BanditCamp = new Vec2(MathF.Cos(rot6 + 2.15f) * 46f, MathF.Sin(rot6 + 2.15f) * 46f),
                EdoiaCity = new Vec2(MathF.Cos(rot6 + 3.70f) * 46f, MathF.Sin(rot6 + 3.70f) * 46f),
                ShumonVillage = new Vec2(MathF.Cos(rot6 + 5.25f) * 46f, MathF.Sin(rot6 + 5.25f) * 46f),
            };
            t.RiverDist = (x, z) =>
            {
                float r = MathF.Sqrt(x * x + z * z);
                float wave = MathF.Sin(MathF.Atan2(z, x) * 6.0f + riverPhase) * wave6;
                return MathF.Abs(r - (riverR6 + wave));
            };
            for (int i = 0; i < 6; i++)
            {
                float a = rot6 + ((i + 0.5f) * MathF.PI * 2f) / 6f;
                t.GoldSpots.Add(new Vec2(MathF.Cos(a) * 134f, MathF.Sin(a) * 134f));
                t.GoldSpots.Add(new Vec2(MathF.Cos(a + 0.16f) * 66f, MathF.Sin(a + 0.16f) * 66f));
                t.StoneSpots.Add(new Vec2(MathF.Cos(a) * 62f, MathF.Sin(a) * 62f));
            }
            t.BerrySpots.AddRange(new[]
            {
                new Vec2(MathF.Cos(rot6 + 1.57f) * 66f, MathF.Sin(rot6 + 1.57f) * 66f),
                new Vec2(MathF.Cos(rot6 - 1.57f) * 66f, MathF.Sin(rot6 - 1.57f) * 66f),
            });
            t.ShrineAnchor = new Vec2(0f, 0f);
            return t;
        }

        private static float GetSpeciesMinSpacing(NatureKind kind) => kind switch
        {
            NatureKind.TreeSakura => 4.15f,
            NatureKind.TreeBamboo => 2.85f,
            NatureKind.TreeMaple => 4.25f,
            NatureKind.TreePine => 4.25f,
            _ => 4.2f,
        };

        private static float PickSpeciesScale(ref Mulberry32 rng, NatureKind kind) => kind switch
        {
            NatureKind.TreeSakura => 0.86f + rng.NextFloat() * 0.38f,
            NatureKind.TreeBamboo => 0.88f + rng.NextFloat() * 0.34f,
            NatureKind.TreeMaple => 0.88f + rng.NextFloat() * 0.38f,
            NatureKind.TreePine => 0.90f + rng.NextFloat() * 0.38f,
            _ => 0.90f + rng.NextFloat() * 0.30f,
        };

        public static MapData Generate(int seed, int playerCount = 2, int[]? teamAlliances = null)
        {
            playerCount = Math.Clamp(playerCount, 2, TeamConstants.MaxPlayableTeams);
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

            float riverPhase = (rng.NextFloat() - 0.5f) * MathF.PI * 2f;
            var topo = BuildTopology(playerCount, riverPhase, ref rng);

            // Team-flank grouping: if alliances pair teammates together, place allies side-by-side!
            bool hasSharedAlliance = false;
            if (teamAlliances != null && teamAlliances.Length >= playerCount)
            {
                var seenAlliances = new HashSet<int>();
                for (int i = 0; i < playerCount; i++)
                {
                    int aid = teamAlliances[i] > 0 ? teamAlliances[i] : (i + 1);
                    if (!seenAlliances.Add(aid)) { hasSharedAlliance = true; break; }
                }
            }
            if (hasSharedAlliance && topo.Bases.Count == playerCount)
            {
                var circularAnchors = new List<Vec2>(playerCount);
                if (playerCount == 4)
                {
                    // Legacy 4p adds [0:SW, 1:NE, 2:NW, 3:SE] -> circular perimeter order is 0, 2, 1, 3
                    circularAnchors.Add(topo.Bases[0].pos);
                    circularAnchors.Add(topo.Bases[2].pos);
                    circularAnchors.Add(topo.Bases[1].pos);
                    circularAnchors.Add(topo.Bases[3].pos);
                }
                else
                {
                    for (int i = 0; i < playerCount; i++) circularAnchors.Add(topo.Bases[i].pos);
                }
                var slots = new List<(int team, int alliance)>(playerCount);
                for (int i = 0; i < playerCount; i++)
                {
                    int aid = (teamAlliances != null && i < teamAlliances.Length && teamAlliances[i] > 0)
                        ? teamAlliances[i] : (i + 1);
                    slots.Add((i, aid));
                }
                slots.Sort((a, b) => a.alliance != b.alliance ? a.alliance.CompareTo(b.alliance) : a.team.CompareTo(b.team));
                topo.Bases.Clear();
                for (int i = 0; i < playerCount; i++)
                    topo.Bases.Add((slots[i].team, circularAnchors[i]));
                topo.MapTitle = $"{topo.MapTitle} · Командная битва";
            }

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
            if (teamAlliances != null && teamAlliances.Length >= playerCount)
            {
                int a0 = teamAlliances[0] > 0 ? teamAlliances[0] : 1;
                for (int t = 1; t < playerCount; t++)
                {
                    int at = teamAlliances[t] > 0 ? teamAlliances[t] : (t + 1);
                    if (at != a0) { map.AiBase = map.PlayerBases[t]; break; }
                }
            }

            var flatAnchors = new List<(Vec2 pos, float inner, float outer, float targetH)>(16);
            foreach (var b in topo.Bases)
                flatAnchors.Add((b.pos, 16f, 29f, 1.8f));
            flatAnchors.Add((topo.QuestZones.SamuraiHouse, 9f, 17f, 1.75f));
            flatAnchors.Add((topo.QuestZones.BanditCamp, 10f, 18f, 1.75f));
            flatAnchors.Add((topo.QuestZones.EdoiaCity, 14f, 24f, 1.85f));
            flatAnchors.Add((topo.QuestZones.ShumonVillage, 14f, 24f, 1.75f));
            flatAnchors.Add((topo.ShrineAnchor, 10.5f, 18f, 1.7f));
            flatAnchors.Add((new Vec2(0f, 0f), 10.5f, 18f, 1.68f));

            var fordAxes = new (float rx, float rz)[topo.Fords.Count];
            for (int i = 0; i < topo.Fords.Count; i++)
                fordAxes[i] = (MathF.Sin(topo.Fords[i].Angle), MathF.Cos(topo.Fords[i].Angle));

            // 1. Heightfield pass
            for (int cz = 0; cz < gs; cz++)
            {
                for (int cx = 0; cx < gs; cx++)
                {
                    float x = -half + (cx + 0.5f) * cellSize;
                    float z = -half + (cz + 0.5f) * cellSize;

                    float n1 = noiseCoarse.Sample((x + half) * 0.024f, (z + half) * 0.024f) * 2.0f - 1.0f;
                    float n2 = noiseMed.Sample((x + half) * 0.056f, (z + half) * 0.056f) * 2.0f - 1.0f;
                    float n3 = noiseFine.Sample((x + half) * 0.14f, (z + half) * 0.14f) * 2.0f - 1.0f;
                    float h = 1.65f + n1 * 1.1f + n2 * 0.42f + n3 * 0.14f;

                    float edgeDist = MathF.Max(MathF.Abs(x), MathF.Abs(z));
                    h += Smoothstep(half - 34f, half - 3f, edgeDist) * 4.8f;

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
                    if (riverT > 0.001f)
                    {
                        float bedDepth = -1.65f + n3 * 0.12f;
                        h = Lerp(h, bedDepth, riverT);
                    }

                    // Keep a deep blue river channel flowing unbroken UNDER every drum bridge (|alongRoad| < 4.5m),
                    // while shaping firm dry Ishigaki abutment approaches at both bridge ends (|alongRoad| in 5.8..9.8m)!
                    for (int fi = 0; fi < topo.Fords.Count; fi++)
                    {
                        var f = topo.Fords[fi];
                        var ax = fordAxes[fi];
                        float dx = x - f.X;
                        float dz = z - f.Z;
                        float alongRoad = MathF.Abs(dx * ax.rx + dz * ax.rz);
                        float alongRiver = MathF.Abs(-dx * ax.rz + dz * ax.rx);
                        if (alongRoad < 5.0f && alongRiver < 6.4f)
                        {
                            float waterMask = (1f - Smoothstep(3.4f, 5.0f, alongRoad)) * (1f - Smoothstep(4.2f, 6.4f, alongRiver));
                            float channelBed = -1.48f + n3 * 0.08f;
                            h = Lerp(h, MathF.Min(h, channelBed), waterMask);
                        }
                        else if (alongRoad >= 5.2f && alongRoad < 11.0f && alongRiver < 5.6f)
                        {
                            float abutMask = Smoothstep(5.2f, 6.5f, alongRoad) * (1f - Smoothstep(8.4f, 11.0f, alongRoad)) * (1f - Smoothstep(3.2f, 5.6f, alongRiver));
                            float approachH = 0.56f + n3 * 0.04f;
                            h = Lerp(h, MathF.Max(h, approachH), abutMask * 0.85f);
                        }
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

            // Compute exact bridge deck baselines & slopes from the final smoothed riverbanks
            // so 3D prop_drum_bridge geometry and C# SampleHeight() match to the millimeter!
            for (int fi = 0; fi < map.Fords.Count; fi++)
            {
                var f = map.Fords[fi];
                float sx = MathF.Sin(f.Angle);
                float czv = MathF.Cos(f.Angle);
                float bankA = map.SampleRawTerrainHeight(f.X - sx * 7.1f, f.Z - czv * 7.1f);
                float bankB = map.SampleRawTerrainHeight(f.X + sx * 7.1f, f.Z + czv * 7.1f);
                f.DeckBaseY = MathF.Max(MathF.Max(bankA, bankB) - 0.08f, 0.36f);
                f.SlopeZ = Math.Clamp((bankB - bankA) / 14.2f, -0.075f, 0.075f);
                f.HalfLen = 7.60f;
                f.HalfWidth = 2.35f;
                map.Fords[fi] = f;
            }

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
                    bool isBridgeDeck = map.IsOnBridge(x, z, 0.70f);
                    bool walkable = inBounds && (isBridgeDeck || (h >= -0.22f && normal.Y >= 0.72f));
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
                for (int ei = 0; ei < map.NeutralEnterprises.Count; ei++)
                {
                    var ent = map.NeutralEnterprises[ei];
                    if (Dist2D(x, z, ent.Center.X, ent.Center.Z) < 10.5f) return true;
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

                // Twin starting gold mines per base (1100g + 950g)
                if (TryFindValidSpotNear(bp.X - rightX * 15.5f + fwdX * 5f, bp.Z - rightZ * 15.5f + fwdZ * 5f, out var gPos, 0.3f, 6f))
                {
                    map.InitialResources.Add(new InitialResourceSpawn
                    {
                        Kind = NatureKind.GoldMine, X = gPos.X, Z = gPos.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.05f, Amount = 1100f
                    });

                    // Place companion 950g mine cleanly nearby (~4.8-6.5m away from first mine)
                    bool placedTwin = false;
                    float[] twinAngles = { 0.85f, -0.85f, 1.65f, -1.65f, 2.35f, -2.35f, 0.0f, MathF.PI };
                    for (int ta = 0; ta < twinAngles.Length && !placedTwin; ta++)
                    {
                        float ang = toCenterAngle + twinAngles[ta];
                        float gx2 = gPos.X + MathF.Cos(ang) * 5.2f;
                        float gz2 = gPos.Z + MathF.Sin(ang) * 5.2f;
                        if (IsTerrainValidForSpawn(gx2, gz2, 0.28f, 0.82f) &&
                            Dist2D(gx2, gz2, bp.X, bp.Z) >= 11.5f &&
                            !IsOnRoadOrFord(gx2, gz2, 3.6f) &&
                            !IsNearExisting(gx2, gz2, 4.0f))
                        {
                            map.InitialResources.Add(new InitialResourceSpawn
                            {
                                Kind = NatureKind.GoldMine, X = gx2, Z = gz2, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 0.98f, Amount = 950f
                            });
                            placedTwin = true;
                        }
                    }
                    if (!placedTwin && TryFindValidSpotNear(bp.X - rightX * 19.5f - fwdX * 2f, bp.Z - rightZ * 19.5f - fwdZ * 2f, out var gPos2, 0.28f, 7f) &&
                        !IsNearExisting(gPos2.X, gPos2.Z, 3.8f))
                    {
                        map.InitialResources.Add(new InitialResourceSpawn
                        {
                            Kind = NatureKind.GoldMine, X = gPos2.X, Z = gPos2.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 0.98f, Amount = 950f
                        });
                    }
                }

                // Guarantee starting Stone Mine cleanly within 12..22m of EVERY player's Town Center!
                bool placedStone = false;
                (float f, float r)[] stoneCandidates =
                {
                    (-5.0f,  15.5f),
                    (-5.0f, -15.5f),
                    ( 6.0f,  16.0f),
                    (-13.0f, 11.0f),
                    (-13.0f,-11.0f),
                    ( 11.0f,-14.0f),
                };
                for (int si = 0; si < stoneCandidates.Length && !placedStone; si++)
                {
                    float scx = bp.X + fwdX * stoneCandidates[si].f + rightX * stoneCandidates[si].r;
                    float scz = bp.Z + fwdZ * stoneCandidates[si].f + rightZ * stoneCandidates[si].r;
                    if (!TryFindValidSpotNear(scx, scz, out var sPos, 0.24f, 7.0f)) continue;
                    if (Dist2D(sPos.X, sPos.Z, bp.X, bp.Z) < 10.5f || Dist2D(sPos.X, sPos.Z, bp.X, bp.Z) > 23.5f) continue;
                    if (IsOnRoadOrFord(sPos.X, sPos.Z, 2.8f) || IsNearExisting(sPos.X, sPos.Z, 3.6f)) continue;
                    map.InitialResources.Add(new InitialResourceSpawn
                    {
                        Kind = NatureKind.StoneMine, X = sPos.X, Z = sPos.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.0f, Amount = 650f
                    });
                    placedStone = true;
                }

                // Guarantee a starting cluster of 4 Berry Bushes right next to EVERY player's Town Center (11..21m)
                // positioned cleanly clear of the front entrance Torii (fwd*13.5)!
                bool placedBerries = false;
                (float f, float r)[] berryCandidates =
                {
                    ( 2.5f,  13.5f),
                    ( 2.5f, -13.5f),
                    (-6.5f,  13.0f),
                    (-6.5f, -13.0f),
                    ( 8.5f,  14.5f),
                    ( 8.5f, -14.5f),
                    (-11.5f,  8.5f),
                    (-11.5f, -8.5f),
                };
                for (int bi = 0; bi < berryCandidates.Length && !placedBerries; bi++)
                {
                    float cx = bp.X + fwdX * berryCandidates[bi].f + rightX * berryCandidates[bi].r;
                    float cz = bp.Z + fwdZ * berryCandidates[bi].f + rightZ * berryCandidates[bi].r;
                    if (!TryFindValidSpotNear(cx, cz, out var berryC, 0.22f, 7.0f)) continue;
                    if (Dist2D(berryC.X, berryC.Z, bp.X, bp.Z) < 9.5f || Dist2D(berryC.X, berryC.Z, bp.X, bp.Z) > 22.5f) continue;
                    if (IsOnRoadOrFord(berryC.X, berryC.Z, 2.8f) || IsNearExisting(berryC.X, berryC.Z, 3.2f)) continue;

                    int spawnedCount = 0;
                    foreach (var off in berryOffsets)
                    {
                        float bx = berryC.X + off.x;
                        float bz = berryC.Z + off.z;
                        if (IsTerrainValidForSpawn(bx, bz, 0.18f) && !IsNearExisting(bx, bz, 1.4f))
                        {
                            map.InitialResources.Add(new InitialResourceSpawn
                            {
                                Kind = NatureKind.BerryBush, X = bx, Z = bz, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 0.92f + rng.NextFloat() * 0.22f, Amount = 140f
                            });
                            spawnedCount++;
                        }
                    }
                    if (spawnedCount >= 2) placedBerries = true;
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
                    Radius = 16.5f, Count = 23, Species = NatureKind.TreeSakura
                });
                groveCenters.Add(new GroveSpec
                {
                    X = bp.X - fwdX * 16f + rightX * 15f, Z = bp.Z - fwdZ * 16f + rightZ * 15f,
                    Radius = 17.5f, Count = 24, Species = NatureKind.TreePine
                });
                groveCenters.Add(new GroveSpec
                {
                    X = bp.X - fwdX * 26f + rightX * 1f, Z = bp.Z - fwdZ * 26f + rightZ * 1f,
                    Radius = 17.0f, Count = 23, Species = (team % 2 == 0) ? NatureKind.TreeBamboo : NatureKind.TreeMaple
                });

                bool IsDryToriiSpot(float tx, float tz)
                {
                    if (!IsTerrainValidForSpawn(tx, tz, 0.32f, 0.84f) || map.IsWater(tx, tz) || map.IsOnBridge(tx, tz, 1.5f) ||
                        map.SampleRawTerrainHeight(tx, tz) < map.WaterY + 0.18f) return false;
                    for (int s = 0; s < 8; s++)
                    {
                        float a = (s / 8f) * MathF.PI * 2f;
                        float cx3 = tx + MathF.Cos(a) * 3.5f, cz3 = tz + MathF.Sin(a) * 3.5f;
                        float cx6 = tx + MathF.Cos(a) * 6.0f, cz6 = tz + MathF.Sin(a) * 6.0f;
                        if (map.IsWater(cx3, cz3) || map.IsOnBridge(cx3, cz3, 1.0f) || map.SampleRawTerrainHeight(cx3, cz3) < map.WaterY + 0.18f) return false;
                        if (map.IsWater(cx6, cz6) || map.IsOnBridge(cx6, cz6, 1.0f) || map.SampleRawTerrainHeight(cx6, cz6) < map.WaterY + 0.18f) return false;
                    }
                    return true;
                }

                Vec2 chosenTorii = default;
                bool foundTorii = false;
                if (TryFindValidSpotNear(bp.X + fwdX * 13.5f, bp.Z + fwdZ * 13.5f, out var tPos, 0.32f, 4f) &&
                    IsDryToriiSpot(tPos.X, tPos.Z))
                {
                    chosenTorii = tPos;
                    foundTorii = true;
                }
                else
                {
                    float[] dists = { 13.5f, 11.5f, 15.5f, 17.5f };
                    float[] angOffsets = { 0f, 0.28f, -0.28f, 0.55f, -0.55f };
                    for (int di = 0; di < dists.Length && !foundTorii; di++)
                    {
                        for (int ai = 0; ai < angOffsets.Length && !foundTorii; ai++)
                        {
                            float ca = toCenterAngle + angOffsets[ai];
                            float candX = bp.X + MathF.Sin(ca) * dists[di];
                            float candZ = bp.Z + MathF.Cos(ca) * dists[di];
                            if (IsDryToriiSpot(candX, candZ))
                            {
                                chosenTorii = new Vec2(candX, candZ);
                                foundTorii = true;
                            }
                        }
                    }
                }
                if (foundTorii)
                    map.ToriiSpots.Add(new ToriiSpot { X = chosenTorii.X, Z = chosenTorii.Z, Angle = toCenterAngle });
            }

            // 4. Contested Neutral Gold (1200g rich clusters), Stone & Berry Patches
            foreach (var g in topo.GoldSpots)
            {
                if (TryFindValidSpotNear(g.X, g.Z, out var spot, 0.3f, 8f) && !IsNearExisting(spot.X, spot.Z, 4.5f))
                {
                    map.InitialResources.Add(new InitialResourceSpawn { Kind = NatureKind.GoldMine, X = spot.X, Z = spot.Z, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.08f, Amount = 1200f });
                    // Try spawning a rich second vein (~4.6m offset) for abundant mid-late game economy
                    float pairAng = rng.NextFloat() * MathF.PI * 2f;
                    for (int k = 0; k < 6; k++)
                    {
                        float a = pairAng + k * (MathF.PI / 3f);
                        float px = spot.X + MathF.Cos(a) * 4.6f;
                        float pz = spot.Z + MathF.Sin(a) * 4.6f;
                        if (IsTerrainValidForSpawn(px, pz, 0.28f, 0.82f) &&
                            topo.RiverDist(px, pz) >= 8.0f &&
                            !IsOnRoadOrFord(px, pz, 3.8f) &&
                            !IsTooCloseToSettlement(px, pz, 14f, 12f) &&
                            !IsNearExisting(px, pz, 4.0f))
                        {
                            map.InitialResources.Add(new InitialResourceSpawn { Kind = NatureKind.GoldMine, X = px, Z = pz, Rotation = rng.NextFloat() * MathF.PI * 2f, Scale = 1.04f, Amount = 1200f });
                            break;
                        }
                    }
                }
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

            // 4.5. Cozy Spaced Rural Peasant Hamlets (4 hamlets max, 1-2 houses spaced 9.5m apart, >= 52m from bases, >= 82m between hamlets!)
            const float MinPeasantCenterBaseDist = 52.0f;
            const float MinPeasantBldgBaseDist = 44.0f;
            const float MinEnterpriseCenterBaseDist = 52.0f;
            const float MinEnterpriseHelperBaseDist = 44.0f;

            Vec2[] centralValleyAnchorsA = { new(-58, 54), new(-66, 36), new(-36, 66), new(-52, -54), new(-64, -34), new(0, 70), new(-70, 0) };
            Vec2[] centralValleyAnchorsB = { new(58, -54), new(66, -36), new(36, -66), new(52, 54), new(64, 34), new(0, -70), new(70, 0) };
            Vec2[] ruralAnchors =
            {
                new(-92, -88), new(92, 88), new(-88, 92), new(88, -92),
                new(-164, 46), new(164, -46), new(-46, -164), new(46, 164),
                new(164, 46), new(-164, -46), new(46, -164), new(-46, 164),
                new(-96, -26), new(96, 26), new(-26, -96), new(26, 96),
                new(-96, 26), new(96, -26), new(26, -96), new(-26, 96),
                new(-166, -68), new(166, 68), new(68, 166), new(-68, -166),
                new(166, -68), new(-166, 68), new(-68, 166), new(68, -166),
                new(-126, 0), new(126, 0), new(0, -126), new(0, 126),
                new(-160, 0), new(160, 0), new(0, -160), new(0, 160),
            };
            Shuffle(centralValleyAnchorsA, ref rng);
            Shuffle(centralValleyAnchorsB, ref rng);
            Shuffle(ruralAnchors, ref rng);

            // Clean, uncluttered valley: 4 cozy Japanese hamlets total (1-2 buildings max each, well spaced!)
            (bool isHomestead, bool isCentral, string name, int farms, bool hasSecondHouse, int peasants)[] siteTemplates =
            {
                (true,  true,  "Хутор у Сакуровой Переправы", 2, true,  3),
                (true,  true,  "Усадьба Солнечного Брода",    2, true,  3),
                (true,  false, "Хутор Тихой Реки",            1, false, 2),
                (false, false, "Лесная хижина Сакуры",        1, false, 2),
            };

            bool IsFarEnoughFromAllBases(float x, float z, float minDist)
            {
                for (int bi = 0; bi < topo.Bases.Count; bi++)
                {
                    var bp = topo.Bases[bi].pos;
                    if (Dist2D(x, z, bp.X, bp.Z) < minDist) return false;
                }
                return true;
            }

            bool IsSpotClearForPeasantSite(float cx, float cz, float minSpacing, float checkRad, bool isCentral)
            {
                float edgePad = isCentral ? 26f : 32f;
                if (MathF.Abs(cx) > half - edgePad || MathF.Abs(cz) > half - edgePad) return false;
                float minRiver = isCentral ? 11.5f : 14.0f;
                if (topo.RiverDist(cx, cz) < minRiver) return false;
                if (!IsFarEnoughFromAllBases(cx, cz, MinPeasantCenterBaseDist)) return false;
                if (IsTooCloseToSettlement(cx, cz, MinPeasantCenterBaseDist, isCentral ? 22f : 26f)) return false;
                if (Dist2D(cx, cz, topo.ShrineAnchor.X, topo.ShrineAnchor.Z) < 18.0f) return false;
                for (int ti = 0; ti < map.ToriiSpots.Count; ti++)
                    if (Dist2D(cx, cz, map.ToriiSpots[ti].X, map.ToriiSpots[ti].Z) < 20.0f) return false;
                float centerRoadPad = isCentral ? 6.5f : 8.0f;
                if (IsOnRoadOrFord(cx, cz, centerRoadPad)) return false;
                if (IsNearExisting(cx, cz, isCentral ? 6.5f : 7.5f)) return false;
                for (int i = 0; i < map.PeasantSettlements.Count; i++)
                    if (Dist2D(cx, cz, map.PeasantSettlements[i].Center.X, map.PeasantSettlements[i].Center.Z) < minSpacing) return false;
                (float ox, float oz)[] probes = { (0, 0), (checkRad, 0), (-checkRad, 0), (0, checkRad), (0, -checkRad) };
                float probeMinH = isCentral ? 0.30f : 0.34f;
                float probeMinNy = isCentral ? 0.82f : 0.84f;
                float probeRiver = isCentral ? 9.5f : 10.5f;
                float probeRoad = isCentral ? 4.4f : 4.8f;
                foreach (var (ox, oz) in probes)
                {
                    float px = cx + ox, pz = cz + oz;
                    if (!IsFarEnoughFromAllBases(px, pz, MinPeasantBldgBaseDist)) return false;
                    if (!IsTerrainValidForSpawn(px, pz, probeMinH, probeMinNy)) return false;
                    if (topo.RiverDist(px, pz) < probeRiver) return false;
                    if (IsOnRoadOrFord(px, pz, probeRoad)) return false;
                    if (IsNearExisting(px, pz, 4.2f)) return false;
                }
                return true;
            }

            float[] spacings = { 86f, 68f, 52f, 36f };
            for (int si = 0; si < siteTemplates.Length; si++)
            {
                var tpl = siteTemplates[si];
                float checkRad = tpl.isHomestead ? 6.2f : 3.6f;
                bool foundCenter = false;
                Vec2 center = default;
                Vec2[] anchorPool = si == 0 ? centralValleyAnchorsA : si == 1 ? centralValleyAnchorsB : ruralAnchors;
                float maxSearchR = tpl.isCentral ? 28f : 26f;

                foreach (float spacing in spacings)
                {
                    for (int c = 0; c < anchorPool.Length && !foundCenter; c++)
                    {
                        var b = tpl.isCentral ? anchorPool[c] : anchorPool[(si * 5 + c) % anchorPool.Length];
                        for (float r = 0f; r <= maxSearchR && !foundCenter; r += 3.5f)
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
                // Fallback to general rural anchors if a central anchor was blocked on a 4/5-player map
                if (!foundCenter && tpl.isCentral)
                {
                    for (int c = 0; c < ruralAnchors.Length && !foundCenter; c++)
                    {
                        var b = ruralAnchors[(si * 7 + c) % ruralAnchors.Length];
                        for (float r = 0f; r <= 28f && !foundCenter; r += 3.5f)
                        {
                            int steps = r == 0f ? 1 : 8;
                            for (int s = 0; s < steps; s++)
                            {
                                float ang = (s / (float)steps) * MathF.PI * 2f + rng.NextFloat() * 0.4f;
                                float cx = b.X + MathF.Cos(ang) * r;
                                float cz = b.Z + MathF.Sin(ang) * r;
                                if (IsSpotClearForPeasantSite(cx, cz, 48f, checkRad, true))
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
                    if (!IsFarEnoughFromAllBases(bx, bz, MinPeasantBldgBaseDist)) return false;
                    if (!IsTerrainValidForSpawn(bx, bz, 0.28f, minNy)) return false;
                    if (topo.RiverDist(bx, bz) < 8.5f || IsOnRoadOrFord(bx, bz, 4.0f)) return false;
                    float bRad = GameData.GetBuilding(bKind).FootprintRadius;
                    for (int eb = 0; eb < ps.Buildings.Count; eb++)
                    {
                        var existing = ps.Buildings[eb];
                        float eRad = GameData.GetBuilding(existing.Kind).FootprintRadius;
                        if (Dist2D(bx, bz, existing.X, existing.Z) < eRad + bRad + 1.5f)
                            return false;
                    }
                    return true;
                }

                if (tpl.farms >= 2)
                {
                    float fx1 = center.X + fX * 7.8f - rX * 3.4f, fz1 = center.Z + fZ * 7.8f - rZ * 3.4f;
                    if (IsHamletBuildingClear(fx1, fz1, BuildingKind.Farm, 0.80f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Farm, X = fx1, Z = fz1, Rotation = rot });
                    float fx2 = center.X + fX * 7.8f + rX * 3.4f, fz2 = center.Z + fZ * 7.8f + rZ * 3.4f;
                    if (IsHamletBuildingClear(fx2, fz2, BuildingKind.Farm, 0.80f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Farm, X = fx2, Z = fz2, Rotation = rot });
                }
                else if (tpl.farms == 1)
                {
                    float fx1 = center.X + fX * 7.6f + rX * 0.6f, fz1 = center.Z + fZ * 7.6f + rZ * 0.6f;
                    if (IsHamletBuildingClear(fx1, fz1, BuildingKind.Farm, 0.80f))
                        ps.Buildings.Add(new PeasantSettlementBuilding { Kind = BuildingKind.Farm, X = fx1, Z = fz1, Rotation = rot });
                }
                if (tpl.hasSecondHouse)
                {
                    // Second cozy building spaced ~9.8m away so village cottages never look crammed together
                    float mx = center.X - rX * 9.8f - fX * 1.2f, mz = center.Z - rZ * 9.8f - fZ * 1.2f;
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

            // 4.6. 3 Random Neutral Peaceful Enterprises per match (shuffled from the full 6-template pool!)
            (EnterpriseKind kind, BuildingKind bldg, string name, string desc, string task, int reqW, int reqF, int reqS, bool bandits)[] entTemplates =
            {
                (EnterpriseKind.Sawmill,  BuildingKind.LumberCamp, "Лесопилка Кедровой Рощи",
                 "Стая диких волков окружила лесопилку! Мирные плотники заперлись внутри домов и не выходят. Перебейте волков — откроются 2 рабочих места для крестьян (+35% дерева, запас 2000 ед.).",
                 "hunt", 0, 0, 0, false),
                (EnterpriseKind.Sawmill,  BuildingKind.LumberCamp, "Лесопилка Бамбукового Склона",
                 "Сильный тайфун повредил и растрескал наши постройки! Пришлите крестьян (ПКМ по повреждённым зданиям), чтобы починить лесопилку — откроются 2 рабочих места (+35% дерева, запас 2000 ед.)!",
                 "repair", 0, 0, 0, false),
                (EnterpriseKind.GoldMine, BuildingKind.MiningCamp, "Золотая шахта Ущелья",
                 "Разбойники захватили шахту и привязали мирных рудокопов верёвками к столбам! Разгромите бандитов и освободите пленников — откроются 2 рабочих места (+35% золота, запас 2000 ед.).",
                 "hunt", 0, 0, 0, true),
                (EnterpriseKind.GoldMine, BuildingKind.MiningCamp, "Золотой прииск Мирных Жителей",
                 "Буря и оползень разрушили опоры шахты и дома рудокопов! Отправьте крестьян починить потрескавшиеся здания (ПКМ) — откроются 2 рабочих места (+35% золота, запас 2000 ед.)!",
                 "repair", 0, 0, 0, false),
                (EnterpriseKind.Pasture,  BuildingKind.Mill,       "Пастбище Зелёной Долины",
                 "Свирепые волки терроризируют пастухов — жители спрятались по домам и боятся выйти! Уничтожьте волчью стаю — откроются 2 рабочих места (+35% риса, запас 2000 ед.).",
                 "hunt", 0, 0, 0, false),
                (EnterpriseKind.Pasture,  BuildingKind.Mill,       "Пастбище у Тихого Луга",
                 "Бандиты напали на тихую деревню и привязали крестьян к деревянным столбам! Перебейте разбойников и спасите пленных — откроются 2 рабочих места (+35% риса, запас 2000 ед.)!",
                 "hunt", 0, 0, 0, true),
            };
            Shuffle(entTemplates, ref rng);

            Vec2[] entAnchors =
            {
                new(-86, 114), new(86, -114), new(86, 114), new(-86, -114),
                new(-126, 28), new(126, -28), new(126, 28), new(-126, -28),
                new(-30, -124), new(30, 124), new(30, -124), new(-30, 124),
                new(-142, -36), new(142, 36), new(142, -36), new(-142, 36),
                new(-64, -110), new(64, 110), new(64, -110), new(-64, 110),
                new(-110, -70), new(110, 70), new(110, -70), new(-110, 70),
                new(-160, 12), new(160, -12), new(-12, 160), new(12, -160),
                new(-66, 18), new(66, -18), new(-18, -66), new(18, 66),
                new(-42, -42), new(42, 42), new(-42, 42), new(42, -42),
                new(-108, -24), new(108, 24), new(-24, -108), new(24, 108),
            };
            Shuffle(entAnchors, ref rng);

            bool IsSpotClearForEnterprise(float cx, float cz, float entSpacing, float hamletSpacing)
            {
                if (MathF.Abs(cx) > half - 28f || MathF.Abs(cz) > half - 28f) return false;
                if (!IsTerrainValidForSpawn(cx, cz, 0.30f, 0.83f)) return false;
                if (topo.RiverDist(cx, cz) < 11.5f) return false;
                if (IsOnRoadOrFord(cx, cz, 5.5f)) return false;
                if (IsNearExisting(cx, cz, 5.8f)) return false;
                if (!IsFarEnoughFromAllBases(cx, cz, MinEnterpriseCenterBaseDist)) return false;
                if (Dist2D(cx, cz, topo.QuestZones.SamuraiHouse.X, topo.QuestZones.SamuraiHouse.Z) < 22f) return false;
                if (Dist2D(cx, cz, topo.QuestZones.BanditCamp.X, topo.QuestZones.BanditCamp.Z) < 22f) return false;
                if (Dist2D(cx, cz, topo.QuestZones.EdoiaCity.X, topo.QuestZones.EdoiaCity.Z) < 24f) return false;
                if (Dist2D(cx, cz, topo.QuestZones.ShumonVillage.X, topo.QuestZones.ShumonVillage.Z) < 24f) return false;
                if (Dist2D(cx, cz, topo.ShrineAnchor.X, topo.ShrineAnchor.Z) < 18f) return false;
                for (int ti = 0; ti < map.ToriiSpots.Count; ti++)
                    if (Dist2D(cx, cz, map.ToriiSpots[ti].X, map.ToriiSpots[ti].Z) < 20f) return false;
                for (int pi = 0; pi < map.PeasantSettlements.Count; pi++)
                    if (Dist2D(cx, cz, map.PeasantSettlements[pi].Center.X, map.PeasantSettlements[pi].Center.Z) < hamletSpacing) return false;
                for (int ei = 0; ei < map.NeutralEnterprises.Count; ei++)
                    if (Dist2D(cx, cz, map.NeutralEnterprises[ei].Center.X, map.NeutralEnterprises[ei].Center.Z) < entSpacing) return false;
                (float ox, float oz)[] probes = { (4.8f, 0f), (-4.8f, 0f), (0f, 4.8f), (0f, -4.8f) };
                foreach (var (ox, oz) in probes)
                {
                    if (!IsFarEnoughFromAllBases(cx + ox, cz + oz, MinEnterpriseHelperBaseDist)) return false;
                    if (!IsTerrainValidForSpawn(cx + ox, cz + oz, 0.26f, 0.80f)) return false;
                    if (topo.RiverDist(cx + ox, cz + oz) < 9.0f) return false;
                }
                return true;
            }

            (float entSp, float hamSp)[] entSpacings = { (74f, 56f), (56f, 44f), (42f, 32f), (26f, 20f) };
            for (int ei = 0; ei < entTemplates.Length && map.NeutralEnterprises.Count < 3; ei++)
            {
                var tpl = entTemplates[ei];
                bool foundEnt = false;
                Vec2 entCenter = default;

                foreach (var (entSp, hamSp) in entSpacings)
                {
                    for (int a = 0; a < entAnchors.Length && !foundEnt; a++)
                    {
                        var anc = entAnchors[(ei * 7 + a) % entAnchors.Length];
                        for (float r = 0f; r <= 28f && !foundEnt; r += 3.5f)
                        {
                            int steps = r == 0f ? 1 : 10;
                            for (int s = 0; s < steps; s++)
                            {
                                float ang = (s / (float)steps) * MathF.PI * 2f + rng.NextFloat() * 0.45f;
                                float cx = anc.X + MathF.Cos(ang) * r;
                                float cz = anc.Z + MathF.Sin(ang) * r;
                                if (IsSpotClearForEnterprise(cx, cz, entSp, hamSp))
                                {
                                    entCenter = new Vec2(cx, cz);
                                    foundEnt = true;
                                    break;
                                }
                            }
                        }
                    }
                    if (foundEnt) break;
                }
                if (!foundEnt) continue;

                float rot = rng.NextFloat() * MathF.PI * 2f;
                var entSpawn = new EnterpriseSiteSpawn
                {
                    Id = map.NeutralEnterprises.Count + 1,
                    Kind = tpl.kind,
                    Name = tpl.name,
                    Description = tpl.desc,
                    Center = entCenter,
                    Rotation = rot,
                    MainBuildingKind = tpl.bldg,
                    TaskKind = tpl.task,
                    ReqWood = tpl.reqW,
                    ReqFood = tpl.reqF,
                    ReqStone = tpl.reqS,
                    ReqGold = 0,
                    ThreatsAreBandits = tpl.bandits,
                };

                // Helper House placed ~7.4m from main building (airy courtyard, strictly >= 44m from all player bases!)
                for (int hTry = 0; hTry < 12; hTry++)
                {
                    float hAng = rot + MathF.PI * 0.5f + hTry * (MathF.PI / 6f);
                    float hx = entCenter.X + MathF.Cos(hAng) * 7.4f;
                    float hz = entCenter.Z + MathF.Sin(hAng) * 7.4f;
                    if (IsFarEnoughFromAllBases(hx, hz, MinEnterpriseHelperBaseDist) &&
                        IsTerrainValidForSpawn(hx, hz, 0.28f, 0.80f) &&
                        topo.RiverDist(hx, hz) >= 8.5f &&
                        !IsOnRoadOrFord(hx, hz, 4.0f) &&
                        !IsNearExisting(hx, hz, 4.5f))
                    {
                        entSpawn.HelperHousePos = new Vec2(hx, hz);
                        entSpawn.HasHelperHouse = true;
                        break;
                    }
                }

                // For GoldMine enterprises: guarantee a dedicated visual Gold Vein right beside the mining camp (~6.4m in front for airy worker courtyard)
                if (tpl.kind == EnterpriseKind.GoldMine)
                {
                    for (int gTry = 0; gTry < 12; gTry++)
                    {
                        float gAng = rot + gTry * (MathF.PI / 6f);
                        float vx = entCenter.X + MathF.Cos(gAng) * 6.4f;
                        float vz = entCenter.Z + MathF.Sin(gAng) * 6.4f;
                        if (IsTerrainValidForSpawn(vx, vz, 0.26f, 0.80f) &&
                            topo.RiverDist(vx, vz) >= 8.0f &&
                            (!entSpawn.HasHelperHouse || Dist2D(vx, vz, entSpawn.HelperHousePos.X, entSpawn.HelperHousePos.Z) >= 4.4f) &&
                            !IsNearExisting(vx, vz, 3.6f))
                        {
                            map.InitialResources.Add(new InitialResourceSpawn
                            {
                                Kind = NatureKind.GoldMine,
                                X = vx,
                                Z = vz,
                                Rotation = gAng + MathF.PI,
                                Scale = 1.08f,
                                Amount = 650f,
                            });
                            entSpawn.HasWorkFace = true;
                            entSpawn.WorkFacePos = new Vec2(vx, vz);
                            break;
                        }
                    }
                }

                // 2 PeacefulPeasant workers around enterprise
                for (int p = 0; p < 2; p++)
                {
                    float pAng = rot + 0.5f + p * 2.1f;
                    float px = entCenter.X + MathF.Cos(pAng) * 4.2f;
                    float pz = entCenter.Z + MathF.Sin(pAng) * 4.2f;
                    if (TryFindValidSpotNear(px, pz, out var validP, 0.26f, 4.5f))
                        entSpawn.PeasantSpawns.Add(new PeasantSpawnPoint { X = validP.X, Z = validP.Z, Rotation = pAng + MathF.PI });
                    else
                        entSpawn.PeasantSpawns.Add(new PeasantSpawnPoint { X = entCenter.X + 3.8f, Z = entCenter.Z + p * 1.8f, Rotation = pAng });
                }

                // For Pasture enterprises: 3 neutral deer nearby
                if (tpl.kind == EnterpriseKind.Pasture)
                {
                    for (int d = 0; d < 3; d++)
                    {
                        float dAng = rot - 1.1f + d * 0.72f;
                        float dx = entCenter.X + MathF.Cos(dAng) * 5.6f;
                        float dz = entCenter.Z + MathF.Sin(dAng) * 5.6f;
                        if (TryFindValidSpotNear(dx, dz, out var validD, 0.24f, 4.5f))
                            entSpawn.DeerSpawns.Add(validD);
                    }
                }

                // For Hunt enterprises: place threat pack center 12.5-15.0m away, strictly >= 28m from ALL player bases!
                if (tpl.task == "hunt")
                {
                    bool IsThreatSpotClearOfOtherVillages(float tx, float tz)
                    {
                        if (Dist2D(tx, tz, topo.QuestZones.SamuraiHouse.X, topo.QuestZones.SamuraiHouse.Z) < 12f) return false;
                        if (Dist2D(tx, tz, topo.QuestZones.EdoiaCity.X, topo.QuestZones.EdoiaCity.Z) < 14f) return false;
                        for (int pi = 0; pi < map.PeasantSettlements.Count; pi++)
                            if (Dist2D(tx, tz, map.PeasantSettlements[pi].Center.X, map.PeasantSettlements[pi].Center.Z) < 12f) return false;
                        for (int oei = 0; oei < map.NeutralEnterprises.Count; oei++)
                            if (Dist2D(tx, tz, map.NeutralEnterprises[oei].Center.X, map.NeutralEnterprises[oei].Center.Z) < 12f) return false;
                        return true;
                    }

                    bool foundThreat = false;
                    float baseTAng = rng.NextFloat() * MathF.PI * 2f;
                    // Pass 0: prefer >= 34m from bases & clear of other villages; Pass 1: >= 28m from bases
                    for (int pass = 0; pass < 2 && !foundThreat; pass++)
                    {
                        float reqBaseDist = pass == 0 ? 34.0f : 28.0f;
                        for (int tTry = 0; tTry < 16 && !foundThreat; tTry++)
                        {
                            float tAng = baseTAng + tTry * (MathF.PI / 8f);
                            float tDist = 13.5f;
                            float tx = Math.Clamp(entCenter.X + MathF.Cos(tAng) * tDist, -half + 10f, half - 10f);
                            float tz = Math.Clamp(entCenter.Z + MathF.Sin(tAng) * tDist, -half + 10f, half - 10f);
                            if (IsFarEnoughFromAllBases(tx, tz, reqBaseDist) &&
                                (pass == 1 || IsThreatSpotClearOfOtherVillages(tx, tz)) &&
                                IsTerrainValidForSpawn(tx, tz, 0.28f, 0.80f) &&
                                topo.RiverDist(tx, tz) >= 8.0f)
                            {
                                entSpawn.ThreatCenter = new Vec2(tx, tz);
                                foundThreat = true;
                            }
                        }
                    }
                    if (!foundThreat)
                    {
                        // Aim strictly away from the nearest player base so fallback stays >= 28m from every base!
                        Vec2 nearestBase = topo.Bases[0].pos;
                        float bestBD = Dist2D(entCenter.X, entCenter.Z, nearestBase.X, nearestBase.Z);
                        for (int bi = 1; bi < topo.Bases.Count; bi++)
                        {
                            float bd = Dist2D(entCenter.X, entCenter.Z, topo.Bases[bi].pos.X, topo.Bases[bi].pos.Z);
                            if (bd < bestBD) { bestBD = bd; nearestBase = topo.Bases[bi].pos; }
                        }
                        float awayAng = MathF.Atan2(entCenter.Z - nearestBase.Z, entCenter.X - nearestBase.X);
                        entSpawn.ThreatCenter = new Vec2(
                            Math.Clamp(entCenter.X + MathF.Cos(awayAng) * 12.5f, -half + 10f, half - 10f),
                            Math.Clamp(entCenter.Z + MathF.Sin(awayAng) * 12.5f, -half + 10f, half - 10f));
                    }
                }
                else
                {
                    entSpawn.ThreatCenter = entCenter;
                }

                map.NeutralEnterprises.Add(entSpawn);
            }

            // 5. Lush Abundant Ecological Miyazaki Forest Groves (~1320 Trees across 450x450m, 125 Wood, Pure-Species Biome Regions!)
            var placedTrees = new List<(float x, float z, NatureKind kind)>(1536);
            const int treeHashDim = 48;
            const float treeHashCell = MapData.MapWorldSize / treeHashDim; // ~9.375m (>= 6.4m cross-species radius)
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

                // Keep clear of mines, berries, player buildings, rural hamlet buildings, and neutral enterprises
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
                for (int ei = 0; ei < map.NeutralEnterprises.Count; ei++)
                {
                    var ent = map.NeutralEnterprises[ei];
                    if (Dist2D(tx, tz, ent.Center.X, ent.Center.Z) < 5.8f) return false;
                    if (ent.HasHelperHouse && Dist2D(tx, tz, ent.HelperHousePos.X, ent.HelperHousePos.Z) < 5.2f) return false;
                }
                // Keep a clean >= 12.5m sanctuary clearing around every Torii / Sacred Site anchor and >= 9.0m around Fords!
                for (int ti = 0; ti < map.ToriiSpots.Count; ti++)
                {
                    var ts = map.ToriiSpots[ti];
                    if (Dist2D(tx, tz, ts.X, ts.Z) < 12.5f) return false;
                }
                for (int fi = 0; fi < topo.Fords.Count; fi++)
                {
                    if (Dist2D(tx, tz, topo.Fords[fi].X, topo.Fords[fi].Z) < 9.5f) return false;
                }

                // Strict Poisson-disk trunk spacing (same species) + wide ecological buffer between DIFFERENT species
                float sameMin = GetSpeciesMinSpacing(species);
                float sameMinSq = sameMin * sameMin;
                const float crossSpeciesMin = 6.4f;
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

            // 5a. Pure Hanami Sakura framing sunny Torii avenues (outside 12.5m sanctuary clearing!) & peasant hamlet borders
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
                        float tx = ts.X + sideX * (s * (13.2f + row * 3.8f)) + fwdX * ((row - 0.5f) * 4.5f);
                        float tz = ts.Z + sideZ * (s * (13.2f + row * 3.8f)) + fwdZ * ((row - 0.5f) * 4.5f);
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
                int count = ps.IsHomestead ? 5 : 7;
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
                        Radius = 16.5f,
                        Count = 36,
                        Species = NatureKind.TreeBamboo
                    });
                }
            }
            groveCenters.Add(new GroveSpec { X = -36, Z = -34, Radius = 20.0f, Count = 42, Species = NatureKind.TreeBamboo });
            groveCenters.Add(new GroveSpec { X = 36,  Z = 34,  Radius = 20.0f, Count = 42, Species = NatureKind.TreeBamboo });

            // 5c. Pure Sunny Sakura Meadows (Hanami — 4 outer groves scaled 1.5x)
            groveCenters.Add(new GroveSpec { X = -36, Z = 66,   Radius = 22.0f, Count = 34, Species = NatureKind.TreeSakura });
            groveCenters.Add(new GroveSpec { X = 36,  Z = -66,  Radius = 22.0f, Count = 34, Species = NatureKind.TreeSakura });
            groveCenters.Add(new GroveSpec { X = -88, Z = 128,  Radius = 24.0f, Count = 36, Species = NatureKind.TreeSakura });
            groveCenters.Add(new GroveSpec { X = 88,  Z = -128, Radius = 24.0f, Count = 36, Species = NatureKind.TreeSakura });

            // 5d. Pure Autumn Maple Slopes (Momiji — 6 scenic hillside groves scaled 1.5x)
            groveCenters.Add(new GroveSpec { X = -168, Z = 50,   Radius = 26.0f, Count = 38, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = 168,  Z = -50,  Radius = 26.0f, Count = 38, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = -54,  Z = -168, Radius = 26.0f, Count = 38, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = 54,   Z = 168,  Radius = 26.0f, Count = 38, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = -112, Z = -28,  Radius = 24.0f, Count = 34, Species = NatureKind.TreeMaple });
            groveCenters.Add(new GroveSpec { X = 112,  Z = 28,   Radius = 24.0f, Count = 34, Species = NatureKind.TreeMaple });

            // 5e. Pure Mountain Pine/Cedar Woods (Sugi/Matsu — 10 lush outer valley ridges & passes scaled 1.5x)
            groveCenters.Add(new GroveSpec { X = -176, Z = 176,  Radius = 30.0f, Count = 44, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 176,  Z = -176, Radius = 30.0f, Count = 44, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -176, Z = -176, Radius = 30.0f, Count = 44, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 176,  Z = 176,  Radius = 30.0f, Count = 44, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -182, Z = -64,  Radius = 28.0f, Count = 38, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 182,  Z = 64,   Radius = 28.0f, Count = 38, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -124, Z = -174, Radius = 28.0f, Count = 38, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 124,  Z = 174,  Radius = 28.0f, Count = 38, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = -186, Z = 114,  Radius = 26.0f, Count = 34, Species = NatureKind.TreePine });
            groveCenters.Add(new GroveSpec { X = 186,  Z = -114, Radius = 26.0f, Count = 34, Species = NatureKind.TreePine });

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

            // 5f. Ecological Biome Fill Pass (targets ~1320 lush trees across 450x450m valley, strictly zoned by elevation/river/rim!)
            int fallbackAttempts = 0;
            while (placedTrees.Count < 1320 && fallbackAttempts < 34000)
            {
                fallbackAttempts++;
                float tx = (rng.NextFloat() * 2f - 1f) * (half - 9.0f);
                float tz = (rng.NextFloat() * 2f - 1f) * (half - 9.0f);
                float h = map.SampleHeight(tx, tz);
                float rDist = topo.RiverDist(tx, tz);
                float rim = MathF.Max(MathF.Abs(tx), MathF.Abs(tz));

                NatureKind kind;
                if (h >= 2.40f || rim >= 154f)
                    kind = NatureKind.TreePine;
                else if (h >= 1.65f)
                    kind = NatureKind.TreeMaple;
                else if (rDist >= 9.0f && rDist <= 26.0f)
                    kind = NatureKind.TreeBamboo;
                else
                    kind = NatureKind.TreeSakura;

                if (!IsEcologicalTreeSpotClear(tx, tz, kind, 14.2f, 12.5f, 4.6f)) continue;
                AddEcologicalTree(tx, tz, kind);
            }

            // 5g. Post-generation clearing guard: keep Torii sanctuaries tree-free (<12.0m), Fords clear (<9.0m), and TC plaza clear (<9.0m)
            //     (Preserve starting Berry Bushes & Gold/Stone Mines unless directly on a Torii pillar <4.5m!)
            for (int ri = map.InitialResources.Count - 1; ri >= 0; ri--)
            {
                var res = map.InitialResources[ri];
                bool isTree = res.Kind == NatureKind.TreeSakura || res.Kind == NatureKind.TreeBamboo ||
                              res.Kind == NatureKind.TreeMaple || res.Kind == NatureKind.TreePine;
                bool removeRes = false;
                float toriiPad = isTree ? 12.0f : 4.5f;
                for (int ti = 0; ti < map.ToriiSpots.Count && !removeRes; ti++)
                    if (Dist2D(res.X, res.Z, map.ToriiSpots[ti].X, map.ToriiSpots[ti].Z) < toriiPad) removeRes = true;
                for (int fi = 0; fi < topo.Fords.Count && !removeRes; fi++)
                    if (Dist2D(res.X, res.Z, topo.Fords[fi].X, topo.Fords[fi].Z) < 9.0f) removeRes = true;
                for (int bi = 0; bi < topo.Bases.Count && !removeRes; bi++)
                    if (Dist2D(res.X, res.Z, topo.Bases[bi].pos.X, topo.Bases[bi].pos.Z) < 9.0f) removeRes = true;
                if (removeRes)
                    map.InitialResources.RemoveAt(ri);
            }

            // Fox groups + 4 Wild Fierce Wolf Packs + Sacred White Wolf Amaterasu (scaled for 450x450m)
            Vec2[] foxCenters = { new(-102f, -46f), new(102f, 46f), new(-48f, 108f), new(48f, -108f) };
            foreach (var fc in foxCenters)
            {
                if (!TryFindValidSpotNear(fc.X, fc.Z, out var center, 0.25f, 5f)) continue;
                for (int i = 0; i < 3; i++)
                {
                    float a = (i / 3f) * MathF.PI * 2f + 0.5f;
                    float fx = center.X + MathF.Cos(a) * 2.8f;
                    float fz = center.Z + MathF.Sin(a) * 2.8f;
                    if (IsTerrainValidForSpawn(fx, fz, 0.25f, 0.82f))
                        map.InitialAnimals.Add(new InitialAnimalSpawn { Kind = NatureKind.Fox, Team = -1, X = fx, Z = fz, Rotation = rng.NextFloat() * MathF.PI * 2f });
                }
            }

            bool IsFarFromNeutralVillages(float x, float z, float minVillageDist)
            {
                if (Dist2D(x, z, topo.QuestZones.SamuraiHouse.X, topo.QuestZones.SamuraiHouse.Z) < minVillageDist) return false;
                if (Dist2D(x, z, topo.QuestZones.EdoiaCity.X, topo.QuestZones.EdoiaCity.Z) < minVillageDist) return false;
                for (int pi = 0; pi < map.PeasantSettlements.Count; pi++)
                {
                    var ps = map.PeasantSettlements[pi];
                    if (Dist2D(x, z, ps.Center.X, ps.Center.Z) < minVillageDist) return false;
                }
                for (int ei = 0; ei < map.NeutralEnterprises.Count; ei++)
                {
                    var ent = map.NeutralEnterprises[ei];
                    if (Dist2D(x, z, ent.Center.X, ent.Center.Z) < minVillageDist) return false;
                    if (ent.HasHelperHouse && Dist2D(x, z, ent.HelperHousePos.X, ent.HelperHousePos.Z) < minVillageDist) return false;
                }
                return true;
            }

            // 4 Wild Fierce Wolf Packs (strictly >= 42m from EVERY player base and >= 22m from EVERY neutral village!)
            Vec2[] wolfPackCandidates =
            {
                new(-162f, -28f), new(162f, 28f), new(-24f, -162f), new(24f, 162f),
                new(-156f, 96f),  new(156f, -96f), new(-96f, -156f), new(96f, 156f),
                new(-156f, -96f), new(156f, 96f), new(-96f, 156f), new(96f, -156f),
                new(-174f, -138f), new(174f, 138f), new(-138f, 174f), new(138f, -174f),
                new(-64f, -66f),  new(64f, 66f),  new(-66f, 64f),  new(66f, -64f),
                new(0f, -132f),   new(0f, 132f),  new(-132f, 0f),  new(132f, 0f),
            };
            Shuffle(wolfPackCandidates, ref rng);
            int[] packSizes = { 3, 3, 2, 2 };
            int wolfPacksPlaced = 0;
            var placedWolfPacks = new List<Vec2>(4);
            for (int wc = 0; wc < wolfPackCandidates.Length && wolfPacksPlaced < 4; wc++)
            {
                var cand = wolfPackCandidates[wc];
                if (!TryFindValidSpotNear(cand.X, cand.Z, out var wCenter, 0.28f, 14f)) continue;
                if (!IsFarEnoughFromAllBases(wCenter.X, wCenter.Z, 42.0f)) continue;
                if (topo.RiverDist(wCenter.X, wCenter.Z) < 9.0f) continue;
                if (!IsFarFromNeutralVillages(wCenter.X, wCenter.Z, 22.0f)) continue;
                bool clear = true;
                for (int pp = 0; pp < placedWolfPacks.Count; pp++)
                    if (Dist2D(wCenter.X, wCenter.Z, placedWolfPacks[pp].X, placedWolfPacks[pp].Z) < 48f) { clear = false; break; }
                if (!clear) continue;

                int packCount = packSizes[wolfPacksPlaced];
                for (int k = 0; k < packCount; k++)
                {
                    float a = (k / (float)packCount) * MathF.PI * 2f + 0.4f;
                    float wx = wCenter.X + MathF.Cos(a) * 2.4f;
                    float wz = wCenter.Z + MathF.Sin(a) * 2.4f;
                    Vec2 chosenSpot = wCenter;
                    if (TryFindValidSpotNear(wx, wz, out var wSpot, 0.25f, 3.0f) &&
                        IsFarEnoughFromAllBases(wSpot.X, wSpot.Z, 36.0f) &&
                        IsFarFromNeutralVillages(wSpot.X, wSpot.Z, 18.0f))
                    {
                        chosenSpot = wSpot;
                    }
                    map.InitialAnimals.Add(new InitialAnimalSpawn
                    {
                        Kind = NatureKind.Wolf, Team = -1, X = chosenSpot.X, Z = chosenSpot.Z, Rotation = rng.NextFloat() * MathF.PI * 2f
                    });
                }
                placedWolfPacks.Add(wCenter);
                wolfPacksPlaced++;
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
